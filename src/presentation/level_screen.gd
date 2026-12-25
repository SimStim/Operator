extends Control
## Single-level grey-box presentation controller (Milestone 2).
## Core (`src/core/`) owns all legality, boarding, outcomes and solvability.
## This script only renders GameState/events, requests core queries and plays
## presentation animations; it never computes rules.

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const GameState = preload("res://src/core/game_state.gd")
const Core = preload("res://src/core/core.gd")
const RunTimer = preload("res://src/app/run_timer.gd")
const ScorePlaceholder = preload("res://src/app/score_placeholder.gd")
const SaveStore = preload("res://src/app/save_store.gd")
const BoardView = preload("res://src/presentation/board_view.gd")
const VehicleView = preload("res://src/presentation/vehicle_view.gd")
const OverlayView = preload("res://src/presentation/overlay_view.gd")
const TouristToken = preload("res://src/presentation/tourist_token.gd")
const Palette = preload("res://src/themes/default_palette.gd")
const UI = preload("res://src/presentation/ui_state.gd")
const Geometry = preload("res://src/core/geometry.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const DEFAULT_LEVEL_PATH: String = "res://data/levels/tutorial-01.json"

signal state_changed
signal sequence_finished
signal run_finished(outcome: int)
signal next_level_requested(level_id: String)
signal level_select_requested
signal level_vaulted(level_id: String)

var level_path: String = DEFAULT_LEVEL_PATH
var save_path: String = SaveStore.DEFAULT_PATH
var instant_animations: bool = false
var animation_speed_scale: float = 1.0
var timer_clock: Callable = Callable()
var last_feedback_kind: String = ""

var save_store_override: RefCounted = null
var save_store: RefCounted = null
var level_record: Dictionary = {}
var best_score: int = 0
var current_run_assisted: bool = false
var next_level_id: String = ""
var vault_available: bool = true
var _pre_settings_mode: String = ""
var _settings_timer_was_running: bool = false
var perf_probe_enabled: bool = false
var _perf_frames: int = 0
var _perf_delta_sum: float = 0.0
var _perf_delta_max: float = 0.0

var level: RefCounted = null
var state: RefCounted = null
var solver_cache: Dictionary = {}
var run_timer: RefCounted = null
var mode: String = UI.READY
var run_outcome: int = GameState.OUTCOME_ONGOING
var final_elapsed_ms: int = 0
var placeholder_score: int = 0

var board_view: Control = null
var overlay_view: Control = null
var _garage_layer: Control = null
var _parking_layer: Control = null
var _vehicle_views: Dictionary = {}
var _visual_vehicle_state: Dictionary = {}
var _visual_waiting: Array[String] = []
var _visual_feed_cursor: int = 0
var _visual_queues_remaining: Array = []
var _feedback_busy: bool = false
var _preconfirm_mode: String = ""
var _confirm_timer_was_running: bool = false
var _app_paused: bool = false
var _paused_by_background: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cmd_args: PackedStringArray = OS.get_cmdline_args()
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	perf_probe_enabled = cmd_args.has("--operator-perf-probe") or user_args.has("--operator-perf-probe")
	run_timer = RunTimer.new(timer_clock)
	if save_store_override != null:
		save_store = save_store_override
		if not bool(save_store.loaded):
			save_store.load_save()
	else:
		save_store = SaveStore.new(save_path)
		save_store.load_save()
	_load_level()
	resized.connect(_on_resized)
	if perf_probe_enabled:
		set_process(true)
		print("OPERATOR_PERF ready_ms=%d viewport=%dx%d godot=%s" % [
			Time.get_ticks_msec(),
			int(size.x), int(size.y),
			str(Engine.get_version_info().get("string", "")),
		])


func _process(delta: float) -> void:
	if not perf_probe_enabled:
		return
	_perf_frames += 1
	_perf_delta_sum += delta
	_perf_delta_max = max(_perf_delta_max, delta)
	if _perf_frames >= 120:
		var avg_ms: float = (_perf_delta_sum / float(_perf_frames)) * 1000.0
		var max_ms: float = _perf_delta_max * 1000.0
		print("OPERATOR_PERF frames=%d fps=%.1f avg_ms=%.2f max_ms=%.2f" % [
			_perf_frames,
			1000.0 / max(0.001, avg_ms),
			avg_ms,
			max_ms,
		])
		_perf_frames = 0
		_perf_delta_sum = 0.0
		_perf_delta_max = 0.0


func _load_level() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	var capacities: Dictionary = types_res.get("capacities", {}) if bool(types_res.get("ok", false)) else {}
	var parsed: Dictionary = LevelDef.from_file(level_path, capacities)
	if not bool(parsed.get("ok", false)):
		push_error("LevelScreen failed to load level: " + str(parsed.get("errors", [])))
		return
	level = parsed["level"]
	solver_cache = Core.new_solver_cache()

	board_view = BoardView.new()
	add_child(board_view)
	board_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board_view.bind_level(level)

	_garage_layer = Control.new()
	_garage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_garage_layer.clip_contents = true
	board_view.add_child(_garage_layer)
	_parking_layer = Control.new()
	_parking_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board_view.add_child(_parking_layer)

	_vehicle_views.clear()
	for v in level.vehicles:
		var vv: Control = VehicleView.new()
		vv.vehicle_id = v.id
		vv.logical_color = v.color
		vv.vehicle_type = v.type
		vv.footprint_size = Vector2i(v.length, v.width)
		_garage_layer.add_child(vv)
		_vehicle_views[v.id] = vv

	overlay_view = OverlayView.new()
	add_child(overlay_view)
	overlay_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if save_store != null:
		var saved_settings: Dictionary = save_store.get_settings()
		overlay_view.set_settings(bool(saved_settings.get("sound", true)), bool(saved_settings.get("music", true)))
	_refresh_level_record()
	overlay_view.set_next_available(next_level_id != "")

	mode = UI.READY
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	run_timer.reset()
	var initial = Core.initial_state(level)
	_apply_state_to_view(initial)
	overlay_view.set_result(final_elapsed_ms, placeholder_score)
	overlay_view.set_mode(mode)
	_on_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = true
		if not _paused_by_background and mode != UI.CONFIRM_FORFEIT and mode != UI.SETTINGS and mode != UI.VAULTING and run_timer != null and run_timer.is_running():
			run_timer.pause()
			_paused_by_background = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_paused = false
		if _paused_by_background:
			_paused_by_background = false
			if mode != UI.CONFIRM_FORFEIT and mode != UI.SETTINGS and mode != UI.VAULTING and run_timer != null and run_timer.is_paused():
				run_timer.resume()


func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_handle_pointer(mb.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_handle_pointer(st.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
	elif event is InputEventKey:
		var key: InputEventKey = event
		if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.is_action_pressed("ui_cancel")):
			_on_back_pressed()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _handle_pointer(pos: Vector2) -> void:
	match mode:
		UI.CONFIRM_FORFEIT, UI.MENU, UI.WON, UI.DEADLOCK_LOSS, UI.DOOMED_LOSS, UI.SETTINGS:
			var button: String = overlay_view.button_at(pos)
			if button != "":
				_on_overlay_button(button)
		UI.RESOLVING, UI.AUTO_FINISHING, UI.VAULTING:
			return
		UI.READY:
			var hud_button: String = overlay_view.button_at(pos)
			if hud_button != "":
				_on_overlay_button(hud_button)
				return
			if _feedback_busy:
				return
			var tapped: String = _vehicle_at(pos)
			if tapped != "":
				request_dispatch(tapped)


func _vehicle_at(pos: Vector2) -> String:
	for vid in _vehicle_views.keys():
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		if str(vs.get("location", "")) != "garage":
			continue
		var vv: Control = _vehicle_views[vid]
		if not vv.visible:
			continue
		var local: Vector2 = vv.get_global_transform_with_canvas().affine_inverse() * pos
		if Rect2(Vector2.ZERO, vv.size).has_point(local):
			return str(vid)
	return ""


func _on_overlay_button(button: String) -> void:
	match button:
		"back":
			_on_back_pressed()
		"restart", "play":
			_restart_level()
		"cancel":
			_cancel_confirm()
		"forfeit":
			_confirm_forfeit()
		"settings":
			_open_settings()
		"settings_sound":
			_toggle_setting("sound")
		"settings_music":
			_toggle_setting("music")
		"settings_close":
			_close_settings()
		"vault":
			_request_vault()
		"next":
			_request_next_level()


func _on_back_pressed() -> void:
	if mode == UI.SETTINGS:
		_close_settings()
		return
	if mode == UI.RESOLVING or mode == UI.AUTO_FINISHING or mode == UI.MENU or mode == UI.CONFIRM_FORFEIT or mode == UI.VAULTING:
		return
	_preconfirm_mode = mode
	_confirm_timer_was_running = run_timer.is_running()
	if _confirm_timer_was_running:
		run_timer.pause()
	mode = UI.CONFIRM_FORFEIT
	overlay_view.set_mode(mode)


func _cancel_confirm() -> void:
	if mode != UI.CONFIRM_FORFEIT:
		return
	mode = _preconfirm_mode if _preconfirm_mode != "" else UI.READY
	if _confirm_timer_was_running and run_timer.is_paused():
		run_timer.resume()
	_confirm_timer_was_running = false
	_preconfirm_mode = ""
	overlay_view.set_mode(mode)
	overlay_view.set_result(final_elapsed_ms, placeholder_score)


func _confirm_forfeit() -> void:
	if mode != UI.CONFIRM_FORFEIT:
		return
	mode = UI.MENU
	run_timer.stop()
	_confirm_timer_was_running = false
	_preconfirm_mode = ""
	final_elapsed_ms = 0
	placeholder_score = 0
	run_outcome = GameState.OUTCOME_ONGOING
	current_run_assisted = false
	_feedback_busy = false
	overlay_view.set_result(0, 0)
	overlay_view.set_mode(mode)
	level_select_requested.emit()


func _open_settings() -> void:
	if mode != UI.READY and mode != UI.MENU:
		return
	_pre_settings_mode = mode
	_settings_timer_was_running = run_timer.is_running()
	if _settings_timer_was_running:
		run_timer.pause()
	mode = UI.SETTINGS
	if save_store != null:
		var s: Dictionary = save_store.get_settings()
		overlay_view.set_settings(bool(s.get("sound", true)), bool(s.get("music", true)))
	overlay_view.set_mode(mode)


func _close_settings() -> void:
	if mode != UI.SETTINGS:
		return
	mode = _pre_settings_mode if _pre_settings_mode != "" else UI.READY
	if _settings_timer_was_running and run_timer.is_paused():
		run_timer.resume()
	_settings_timer_was_running = false
	_pre_settings_mode = ""
	overlay_view.set_mode(mode)
	if mode == UI.WON or mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS:
		overlay_view.set_result(final_elapsed_ms, placeholder_score)


func _toggle_setting(key: String) -> void:
	if mode != UI.SETTINGS or save_store == null:
		return
	var current: Dictionary = save_store.get_settings()
	var next_value: bool = not bool(current.get(key, true))
	save_store.set_setting(key, next_value)
	var updated: Dictionary = save_store.get_settings()
	overlay_view.set_settings(bool(updated.get("sound", true)), bool(updated.get("music", true)))


func _refresh_level_record() -> void:
	level_record = {}
	best_score = 0
	if save_store == null or level == null:
		return
	level_record = save_store.get_level(level.id)
	var best_raw: Variant = level_record.get("bestScore", null)
	if best_raw != null:
		best_score = int(best_raw)
	vault_available = not bool(level_record.get("solved", false))
	if overlay_view != null:
		overlay_view.set_vault_available(vault_available)


func _restart_level() -> void:
	if mode == UI.RESOLVING or mode == UI.AUTO_FINISHING or level == null:
		return
	run_timer.reset()
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	current_run_assisted = false
	_refresh_level_record()
	_feedback_busy = false
	last_feedback_kind = ""
	_preconfirm_mode = ""
	_confirm_timer_was_running = false
	_paused_by_background = false
	board_view.parking_shake_offset = Vector2.ZERO
	board_view.parking_warning = 0.0
	board_view.highlight_slot = -1
	mode = UI.READY
	var initial = Core.initial_state(level)
	_apply_state_to_view(initial)
	overlay_view.set_result(final_elapsed_ms, placeholder_score)
	overlay_view.set_mode(mode)


func request_dispatch(vehicle_id: String) -> void:
	if mode != UI.READY or _feedback_busy or level == null or state == null:
		return
	var solver_t0: int = Time.get_ticks_usec()
	var result = Core.apply_action(level, state, vehicle_id, {"solver_cache": solver_cache})
	var solver_usec: int = Time.get_ticks_usec() - solver_t0
	if perf_probe_enabled:
		print("OPERATOR_PERF action vehicle=%s ok=%s outcome=%s usec=%d cache_winnable=%d" % [
			vehicle_id, str(result.ok), str(result.outcome), solver_usec,
			(solver_cache.get("winnable", {}) as Dictionary).size(),
		])
	if not result.ok:
		await _handle_rejected_action(vehicle_id, result)
		sequence_finished.emit()
		return

	if not run_timer.is_started():
		run_timer.start()
	var previous_state = state
	var outcome: int = result.outcome
	if outcome == GameState.OUTCOME_AUTO_FINISH \
			or outcome == GameState.OUTCOME_WIN \
			or outcome == GameState.OUTCOME_DEADLOCK_LOSS \
			or outcome == GameState.OUTCOME_DOOMED_LOSS:
		run_timer.stop()

	mode = UI.RESOLVING
	overlay_view.set_mode(mode)
	_set_all_highlights_off()
	_visual_waiting = _copy_string_array(previous_state.waiting_slots)
	_visual_feed_cursor = previous_state.feed_cursor
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_apply_visuals_to_board()

	await _play_events(result.events, false)
	_apply_state_to_view(result.state_after)

	if outcome == GameState.OUTCOME_AUTO_FINISH:
		mode = UI.AUTO_FINISHING
		overlay_view.set_mode(mode)
		var auto_res = Core.auto_finish(level, result.state_after)
		if auto_res.ok:
			await _play_auto_finish(auto_res, result.state_after)
			_apply_state_to_view(auto_res.state_after)
			_finish_run(GameState.OUTCOME_WIN)
		else:
			_finish_run(GameState.OUTCOME_DEADLOCK_LOSS)
	elif outcome == GameState.OUTCOME_WIN:
		_finish_run(GameState.OUTCOME_WIN)
	elif outcome == GameState.OUTCOME_DEADLOCK_LOSS:
		_finish_run(GameState.OUTCOME_DEADLOCK_LOSS)
	elif outcome == GameState.OUTCOME_DOOMED_LOSS:
		_finish_run(GameState.OUTCOME_DOOMED_LOSS)
	else:
		mode = UI.READY
		overlay_view.set_mode(mode)
		overlay_view.set_result(final_elapsed_ms, placeholder_score)
		sequence_finished.emit()


func set_next_level(next_id: String) -> void:
	next_level_id = next_id
	if overlay_view != null:
		overlay_view.set_next_available(next_level_id != "")


func _request_next_level() -> void:
	if mode != UI.WON or next_level_id == "":
		return
	next_level_requested.emit(next_level_id)


func _request_vault() -> void:
	if mode != UI.READY and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS:
		return
	if not vault_available or level == null or state == null or _feedback_busy:
		return
	if run_timer.is_running() or run_timer.is_paused():
		run_timer.stop()
	_feedback_busy = true
	_set_all_highlights_off()
	mode = UI.VAULTING
	overlay_view.set_mode(mode)
	overlay_view.vault_progress = 0.0
	board_view.vault_target = overlay_view._vault_door_center()
	board_view.vault_suction = 0.0
	board_view.queue_redraw()
	if not instant_animations:
		var tscale: float = max(0.05, animation_speed_scale)
		var tw: Tween = create_tween()
		tw.set_parallel(true)
		tw.tween_property(overlay_view, "vault_progress", 1.0, 0.55 / tscale).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_property(board_view, "vault_suction", 1.0, 0.55 / tscale).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tw.finished
	else:
		overlay_view.vault_progress = 1.0
		board_view.vault_suction = 1.0
	_finish_vault()


func _finish_vault() -> void:
	var lid: String = level.id if level != null else ""
	if save_store != null and level != null:
		level_record = save_store.set_vaulted(lid, true)
	var did_vault: bool = bool(level_record.get("vaulted", false))
	run_timer.stop()
	overlay_view.vault_progress = 0.0
	board_view.vault_suction = 0.0
	board_view.vault_target = Vector2.ZERO
	board_view.queue_redraw()
	_feedback_busy = false
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	current_run_assisted = false
	mode = UI.MENU
	overlay_view.set_result(0, 0)
	overlay_view.set_mode(mode)
	if did_vault:
		level_vaulted.emit(lid)
	level_select_requested.emit()


func _finish_run(outcome: int) -> void:
	run_outcome = outcome
	final_elapsed_ms = run_timer.elapsed_ms()
	placeholder_score = ScorePlaceholder.compute(level, final_elapsed_ms) if outcome == GameState.OUTCOME_WIN else 0
	if outcome == GameState.OUTCOME_WIN:
		mode = UI.WON
		if save_store != null and level != null:
			level_record = save_store.record_win(
				level.id,
				placeholder_score,
				level.rules_version,
				ScorePlaceholder.SCORE_VERSION,
				current_run_assisted
			)
			var best_raw: Variant = level_record.get("bestScore", null)
			best_score = int(best_raw) if best_raw != null else placeholder_score
		vault_available = false
		if overlay_view != null:
			overlay_view.set_vault_available(false)
	elif outcome == GameState.OUTCOME_DEADLOCK_LOSS:
		mode = UI.DEADLOCK_LOSS
	else:
		mode = UI.DOOMED_LOSS
	overlay_view.set_result(final_elapsed_ms, placeholder_score)
	overlay_view.set_mode(mode)
	board_view.queue_redraw()
	sequence_finished.emit()
	run_finished.emit(outcome)


func _handle_rejected_action(vehicle_id: String, result: RefCounted) -> void:
	var reason: String = str(result.reason)
	last_feedback_kind = ""
	if reason == "blocked":
		last_feedback_kind = "blocked"
		await _play_blocked_bump(vehicle_id)
	elif reason == "parking_full":
		last_feedback_kind = "parking_full"
		await _play_parking_full(vehicle_id)
	else:
		await get_tree().process_frame


func _play_blocked_bump(vehicle_id: String) -> void:
	_feedback_busy = true
	var fb: Dictionary = Core.blocked_feedback(level, state, vehicle_id)
	if not bool(fb.get("ok", false)) or not bool(fb.get("blocked", false)):
		_feedback_busy = false
		return
	var vv: Control = _vehicle_views.get(vehicle_id)
	if vv == null:
		_feedback_busy = false
		return
	var blocker_id: String = str(fb.get("blocker_id", ""))
	var blocker: Control = _vehicle_views.get(blocker_id)
	var angle_deg: int = int(fb.get("angle", 0))
	var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
	var dist_design: float = float(int(fb.get("distance_fixed", 0))) / float(Geometry.FIXED)
	var bump_dist: float = max(4.0, dist_design * board_view.garage_design_scale() - 1.0)
	var base_pos: Vector2 = vv.position
	var target_pos: Vector2 = base_pos + vec * bump_dist
	if instant_animations:
		_feedback_busy = false
		return
	var tscale: float = max(0.05, animation_speed_scale)
	var move_time: float = clampf(bump_dist / 420.0, 0.08, 0.35) / tscale
	var tween: Tween = create_tween()
	tween.tween_property(vv, "position", target_pos, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(vv, "position", base_pos, 0.12 / tscale).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var blocker_base: Vector2 = Vector2.ZERO
	var shake: Tween = null
	if blocker != null:
		blocker_base = blocker.position
		var perp := Vector2(-vec.y, vec.x)
		shake = create_tween()
		for i in range(4):
			var sgn: float = 1.0 if i % 2 == 0 else -1.0
			shake.tween_property(blocker, "position", blocker_base + perp * sgn * 4.0, 0.035 / tscale)
		shake.tween_property(blocker, "position", blocker_base, 0.035 / tscale)
	await tween.finished
	if blocker != null:
		if shake != null and shake.is_running():
			await shake.finished
		blocker.position = blocker_base
	vv.position = base_pos
	_feedback_busy = false


func _play_parking_full(vehicle_id: String) -> void:
	_feedback_busy = true
	var vv: Control = _vehicle_views.get(vehicle_id)
	if vv == null:
		_feedback_busy = false
		return
	if instant_animations:
		board_view.parking_shake_offset = Vector2.ZERO
		board_view.parking_warning = 0.0
		_feedback_busy = false
		return
	var base_pos: Vector2 = vv.position
	var nudge: Vector2 = Vector2(0.0, -22.0)
	var tscale2: float = max(0.05, animation_speed_scale)
	var tween: Tween = create_tween()
	tween.tween_property(vv, "position", base_pos + nudge, 0.08 / tscale2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(vv, "position", base_pos, 0.12 / tscale2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var shake: Tween = create_tween()
	shake.tween_property(board_view, "parking_shake_offset", Vector2(8, 0), 0.04 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2(-8, 0), 0.06 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2(6, 0), 0.05 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2.ZERO, 0.05 / tscale2)
	var warn: Tween = create_tween()
	warn.tween_property(board_view, "parking_warning", 1.0, 0.05 / tscale2)
	warn.tween_property(board_view, "parking_warning", 0.0, 0.15 / tscale2)
	await tween.finished
	if shake.is_running():
		await shake.finished
	if warn.is_running():
		await warn.finished
	board_view.parking_shake_offset = Vector2.ZERO
	board_view.parking_warning = 0.0
	vv.position = base_pos
	_feedback_busy = false


func _play_events(events: Array, auto_finish_phase: bool) -> void:
	var total: int = events.size()
	for i in range(total):
		var ev: Dictionary = events[i]
		var ev_type: String = str(ev.get("type", ""))
		var speed: float = 1.0
		if i >= 16:
			speed = 2.0
		elif i >= 8:
			speed = 1.5
		speed *= max(0.05, animation_speed_scale)
		match ev_type:
			"vehicle_dispatched":
				await _animate_vehicle_dispatched(ev, auto_finish_phase, speed)
			"tourist_boarded":
				await _animate_tourist_boarded(ev, speed)
			"slot_refilled":
				await _animate_slot_refilled(ev, speed)
			"vehicle_departed":
				await _animate_vehicle_departed(ev, speed)
			"outcome_changed":
				pass
		board_view.queue_redraw()
	board_view.highlight_slot = -1
	board_view.queue_redraw()
	_apply_visuals_to_board()


func _animate_vehicle_dispatched(ev: Dictionary, auto_finish_phase: bool, speed: float) -> void:
	var vid: String = str(ev.get("vehicle_id", ""))
	var bay: int = int(ev.get("bay", 0))
	var idx: int = level.vehicle_index(vid)
	var vv: Control = _vehicle_views.get(vid)
	if vv == null:
		return
	_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
	var footprint := Vector2i(level.vehicles[idx].length, level.vehicles[idx].width)
	var target_rect: Rect2 = board_view.parking_vehicle_rect(bay, footprint)
	vv.unblocked = false
	if instant_animations:
		_place_vehicle_in_parking(vv, target_rect)
		return
	if auto_finish_phase:
		# Remaining buses already left the garage overlapped; each still enters
		# parking from the same fixed right side during the final cascade.
		_move_vehicle_to_layer(vv, _parking_layer)
		vv.rotation = 0.0
		vv.size = target_rect.size
		vv.pivot_offset = target_rect.size * 0.5
		var start_auto := Vector2(board_view.size.x + target_rect.size.x * 0.5 + 8.0, target_rect.position.y)
		vv.position = start_auto
		vv.modulate = Color.WHITE
		vv.visible = true
		vv.queue_redraw()
		var auto_tween: Tween = create_tween()
		auto_tween.tween_property(vv, "position", target_rect.position, 0.10 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await auto_tween.finished
		return
	var clear_res: Dictionary = Core.clear_corridor(level, state, vid)
	var angle_deg: int = int(level.vehicles[idx].pose_angle)
	if bool(clear_res.get("ok", false)):
		angle_deg = int(clear_res.get("angle", angle_deg))
	var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
	var metrics: Dictionary = board_view.layout_metrics()
	var garage_rect: Rect2 = metrics["garage_rect"]
	var exit_distance: float = garage_rect.size.length() + vv.size.length() + 100.0
	var out_pos: Vector2 = vv.position + vec * exit_distance
	var move_tween: Tween = create_tween()
	move_tween.tween_property(vv, "position", out_pos, 0.18 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await move_tween.finished
	vv.visible = false
	await _wait(0.04 / speed)
	# Reappears from the fixed right side of the parking area, then parks neatly.
	_move_vehicle_to_layer(vv, _parking_layer)
	vv.rotation = 0.0
	vv.size = target_rect.size
	vv.pivot_offset = target_rect.size * 0.5
	var start_pos := Vector2(board_view.size.x + target_rect.size.x * 0.5 + 8.0, target_rect.position.y)
	vv.position = start_pos
	vv.modulate = Color.WHITE
	vv.visible = true
	vv.queue_redraw()
	var appear_tween: Tween = create_tween()
	appear_tween.tween_property(vv, "position", target_rect.position, 0.16 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await appear_tween.finished

func _move_vehicle_to_layer(vv: Control, layer: Control) -> void:
	if vv.get_parent() == layer:
		return
	var old_parent: Node = vv.get_parent()
	if old_parent != null:
		old_parent.remove_child(vv)
	layer.add_child(vv)


func _place_vehicle_in_parking(vv: Control, rect: Rect2) -> void:
	_move_vehicle_to_layer(vv, _parking_layer)
	vv.rotation = 0.0
	vv.size = rect.size
	vv.pivot_offset = rect.size * 0.5
	vv.position = rect.position
	vv.visible = true
	vv.modulate = Color.WHITE
	vv.scale = Vector2.ONE
	vv.queue_redraw()


func _place_vehicle_in_garage(vv: Control, vehicle_index: int) -> void:
	var data: Dictionary = board_view.garage_vehicle_visual_rect(vehicle_index)
	if data.is_empty():
		return
	_move_vehicle_to_layer(vv, _garage_layer)
	var dims: Vector2 = data["size"]
	vv.size = dims
	vv.pivot_offset = dims * 0.5
	vv.rotation = deg_to_rad(float(data["angle"]))
	var center_board: Vector2 = data["center"]
	var center_local: Vector2 = center_board - _garage_layer.position
	vv.position = center_local - dims * 0.5
	vv.visible = true
	vv.modulate = Color.WHITE
	vv.scale = Vector2.ONE
	vv.queue_redraw()

func _animate_tourist_boarded(ev: Dictionary, speed: float) -> void:
	var slot: int = int(ev.get("slot", -1))
	var vid: String = str(ev.get("vehicle_id", ""))
	var color: String = str(ev.get("color", ""))
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = ""
		board_view.highlight_slot = slot
		board_view.waiting_visual = _copy_string_array(_visual_waiting)
		board_view.queue_redraw()
	if instant_animations:
		return
	var vv: Control = _vehicle_views.get(vid)
	var slot_rect: Rect2 = board_view.waiting_slot_rect(slot) if slot >= 0 else Rect2()
	if vv != null and vv.visible and slot >= 0:
		var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.62
		var token: Control = TouristToken.new()
		token.color_id = color
		token.size = Vector2(d, d)
		token.position = slot_rect.get_center() - Vector2(d, d) * 0.5
		board_view.add_child(token)
		var vv_global_center: Vector2 = vv.get_global_transform_with_canvas() * (vv.size * 0.5)
		var center_in_board: Vector2 = board_view.get_global_transform_with_canvas().affine_inverse() * vv_global_center
		var target: Vector2 = center_in_board - Vector2(d, d) * 0.5
		var tween: Tween = create_tween()
		tween.tween_property(token, "position", target, 0.06 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.parallel().tween_property(token, "modulate", Color(1, 1, 1, 0), 0.06 / speed)
		await tween.finished
		if is_instance_valid(token):
			token.queue_free()
	else:
		await _wait(0.05 / speed)


func _animate_slot_refilled(ev: Dictionary, speed: float) -> void:
	var slot: int = int(ev.get("slot", -1))
	var color: String = str(ev.get("color", ""))
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = color
		board_view.highlight_slot = slot
	_visual_feed_cursor = min(_visual_feed_cursor + 1, level.feed_stream.size())
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_apply_visuals_to_board()
	if not instant_animations:
		await _wait(0.04 / speed)
	board_view.highlight_slot = -1
	board_view.queue_redraw()


func _animate_vehicle_departed(ev: Dictionary, speed: float) -> void:
	var vid: String = str(ev.get("vehicle_id", ""))
	var vv: Control = _vehicle_views.get(vid)
	_visual_vehicle_state[vid] = {"location": "departed", "bay": -1, "onboard": 0}
	board_view.highlight_slot = -1
	if vv == null:
		return
	vv.unblocked = false
	if instant_animations:
		vv.visible = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()
		return
	var base_pos: Vector2 = vv.position
	var tween: Tween = create_tween()
	tween.set_parallel(true)
	tween.tween_property(vv, "position", base_pos + Vector2(0, -vv.size.y * 1.5), 0.13 / speed).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(vv, "modulate:a", 0.0, 0.13 / speed)
	await tween.finished
	vv.visible = false
	vv.modulate = Color.WHITE
	vv.scale = Vector2.ONE
	vv.queue_redraw()


func _play_auto_finish(auto_result: RefCounted, trigger_state: RefCounted) -> void:
	var remaining_ids: Array[String] = []
	for i in range(level.vehicles.size()):
		if (trigger_state.garage_mask & (1 << i)) != 0:
			remaining_ids.append(level.vehicles[i].id)
	if not instant_animations and not remaining_ids.is_empty():
		var tween: Tween = create_tween()
		tween.set_parallel(true)
		var any: bool = false
		var metrics: Dictionary = board_view.layout_metrics()
		var garage_rect: Rect2 = metrics["garage_rect"]
		for vid in remaining_ids:
			var vv: Control = _vehicle_views.get(vid)
			if vv == null or not vv.visible:
				continue
			var idx: int = level.vehicle_index(vid)
			var angle_deg: int = int(level.vehicles[idx].pose_angle)
			var clear_res: Dictionary = Core.clear_corridor(level, trigger_state, vid)
			if bool(clear_res.get("ok", false)):
				angle_deg = int(clear_res.get("angle", angle_deg))
			var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
			var exit_distance: float = garage_rect.size.length() + vv.size.length() + 100.0
			var out_pos: Vector2 = vv.position + vec * exit_distance
			var af_duration: float = 0.38 / max(0.05, animation_speed_scale)
			tween.tween_property(vv, "position", out_pos, af_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_property(vv, "modulate:a", 0.0, af_duration)
			any = true
		if any:
			await tween.finished
	for vid2 in remaining_ids:
		var vv2: Control = _vehicle_views.get(vid2)
		if vv2 != null:
			vv2.visible = false
			vv2.modulate = Color.WHITE
			vv2.scale = Vector2.ONE
			vv2.unblocked = false
			vv2.queue_redraw()
		_visual_vehicle_state[vid2] = {"location": "transit", "bay": -1, "onboard": 0}
	await _play_events(auto_result.events, true)

func _wait(seconds: float) -> void:
	if instant_animations:
		return
	await get_tree().create_timer(seconds / max(0.05, animation_speed_scale)).timeout


func _apply_state_to_view(new_state: RefCounted) -> void:
	state = new_state
	var parked_by_index: Dictionary = {}
	for p in state.parked:
		parked_by_index[p.vehicle_index] = p
	_visual_vehicle_state.clear()
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		var vv: Control = _vehicle_views[v.id]
		if (state.garage_mask & (1 << i)) != 0:
			_visual_vehicle_state[v.id] = {"location": "garage", "bay": -1, "onboard": 0}
		elif parked_by_index.has(i):
			var p = parked_by_index[i]
			_visual_vehicle_state[v.id] = {"location": "parking", "bay": p.bay, "onboard": p.onboard}
		else:
			_visual_vehicle_state[v.id] = {"location": "departed", "bay": -1, "onboard": 0}
		vv.unblocked = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()
	_visual_waiting = _copy_string_array(state.waiting_slots)
	_visual_feed_cursor = state.feed_cursor
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_position_vehicle_views_from_visual()
	_apply_visuals_to_board()
	_refresh_unblocked_highlights()
	overlay_view.set_result(final_elapsed_ms, placeholder_score)
	overlay_view.set_mode(mode)
	overlay_view.queue_redraw()
	state_changed.emit()


func _apply_visuals_to_board() -> void:
	if board_view == null:
		return
	board_view.waiting_visual = _copy_string_array(_visual_waiting)
	board_view.queues_remaining = _visual_queues_remaining
	board_view.queue_redraw()


func _compute_queues_remaining(cursor: int) -> Array:
	var q_count: int = level.queues.size()
	var cols: Array = []
	for q in range(q_count):
		cols.append([])
	for i in range(max(0, cursor), level.feed_stream.size()):
		var src: int = int(level.feed_sources[i])
		if src >= 0 and src < q_count:
			(cols[src] as Array).append(level.feed_stream[i])
	return cols


func _position_vehicle_views_from_visual() -> void:
	if board_view == null or level == null:
		return
	var metrics: Dictionary = board_view.layout_metrics()
	var garage_rect: Rect2 = metrics["garage_rect"]
	var inset: float = 3.0
	_garage_layer.position = garage_rect.position + Vector2(inset, inset)
	_garage_layer.size = (garage_rect.size - Vector2(inset, inset) * 2.0).max(Vector2(1.0, 1.0))
	_parking_layer.position = Vector2.ZERO
	_parking_layer.size = board_view.size
	for vid in _vehicle_views.keys():
		var vv: Control = _vehicle_views[vid]
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		var loc: String = str(vs.get("location", "departed"))
		if loc == "garage":
			var idx: int = level.vehicle_index(vid)
			_place_vehicle_in_garage(vv, idx)
		elif loc == "parking":
			var idx2: int = level.vehicle_index(vid)
			var bay: int = int(vs.get("bay", 0))
			var footprint := Vector2i(level.vehicles[idx2].length, level.vehicles[idx2].width)
			var rect2: Rect2 = board_view.parking_vehicle_rect(bay, footprint)
			_place_vehicle_in_parking(vv, rect2)
		else:
			vv.visible = false
		vv.queue_redraw()

func _refresh_unblocked_highlights() -> void:
	if level == null or state == null:
		return
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		var vv: Control = _vehicle_views[v.id]
		var vs: Dictionary = _visual_vehicle_state.get(v.id, {})
		if str(vs.get("location", "")) == "garage" and Core.is_unblocked(level, state, v.id):
			vv.unblocked = true
		else:
			vv.unblocked = false
		vv.queue_redraw()


func _set_all_highlights_off() -> void:
	for vid in _vehicle_views.keys():
		var vv: Control = _vehicle_views[vid]
		vv.unblocked = false
		vv.queue_redraw()


func _on_resized() -> void:
	if board_view == null or overlay_view == null:
		return
	_position_vehicle_views_from_visual()
	board_view.queue_redraw()
	overlay_view.queue_redraw()


func _copy_string_array(src: Variant) -> Array[String]:
	var out: Array[String] = []
	if typeof(src) == TYPE_ARRAY:
		for item in src:
			out.append(str(item))
	return out
