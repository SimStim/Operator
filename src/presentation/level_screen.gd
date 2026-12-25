extends Control
## Single-level grey-box presentation controller (Milestone 2).
## Core (`src/core/`) owns all legality, boarding, outcomes and solvability.
## This script only renders GameState/events, requests core queries and plays
## presentation animations; it never computes rules.

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const GameState = preload("res://src/core/game_state.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const RunTimer = preload("res://src/app/run_timer.gd")
const Scoring = preload("res://src/app/scoring.gd")
const FrankQuips = preload("res://src/app/frank_quips.gd")
const AudioService = preload("res://src/app/audio_service.gd")
const SaveStore = preload("res://src/app/save_store.gd")
const BoardView = preload("res://src/presentation/board_view.gd")
const VehicleView = preload("res://src/presentation/vehicle_view.gd")
const OverlayView = preload("res://src/presentation/overlay_view.gd")
const GarageFxView = preload("res://src/presentation/garage_fx.gd")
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
var demo_mode: bool = false
var demo_loop: bool = true
var _demo_internal_call: bool = false
var _dispatch_queue: Array = []  # queued {vehicle_id, previous_state, result, pre_exit, cue_played}
var _dispatch_processing: bool = false
var _preview_state: RefCounted = null
var _preview_terminal: bool = false
var _pre_exit_vehicles: Dictionary = {}  # vid -> true while visually exiting garage ahead of queued turn
var _pre_exit_tweens: Dictionary = {}  # vid -> Tween
var _departing_vehicles: Dictionary = {}  # vid -> true while a full bus's departure animation is pending/playing
var _departure_tweens: Dictionary = {}  # vid -> Tween
var _departures_in_flight: int = 0
var _arrivals_in_flight: int = 0
var _departure_generation: int = 0
var _active_tweens: Array[Tween] = []
var _paused_tweens: Array[Tween] = []
var _animations_paused: bool = false
var _animation_generation: int = 0

var save_store_override: RefCounted = null
var save_store: RefCounted = null
var level_record: Dictionary = {}
var best_score: int = 0
var current_run_assisted: bool = false
var next_level_id: String = ""
var vault_available: bool = true
var hint_calls: int = 0
var hint_vehicle_id: String = ""
var last_frank_call: Dictionary = {}
var score_breakdown: Dictionary = {}
var _frank_quips: RefCounted = null
var _frank_serial: int = 0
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
var audio_service: Node = null
var _garage_layer: Control = null
var _garage_fx: Control = null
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
	_frank_quips = FrankQuips.new()
	audio_service = AudioService.new()
	add_child(audio_service)
	_load_level()
	set_process(true)
	resized.connect(_on_resized)
	if demo_mode:
		call_deferred("_start_demo_playback")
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
	board_view.billboard_text = _frank_quips.billboard_text() if _frank_quips != null else "Better Call Frank"
	board_view.bind_level(level)

	_garage_layer = Control.new()
	_garage_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_garage_layer.clip_contents = true
	board_view.add_child(_garage_layer)
	_garage_fx = GarageFxView.new()
	board_view.add_child(_garage_fx)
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
		if audio_service != null:
			audio_service.configure(bool(saved_settings.get("sound", true)), bool(saved_settings.get("music", true)))
	_refresh_level_record()
	overlay_view.demo_mode = demo_mode
	overlay_view.set_next_available(next_level_id != "" and not demo_mode)
	if demo_mode:
		overlay_view.set_vault_available(false)

	mode = UI.READY
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	hint_calls = 0
	hint_vehicle_id = ""
	current_run_assisted = false
	score_breakdown = {}
	run_timer.reset()
	var initial = Core.initial_state(level)
	_apply_state_to_view(initial)
	_clear_result()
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
	if demo_mode:
		if overlay_view.button_at(pos) == "back":
			_exit_demo()
		return
	match mode:
		UI.CONFIRM_FORFEIT, UI.MENU, UI.WON, UI.DEADLOCK_LOSS, UI.DOOMED_LOSS, UI.SETTINGS:
			var button: String = overlay_view.button_at(pos)
			if button != "":
				_on_overlay_button(button)
		UI.RESOLVING:
			# Top-bar menu buttons always remain active; other taps queue buses.
			var resolving_hud: String = overlay_view.button_at(pos)
			if resolving_hud != "":
				_on_overlay_button(resolving_hud)
				return
			var queued_tapped: String = _vehicle_at(pos)
			if queued_tapped != "":
				request_dispatch(queued_tapped)
			return
		UI.AUTO_FINISHING:
			var auto_hud: String = overlay_view.button_at(pos)
			if auto_hud != "":
				_on_overlay_button(auto_hud)
			return
		UI.VAULTING:
			return
		UI.READY:
			var hud_button: String = overlay_view.button_at(pos)
			if hud_button != "":
				_on_overlay_button(hud_button)
				return
			if not _feedback_busy and _frank_billboard_at(pos):
				request_hint()
				return
			var tapped: String = _vehicle_at(pos)
			if tapped != "":
				request_dispatch(tapped)


func _frank_billboard_at(pos: Vector2) -> bool:
	if board_view == null or demo_mode:
		return false
	return board_view.frank_billboard_rect().grow(6.0).has_point(pos)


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
	if demo_mode:
		if button == "back":
			_exit_demo()
		return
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
	if demo_mode:
		_exit_demo()
		return
	if mode == UI.SETTINGS:
		_close_settings()
		return
	if mode == UI.MENU or mode == UI.CONFIRM_FORFEIT or mode == UI.VAULTING:
		return
	_preconfirm_mode = mode
	_confirm_timer_was_running = run_timer.is_running()
	if _confirm_timer_was_running:
		run_timer.pause()
	_pause_animations()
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
	_resume_animations()
	overlay_view.set_mode(mode)
	_refresh_overlay_result()


func _confirm_forfeit() -> void:
	if mode != UI.CONFIRM_FORFEIT:
		return
	_abort_runtime_animations()
	mode = UI.MENU
	run_timer.stop()
	_confirm_timer_was_running = false
	_preconfirm_mode = ""
	final_elapsed_ms = 0
	placeholder_score = 0
	score_breakdown = {}
	hint_calls = 0
	hint_vehicle_id = ""
	run_outcome = GameState.OUTCOME_ONGOING
	current_run_assisted = false
	_feedback_busy = false
	_clear_hint_visuals(true)
	_clear_result()
	overlay_view.set_mode(mode)
	level_select_requested.emit()


func _open_settings() -> void:
	if mode != UI.READY and mode != UI.MENU and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING:
		return
	_pre_settings_mode = mode
	_settings_timer_was_running = run_timer.is_running()
	if _settings_timer_was_running:
		run_timer.pause()
	_pause_animations()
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
	_resume_animations()
	overlay_view.set_mode(mode)
	if mode == UI.WON or mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS:
		_refresh_overlay_result()


func _toggle_setting(key: String) -> void:
	if mode != UI.SETTINGS or save_store == null:
		return
	var current: Dictionary = save_store.get_settings()
	var next_value: bool = not bool(current.get(key, true))
	save_store.set_setting(key, next_value)
	var updated: Dictionary = save_store.get_settings()
	var sound_on: bool = bool(updated.get("sound", true))
	var music_on: bool = bool(updated.get("music", true))
	overlay_view.set_settings(sound_on, music_on)
	if audio_service != null:
		audio_service.set_sound_enabled(sound_on)
		audio_service.set_music_enabled(music_on)
		audio_service.play_cue("settings")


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
	if level == null:
		return
	if mode != UI.READY and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS and mode != UI.MENU:
		return
	_abort_runtime_animations()
	run_timer.reset()
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	score_breakdown = {}
	hint_calls = 0
	hint_vehicle_id = ""
	current_run_assisted = false
	_refresh_level_record()
	_feedback_busy = false
	last_feedback_kind = ""
	_preconfirm_mode = ""
	_confirm_timer_was_running = false
	_pre_settings_mode = ""
	_settings_timer_was_running = false
	_paused_by_background = false
	board_view.parking_shake_offset = Vector2.ZERO
	board_view.parking_warning = 0.0
	board_view.highlight_slot = -1
	_clear_hint_visuals(true)
	mode = UI.READY
	var initial = Core.initial_state(level)
	_apply_state_to_view(initial)
	_clear_result()
	overlay_view.set_mode(mode)


func _make_tween() -> Tween:
	var tw: Tween = create_tween()
	_active_tweens.append(tw)
	tw.finished.connect(_on_tween_finished.bind(tw))
	return tw


func _on_tween_finished(tw: Tween) -> void:
	_active_tweens.erase(tw)


func _pause_animations() -> void:
	if _animations_paused:
		return
	_animations_paused = true
	_paused_tweens.clear()
	for tw in _active_tweens:
		if tw != null and tw.is_valid() and tw.is_running():
			tw.pause()
			_paused_tweens.append(tw)


func _resume_animations() -> void:
	if not _animations_paused:
		return
	_animations_paused = false
	for tw in _paused_tweens:
		if tw != null and tw.is_valid():
			tw.play()
	_paused_tweens.clear()


func _cleanup_transient_tokens() -> void:
	if board_view == null:
		return
	for child in board_view.get_children():
		if child is TouristToken:
			child.queue_free()


func _abort_runtime_animations() -> void:
	## Cancel every in-flight tween/coroutine cleanly for immediate Restart,
	## Vault or forfeit. Coroutines check `_animation_generation` after awaits.
	_animation_generation += 1
	_animations_paused = false
	_paused_tweens.clear()
	for tw in _active_tweens:
		if tw != null and tw.is_valid():
			tw.kill()
	_active_tweens.clear()
	_cleanup_transient_tokens()
	_clear_dispatch_queue()
	_feedback_busy = false


func _clear_dispatch_queue() -> void:
	_dispatch_queue.clear()
	_dispatch_processing = false
	_preview_state = null
	_preview_terminal = false
	_cancel_all_pre_exits()
	_cancel_all_departures()


func _cancel_all_departures() -> void:
	_departure_generation += 1
	for vid in _departure_tweens.keys():
		var tw: Tween = _departure_tweens[vid]
		if tw != null and tw.is_valid() and tw.is_running():
			tw.kill()
	_departure_tweens.clear()
	_departing_vehicles.clear()
	_departures_in_flight = 0
	_arrivals_in_flight = 0


func _wait_until_road_clear_for_arrival() -> void:
	while is_inside_tree() and (
		_animations_paused or _departures_in_flight > 0 or _arrivals_in_flight > 0 or not _departing_vehicles.is_empty()
	):
		await get_tree().process_frame


func _start_vehicle_departure(ev: Dictionary, speed: float) -> void:
	## Kick off a full bus's reverse-out/drive-left animation without blocking
	## boarding into other buses. Lane movement is serialized: this bus waits
	## until prior road traffic (including earlier departing buses) has cleared
	## the viewport, and arriving buses wait until this one has left.
	var vid: String = str(ev.get("vehicle_id", ""))
	var vv: Control = _vehicle_views.get(vid)
	_visual_vehicle_state[vid] = {"location": "departed", "bay": -1, "onboard": 0}
	board_view.highlight_slot = -1
	if vv == null:
		return
	vv.set_hint_highlight(false)
	if instant_animations:
		vv.visible = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()
		return
	_departing_vehicles[vid] = true
	_run_departure_animation(vid, speed, _departure_generation)


func _run_departure_animation(vid: String, speed: float, generation: int) -> void:
	var vv: Control = _vehicle_views.get(vid)
	if vv == null:
		_departing_vehicles.erase(vid)
		return
	while is_inside_tree() and generation == _departure_generation \
			and (_animations_paused or _departures_in_flight > 0 or _arrivals_in_flight > 0):
		await get_tree().process_frame
	if not is_inside_tree() or generation != _departure_generation:
		if generation == _departure_generation:
			_departing_vehicles.erase(vid)
		return
	_departures_in_flight += 1
	var center: Vector2 = vv.position + vv.pivot_offset
	var lane_y: float = board_view.parking_lane_center_y()
	var back_dir := Vector2(cos(deg_to_rad(45.0)), sin(deg_to_rad(45.0)))
	var reverse_dist: float = max(0.0, (lane_y - center.y) / max(0.001, back_dir.y))
	var lane_center: Vector2 = center + back_dir * reverse_dist
	var rev_time: float = clampf(reverse_dist / 420.0, 0.18, 0.55) / speed
	var turn_time: float = 0.20 / speed
	var out_center := Vector2(-vv.size.x * 0.85 - 40.0, lane_center.y)
	var drive_dist: float = max(1.0, lane_center.distance_to(out_center))
	var drive_time: float = max(0.25, drive_dist / 520.0) / speed
	var tw: Tween = _make_tween()
	tw.tween_property(vv, "position", lane_center - vv.size * 0.5, rev_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(vv, "rotation", deg_to_rad(180.0), turn_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(vv, "position", out_center - vv.size * 0.5, drive_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_departure_tweens[vid] = tw
	tw.finished.connect(_on_departure_finished.bind(vid, tw, generation))


func _on_departure_finished(vid: String, tw: Tween, generation: int) -> void:
	if generation != _departure_generation:
		return
	if _departure_tweens.get(vid) == tw:
		_departure_tweens.erase(vid)
	_departing_vehicles.erase(vid)
	_departures_in_flight = max(0, _departures_in_flight - 1)
	var vv: Control = _vehicle_views.get(vid)
	if vv != null:
		vv.visible = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.rotation = deg_to_rad(180.0)
		vv.queue_redraw()


func _cancel_pre_exit(vehicle_id: String) -> void:
	_pre_exit_vehicles.erase(vehicle_id)
	if _pre_exit_tweens.has(vehicle_id):
		var tw: Tween = _pre_exit_tweens[vehicle_id]
		if tw != null and tw.is_valid() and tw.is_running():
			tw.kill()
		_pre_exit_tweens.erase(vehicle_id)


func _cancel_all_pre_exits() -> void:
	for vid in _pre_exit_tweens.keys():
		var tw: Tween = _pre_exit_tweens[vid]
		if tw != null and tw.is_valid() and tw.is_running():
			tw.kill()
	_pre_exit_tweens.clear()
	_pre_exit_vehicles.clear()


func _on_pre_exit_finished(vid: String, tw: Tween) -> void:
	if not _pre_exit_tweens.has(vid) or _pre_exit_tweens.get(vid) != tw:
		return
	_pre_exit_tweens.erase(vid)
	var vv: Control = _vehicle_views.get(vid)
	if vv != null and str((_visual_vehicle_state.get(vid, {}) as Dictionary).get("location", "")) == "transit":
		vv.visible = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()


func _garage_exit_travel_distance(vv: Control, vec: Vector2) -> float:
	## Distance the vehicle centre must travel to leave the clipped CRT screen
	## along `vec` (plus half the view diagonal so the body is fully clipped).
	var screen_rect: Rect2 = board_view.garage_screen_rect()
	var center_board: Vector2 = _garage_layer.position + vv.position + vv.pivot_offset
	var t: float = INF
	if vec.x > 0.0001:
		t = min(t, (screen_rect.end.x - center_board.x) / vec.x)
	elif vec.x < -0.0001:
		t = min(t, (screen_rect.position.x - center_board.x) / vec.x)
	if vec.y > 0.0001:
		t = min(t, (screen_rect.end.y - center_board.y) / vec.y)
	elif vec.y < -0.0001:
		t = min(t, (screen_rect.position.y - center_board.y) / vec.y)
	if t == INF or t < 0.0:
		t = 0.0
	return max(24.0, t + vv.size.length() * 0.5 + 12.0)


func _garage_exit_duration(vv: Control, vec: Vector2, time_scale: float) -> float:
	# Match the blocked-bump drive speed (420 logical px/s, QUAD EASE_IN) so a
	# departing bus accelerates out of the garage at the same feel.
	var dist: float = _garage_exit_travel_distance(vv, vec)
	return max(0.12, dist / 420.0) / max(0.05, time_scale)


func _start_pre_exit_visual(vehicle_id: String, state_before: RefCounted) -> bool:
	## A queued legal dispatch starts leaving the garage immediately on tap,
	## like the overlapped exits of auto-play; its parking arrival is played
	## later, one bus at a time, when its queue turn comes.
	if instant_animations:
		_visual_vehicle_state[vehicle_id] = {"location": "transit", "bay": -1, "onboard": 0}
		_pre_exit_vehicles[vehicle_id] = true
		var vv_i: Control = _vehicle_views.get(vehicle_id)
		if vv_i != null:
			vv_i.visible = false
		return true
	var vv: Control = _vehicle_views.get(vehicle_id)
	if vv == null or not vv.visible or vv.get_parent() != _garage_layer:
		return false
	var idx: int = level.vehicle_index(vehicle_id)
	if idx < 0:
		return false
	var clear_res: Dictionary = Core.clear_corridor(level, state_before, vehicle_id)
	var angle_deg: int = int(level.vehicles[idx].pose_angle)
	if bool(clear_res.get("ok", false)):
		angle_deg = int(clear_res.get("angle", angle_deg))
	var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
	var exit_distance: float = _garage_exit_travel_distance(vv, vec)
	var out_pos: Vector2 = vv.position + vec * exit_distance
	var tscale: float = max(0.05, animation_speed_scale)
	_visual_vehicle_state[vehicle_id] = {"location": "transit", "bay": -1, "onboard": 0}
	_pre_exit_vehicles[vehicle_id] = true
	vv.set_hint_highlight(false)
	var tw: Tween = _make_tween()
	_pre_exit_tweens[vehicle_id] = tw
	tw.tween_property(vv, "position", out_pos, _garage_exit_duration(vv, vec, tscale)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.finished.connect(_on_pre_exit_finished.bind(vehicle_id, tw))
	return true


func _exit_demo() -> void:
	if not demo_mode:
		return
	_abort_runtime_animations()
	demo_mode = false
	level_select_requested.emit()


func _start_demo_playback() -> void:
	if not demo_mode or level == null:
		return
	await get_tree().process_frame
	while demo_mode and is_inside_tree() and mode == UI.READY:
		var wit: Array[String] = Solver.witness(level, state, solver_cache)
		if wit.is_empty():
			break
		_demo_internal_call = true
		await request_dispatch(str(wit[0]))
		_demo_internal_call = false
		if demo_mode and is_inside_tree() and mode == UI.READY:
			await _wait(0.35)
	if not demo_mode or not is_inside_tree():
		return
	if mode == UI.WON and demo_loop:
		if not instant_animations:
			await get_tree().create_timer(1.2 / max(0.05, animation_speed_scale)).timeout
		if demo_mode and is_inside_tree():
			_restart_level()
			_start_demo_playback()


func request_dispatch(vehicle_id: String) -> void:
	## Accepts bus taps at any active time: immediately when READY, or queued
	## while a cascade/feedback animation is resolving. A queued legal bus
	## immediately starts driving out of the garage; its parking arrival is
	## played later, one bus at a time, when its queue turn comes.
	if demo_mode and not _demo_internal_call:
		return
	if level == null or state == null:
		return
	if mode != UI.READY and mode != UI.RESOLVING:
		return
	var busy: bool = _dispatch_processing or _feedback_busy or mode == UI.RESOLVING
	if busy:
		_enqueue_dispatch(vehicle_id)
		return
	_clear_hint_visuals(true)
	_dispatch_processing = true
	var gen: int = _animation_generation
	await _execute_fresh_dispatch(vehicle_id)
	if gen != _animation_generation:
		return
	while gen == _animation_generation and mode == UI.READY and not _dispatch_queue.is_empty():
		var entry: Dictionary = _dispatch_queue.pop_front()
		await _execute_queued_entry(entry)
		if gen != _animation_generation:
			return
	if gen != _animation_generation:
		return
	if mode != UI.READY:
		_dispatch_queue.clear()
	_dispatch_processing = false


func _enqueue_dispatch(vehicle_id: String) -> bool:
	if not _vehicle_views.has(vehicle_id):
		return false
	for raw_entry in _dispatch_queue:
		if str((raw_entry as Dictionary).get("vehicle_id", "")) == vehicle_id:
			return false
	var vs: Dictionary = _visual_vehicle_state.get(vehicle_id, {})
	if str(vs.get("location", "")) != "garage":
		return false
	if _preview_terminal:
		return false
	# Precompute the queued action against the logical state after all already
	# accepted actions (Core remains the sole rules authority). The same result
	# is replayed later when this queue entry gets its visual turn.
	var previous_state: RefCounted = _preview_state if _preview_state != null else state
	if previous_state == null:
		return false
	var result = Core.apply_action(level, previous_state, vehicle_id, {"solver_cache": solver_cache})
	_clear_hint_visuals(true)
	var entry: Dictionary = {
		"vehicle_id": vehicle_id,
		"previous_state": previous_state,
		"result": result,
		"pre_exit": false,
		"cue_played": false,
	}
	if result.ok:
		_preview_state = result.state_after
		_preview_terminal = result.outcome != GameState.OUTCOME_ONGOING
		if _start_pre_exit_visual(vehicle_id, previous_state):
			entry["pre_exit"] = true
			entry["cue_played"] = true
			if audio_service != null:
				audio_service.play_cue("dispatch")
	_dispatch_queue.append(entry)
	return true


func _execute_fresh_dispatch(vehicle_id: String) -> void:
	var previous_state: RefCounted = state
	var solver_t0: int = Time.get_ticks_usec()
	var result = Core.apply_action(level, previous_state, vehicle_id, {"solver_cache": solver_cache})
	var solver_usec: int = Time.get_ticks_usec() - solver_t0
	if perf_probe_enabled:
		print("OPERATOR_PERF action vehicle=%s ok=%s outcome=%s usec=%d cache_winnable=%d" % [
			vehicle_id, str(result.ok), str(result.outcome), solver_usec,
			(solver_cache.get("winnable", {}) as Dictionary).size(),
		])
	_preview_state = result.state_after if result.ok else previous_state
	_preview_terminal = result.ok and result.outcome != GameState.OUTCOME_ONGOING
	await _run_dispatch_result(vehicle_id, previous_state, result, false, false)


func _execute_queued_entry(entry: Dictionary) -> void:
	var vehicle_id: String = str(entry.get("vehicle_id", ""))
	var previous_state: RefCounted = entry.get("previous_state", null)
	var result = entry.get("result", null)
	var pre_exit: bool = bool(entry.get("pre_exit", false))
	var cue_played: bool = bool(entry.get("cue_played", false))
	if pre_exit:
		_cancel_pre_exit(vehicle_id)
		var vv: Control = _vehicle_views.get(vehicle_id)
		if vv != null:
			vv.visible = false
	await _run_dispatch_result(vehicle_id, previous_state, result, pre_exit, cue_played)


func _run_dispatch_result(
	vehicle_id: String,
	previous_state: RefCounted,
	result: RefCounted,
	skip_garage_exit: bool,
	cue_already_played: bool
) -> void:
	var gen: int = _animation_generation
	if not result.ok:
		await _handle_rejected_action(vehicle_id, result)
		if gen != _animation_generation:
			return
		sequence_finished.emit()
		return

	if not run_timer.is_started() and not demo_mode:
		run_timer.start()
	if audio_service != null and not cue_already_played:
		audio_service.play_cue("dispatch")
	var outcome: int = result.outcome
	if outcome == GameState.OUTCOME_AUTO_FINISH \
			or outcome == GameState.OUTCOME_WIN \
			or outcome == GameState.OUTCOME_DEADLOCK_LOSS \
			or outcome == GameState.OUTCOME_DOOMED_LOSS:
		run_timer.stop()

	mode = UI.RESOLVING
	overlay_view.set_mode(mode)
	_visual_waiting = _copy_string_array(previous_state.waiting_slots)
	_visual_feed_cursor = previous_state.feed_cursor
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_apply_visuals_to_board()

	await _play_events(result.events, skip_garage_exit)
	if gen != _animation_generation:
		return
	_apply_state_to_view(result.state_after)

	if outcome == GameState.OUTCOME_AUTO_FINISH:
		mode = UI.AUTO_FINISHING
		overlay_view.set_mode(mode)
		var auto_res = Core.auto_finish(level, result.state_after)
		if auto_res.ok:
			await _play_auto_finish(auto_res, result.state_after)
			if gen != _animation_generation:
				return
			_apply_state_to_view(auto_res.state_after)
			await _finish_run(GameState.OUTCOME_WIN)
		else:
			await _finish_run(GameState.OUTCOME_DEADLOCK_LOSS)
	elif outcome == GameState.OUTCOME_WIN:
		await _finish_run(GameState.OUTCOME_WIN)
	elif outcome == GameState.OUTCOME_DEADLOCK_LOSS:
		await _finish_run(GameState.OUTCOME_DEADLOCK_LOSS)
	elif outcome == GameState.OUTCOME_DOOMED_LOSS:
		await _finish_run(GameState.OUTCOME_DOOMED_LOSS)
	else:
		if gen != _animation_generation:
			return
		mode = UI.READY
		overlay_view.set_mode(mode)
		_refresh_overlay_result()
		sequence_finished.emit()


func request_hint() -> Dictionary:
	## Call Frank: one proven winning dispatch highlighted for the player.
	## Never dispatches, mutates GameState or pauses the timer. No charge when
	## no winning move exists.
	last_frank_call = {"ok": false, "vehicle_id": "", "quip": "", "reason": "not_ready"}
	if demo_mode or mode != UI.READY or _feedback_busy or level == null or state == null or run_outcome != GameState.OUTCOME_ONGOING:
		return last_frank_call
	var next: Dictionary = Solver.next_winning_action(level, state, solver_cache)
	var quip: String = _frank_quips.next_quip() if _frank_quips != null else ""
	_frank_serial += 1
	var serial: int = _frank_serial
	if bool(next.get("ok", false)):
		hint_calls += 1
		current_run_assisted = true
		hint_vehicle_id = str(next.get("vehicle_id", ""))
		_set_hint_highlight(hint_vehicle_id)
		if audio_service != null:
			audio_service.play_cue("frank")
		if not instant_animations:
			Input.vibrate_handheld(35)
		last_frank_call = {
			"ok": true, "vehicle_id": hint_vehicle_id, "quip": quip,
			"hint_calls": hint_calls, "reason": "",
		}
	else:
		hint_vehicle_id = ""
		_clear_hint_highlight()
		if audio_service != null:
			audio_service.play_cue("frank")
		last_frank_call = {
			"ok": false, "vehicle_id": "", "quip": quip,
			"hint_calls": hint_calls, "reason": str(next.get("reason", "not_winnable")),
		}
	overlay_view.show_frank_quip(quip)
	if instant_animations:
		overlay_view.frank_progress = 1.0
	else:
		_animate_frank_quip(serial)
	return last_frank_call


func _animate_frank_quip(serial: int) -> void:
	if overlay_view == null:
		return
	var tscale: float = max(0.05, animation_speed_scale)
	var tw: Tween = _make_tween()
	tw.tween_property(overlay_view, "frank_progress", 1.0, 0.14 / tscale).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	await get_tree().create_timer(2.2 / tscale).timeout
	if not is_inside_tree() or serial != _frank_serial:
		return
	if mode == UI.READY:
		_clear_hint_visuals(true)


func _set_hint_highlight(vehicle_id: String) -> void:
	for vid in _vehicle_views.keys():
		var v: Control = _vehicle_views[vid]
		if v != null:
			v.set_hint_highlight(false)
	hint_vehicle_id = vehicle_id
	var vv: Control = _vehicle_views.get(vehicle_id)
	if vv != null:
		vv.set_hint_highlight(true)


func _clear_hint_highlight() -> void:
	for vid in _vehicle_views.keys():
		var vv: Control = _vehicle_views[vid]
		if vv != null:
			vv.set_hint_highlight(false)
	hint_vehicle_id = ""


func _clear_hint_visuals(clear_quip: bool) -> void:
	_clear_hint_highlight()
	if clear_quip:
		_frank_serial += 1
		if overlay_view != null:
			overlay_view.hide_frank_quip()


func set_next_level(next_id: String) -> void:
	next_level_id = next_id
	if overlay_view != null:
		overlay_view.set_next_available(next_level_id != "")


func _request_next_level() -> void:
	if mode != UI.WON or next_level_id == "":
		return
	next_level_requested.emit(next_level_id)


func _request_vault() -> void:
	if demo_mode:
		return
	if mode != UI.READY and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS:
		return
	if not vault_available or level == null or state == null:
		return
	if run_timer.is_running() or run_timer.is_paused():
		run_timer.stop()
	_abort_runtime_animations()
	# Snap to the last applied logical state so the suction starts from a clean
	# board even if Vault was pressed mid-cascade.
	_apply_state_to_view(state)
	_feedback_busy = true
	_clear_hint_visuals(true)
	if audio_service != null:
		audio_service.play_cue("vault")
	mode = UI.VAULTING
	overlay_view.set_mode(mode)
	overlay_view.vault_progress = 0.0
	board_view.vault_target = overlay_view._vault_door_center()
	board_view.vault_suction = 0.0
	board_view.queue_redraw()
	if not instant_animations:
		var tscale: float = max(0.05, animation_speed_scale)
		var tw: Tween = _make_tween()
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
	_clear_dispatch_queue()
	_feedback_busy = false
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	score_breakdown = {}
	hint_calls = 0
	hint_vehicle_id = ""
	current_run_assisted = false
	mode = UI.MENU
	_clear_hint_visuals(true)
	_clear_result()
	overlay_view.set_mode(mode)
	if did_vault:
		level_vaulted.emit(lid)
	level_select_requested.emit()


func _finish_run(outcome: int) -> void:
	var gen: int = _animation_generation
	var elapsed_at_finish: int = run_timer.elapsed_ms()
	# Let any still-driving full buses finish leaving the viewport before the
	# result/fail overlay appears; boarding has already finished continuously.
	while is_inside_tree() and (
		_animations_paused or not _departing_vehicles.is_empty()
		or _departures_in_flight > 0 or _arrivals_in_flight > 0
	):
		await get_tree().process_frame
	if gen != _animation_generation:
		return
	_dispatch_queue.clear()
	_preview_state = null
	_preview_terminal = false
	_cancel_all_pre_exits()
	run_outcome = outcome
	final_elapsed_ms = elapsed_at_finish
	if outcome == GameState.OUTCOME_WIN:
		current_run_assisted = hint_calls > 0
		score_breakdown = Scoring.compute(level, final_elapsed_ms, hint_calls)
		placeholder_score = int(score_breakdown.get("finalScore", 0))
		mode = UI.WON
		if not demo_mode and save_store != null and level != null:
			level_record = save_store.record_win(
				level.id,
				placeholder_score,
				level.rules_version,
				int(score_breakdown.get("scoreVersion", Scoring.SCORE_VERSION)),
				current_run_assisted
			)
			var best_raw: Variant = level_record.get("bestScore", null)
			best_score = int(best_raw) if best_raw != null else placeholder_score
		vault_available = false
		if overlay_view != null:
			overlay_view.set_vault_available(false)
		if audio_service != null:
			audio_service.play_cue("win")
	elif outcome == GameState.OUTCOME_DEADLOCK_LOSS:
		score_breakdown = {}
		placeholder_score = 0
		mode = UI.DEADLOCK_LOSS
		if audio_service != null:
			audio_service.play_cue("fail")
	else:
		score_breakdown = {}
		placeholder_score = 0
		mode = UI.DOOMED_LOSS
		if audio_service != null:
			audio_service.play_cue("fail")
	_refresh_overlay_result()
	overlay_view.set_mode(mode)
	board_view.queue_redraw()
	sequence_finished.emit()
	run_finished.emit(outcome)


func _handle_rejected_action(vehicle_id: String, result: RefCounted) -> void:
	var reason: String = str(result.reason)
	last_feedback_kind = ""
	if reason == "blocked":
		last_feedback_kind = "blocked"
		if audio_service != null:
			audio_service.play_cue("blocked")
		await _play_blocked_bump(vehicle_id)
	elif reason == "parking_full":
		last_feedback_kind = "parking_full"
		if audio_service != null:
			audio_service.play_cue("parking_full")
		await _play_parking_full(vehicle_id)
	else:
		await get_tree().process_frame


func _play_blocked_bump(vehicle_id: String) -> void:
	var gen: int = _animation_generation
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
	# Phase 1: the tapped bus drives forward to exact contact. The blocker must
	# stay still until it is actually bumped.
	var move_tween: Tween = _make_tween()
	move_tween.tween_property(vv, "position", target_pos, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await move_tween.finished
	if gen != _animation_generation:
		return
	vv.position = target_pos
	# Phase 2: at contact the blocker starts shaking while the bumped bus backs
	# off to its original position.
	var return_tween: Tween = _make_tween()
	return_tween.tween_property(vv, "position", base_pos, 0.12 / tscale).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var blocker_base: Vector2 = Vector2.ZERO
	var shake: Tween = null
	if blocker != null:
		blocker_base = blocker.position
		var perp := Vector2(-vec.y, vec.x)
		shake = _make_tween()
		for i in range(4):
			var sgn: float = 1.0 if i % 2 == 0 else -1.0
			shake.tween_property(blocker, "position", blocker_base + perp * sgn * 4.0, 0.035 / tscale)
		shake.tween_property(blocker, "position", blocker_base, 0.035 / tscale)
	await return_tween.finished
	if gen != _animation_generation:
		return
	if blocker != null:
		if shake != null and shake.is_running():
			await shake.finished
		if gen != _animation_generation:
			return
		blocker.position = blocker_base
	vv.position = base_pos
	_feedback_busy = false


func _play_parking_full(vehicle_id: String) -> void:
	var gen: int = _animation_generation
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
	var tween: Tween = _make_tween()
	tween.tween_property(vv, "position", base_pos + nudge, 0.08 / tscale2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(vv, "position", base_pos, 0.12 / tscale2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	var shake: Tween = _make_tween()
	shake.tween_property(board_view, "parking_shake_offset", Vector2(8, 0), 0.04 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2(-8, 0), 0.06 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2(6, 0), 0.05 / tscale2)
	shake.tween_property(board_view, "parking_shake_offset", Vector2.ZERO, 0.05 / tscale2)
	var warn: Tween = _make_tween()
	warn.tween_property(board_view, "parking_warning", 1.0, 0.05 / tscale2)
	warn.tween_property(board_view, "parking_warning", 0.0, 0.15 / tscale2)
	await tween.finished
	if gen != _animation_generation:
		return
	if shake.is_running():
		await shake.finished
	if gen != _animation_generation:
		return
	if warn.is_running():
		await warn.finished
	if gen != _animation_generation:
		return
	board_view.parking_shake_offset = Vector2.ZERO
	board_view.parking_warning = 0.0
	vv.position = base_pos
	_feedback_busy = false


func _play_events(events: Array, auto_finish_phase: bool) -> void:
	var gen: int = _animation_generation
	var total: int = events.size()
	var boarding_step: int = 0
	for i in range(total):
		if gen != _animation_generation:
			return
		var ev: Dictionary = events[i]
		var ev_type: String = str(ev.get("type", ""))
		var speed: float = 1.0
		if i >= 24:
			speed = 1.5
		elif i >= 12:
			speed = 1.25
		speed *= max(0.05, animation_speed_scale)
		match ev_type:
			"vehicle_dispatched":
				await _animate_vehicle_dispatched(ev, auto_finish_phase, speed)
			"tourist_boarded":
				if audio_service != null:
					audio_service.play_cue("boarding", boarding_step)
				boarding_step += 1
				await _animate_tourist_boarded(ev, speed)
			"slot_refilled":
				if audio_service != null:
					audio_service.play_cue("refill")
				await _animate_slot_refilled(ev, speed)
			"vehicle_departed":
				if audio_service != null:
					audio_service.play_cue("departure")
				# Non-blocking: boarding into other buses continues while this
				# bus backs out; arrivals wait for the lane to clear.
				_start_vehicle_departure(ev, speed)
			"outcome_changed":
				pass
		if gen != _animation_generation:
			return
		board_view.queue_redraw()
	board_view.highlight_slot = -1
	board_view.queue_redraw()
	_apply_visuals_to_board()


func _animate_vehicle_dispatched(ev: Dictionary, auto_finish_phase: bool, speed: float) -> void:
	var gen: int = _animation_generation
	var vid: String = str(ev.get("vehicle_id", ""))
	var bay: int = int(ev.get("bay", 0))
	var idx: int = level.vehicle_index(vid)
	var vv: Control = _vehicle_views.get(vid)
	if vv == null:
		return
	_cancel_pre_exit(vid)
	_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
	var footprint := Vector2i(level.vehicles[idx].length, level.vehicles[idx].width)
	var vis: Dictionary = board_view.parking_vehicle_visual(bay, footprint)
	if instant_animations:
		_place_vehicle_in_parking(vv, bay, footprint)
		return
	if not auto_finish_phase:
		# Drive straight out of the garage CRT camera viewport along the clear corridor.
		var clear_res: Dictionary = Core.clear_corridor(level, state, vid)
		var angle_deg: int = int(level.vehicles[idx].pose_angle)
		if bool(clear_res.get("ok", false)):
			angle_deg = int(clear_res.get("angle", angle_deg))
		var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
		var exit_distance: float = _garage_exit_travel_distance(vv, vec)
		var out_pos: Vector2 = vv.position + vec * exit_distance
		vv.set_hint_highlight(false)
		var move_tween: Tween = _make_tween()
		move_tween.tween_property(vv, "position", out_pos, _garage_exit_duration(vv, vec, speed)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await move_tween.finished
		if gen != _animation_generation:
			return
		vv.visible = false
		await _wait(0.07 / speed)
		if gen != _animation_generation:
			return
	# Terminal arrival waits until any departing bus has cleared the viewport
	# (road clear), then appears from the fixed right side in the drive lane.
	await _wait_until_road_clear_for_arrival()
	if gen != _animation_generation:
		return
	_arrivals_in_flight += 1
	var target_center: Vector2 = vis["center"]
	var target_size: Vector2 = vis["size"]
	var target_rot: float = deg_to_rad(float(vis["angle"]))
	var lane_y: float = board_view.parking_lane_center_y()
	var entry_rot: float = deg_to_rad(180.0)
	_move_vehicle_to_layer(vv, _parking_layer)
	vv.size = target_size
	vv.pivot_offset = target_size * 0.5
	vv.rotation = entry_rot
	vv.set_hint_highlight(false)
	var start_center := Vector2(board_view.size.x + target_size.x * 0.75 + 20.0, lane_y)
	var approach_dx: float = max(18.0, target_size.x * 0.18)
	var approach_center := Vector2(target_center.x + (lane_y - target_center.y) + approach_dx, lane_y)
	vv.position = start_center - target_size * 0.5
	vv.modulate = Color.WHITE
	vv.visible = true
	vv.queue_redraw()
	var lane_dist: float = max(1.0, start_center.distance_to(approach_center))
	var lane_time: float = clampf(lane_dist / 520.0, 0.22, 0.85) / speed
	var lane_tween: Tween = _make_tween()
	lane_tween.tween_property(vv, "position", approach_center - target_size * 0.5, lane_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await lane_tween.finished
	if gen != _animation_generation:
		return
	var park_time: float = 0.30 / speed
	var park_tween: Tween = _make_tween()
	park_tween.set_parallel(true)
	park_tween.tween_property(vv, "position", target_center - target_size * 0.5, park_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	park_tween.tween_property(vv, "rotation", target_rot, park_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await park_tween.finished
	if gen != _animation_generation:
		return
	vv.position = target_center - target_size * 0.5
	vv.rotation = target_rot
	_arrivals_in_flight = max(0, _arrivals_in_flight - 1)

func _move_vehicle_to_layer(vv: Control, layer: Control) -> void:
	if vv.get_parent() == layer:
		return
	var old_parent: Node = vv.get_parent()
	if old_parent != null:
		old_parent.remove_child(vv)
	layer.add_child(vv)


func _place_vehicle_in_parking(vv: Control, bay: int, footprint: Vector2i) -> void:
	var vis: Dictionary = board_view.parking_vehicle_visual(bay, footprint)
	if vis.is_empty():
		return
	_move_vehicle_to_layer(vv, _parking_layer)
	var center: Vector2 = vis["center"]
	var dims: Vector2 = vis["size"]
	vv.size = dims
	vv.pivot_offset = dims * 0.5
	vv.rotation = deg_to_rad(float(vis["angle"]))
	vv.position = center - dims * 0.5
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
	var gen: int = _animation_generation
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
		var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
		var token: Control = TouristToken.new()
		token.color_id = color
		token.size = Vector2(d, d)
		token.position = slot_rect.get_center() - Vector2(d, d) * 0.5
		board_view.add_child(token)
		var vv_global_center: Vector2 = vv.get_global_transform_with_canvas() * (vv.size * 0.5)
		var center_in_board: Vector2 = board_view.get_global_transform_with_canvas().affine_inverse() * vv_global_center
		var target: Vector2 = center_in_board - Vector2(d, d) * 0.5
		var move_time: float = 0.24 / speed
		var tween: Tween = _make_tween()
		tween.set_parallel(true)
		tween.tween_property(token, "position", target, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(token, "modulate", Color(1, 1, 1, 0), 0.06 / speed).set_delay(max(0.0, move_time - 0.05 / speed))
		await tween.finished
		if is_instance_valid(token):
			token.queue_free()
		if gen != _animation_generation:
			return
	else:
		await _wait(0.12 / speed)


func _animate_slot_refilled(ev: Dictionary, speed: float) -> void:
	var gen: int = _animation_generation
	var slot: int = int(ev.get("slot", -1))
	var color: String = str(ev.get("color", ""))
	var slot_rect: Rect2 = board_view.waiting_slot_rect(slot) if slot >= 0 else Rect2()
	var source_queue: int = -1
	if _visual_feed_cursor >= 0 and _visual_feed_cursor < level.feed_sources.size():
		source_queue = int(level.feed_sources[_visual_feed_cursor])
	var source_center: Vector2 = slot_rect.get_center() if slot >= 0 else Vector2.ZERO
	if source_queue >= 0:
		source_center = board_view.queue_token_center(source_queue, 0)
	# Keep the waiting slot visually empty until the refill tourist arrives from
	# the supplying queue's front position.
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = ""
		board_view.highlight_slot = slot
	_visual_feed_cursor = min(_visual_feed_cursor + 1, level.feed_stream.size())
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_apply_visuals_to_board()
	if instant_animations:
		if slot >= 0 and slot < _visual_waiting.size():
			_visual_waiting[slot] = color
			_apply_visuals_to_board()
		board_view.highlight_slot = -1
		board_view.queue_redraw()
		return
	if slot >= 0 and slot < _visual_waiting.size():
		var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
		var token: Control = TouristToken.new()
		token.color_id = color
		token.size = Vector2(d, d)
		token.position = source_center - Vector2(d, d) * 0.5
		board_view.add_child(token)
		var move_time: float = 0.16 / speed
		var tween: Tween = _make_tween()
		tween.tween_property(token, "position", slot_rect.get_center() - Vector2(d, d) * 0.5, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		await tween.finished
		if is_instance_valid(token):
			token.queue_free()
		if gen != _animation_generation:
			return
		_visual_waiting[slot] = color
		_apply_visuals_to_board()
	else:
		await _wait(0.10 / speed)
		if gen != _animation_generation:
			return
	board_view.highlight_slot = -1
	board_view.queue_redraw()


func _play_auto_finish(auto_result: RefCounted, trigger_state: RefCounted) -> void:
	var gen: int = _animation_generation
	var remaining_ids: Array[String] = []
	for i in range(level.vehicles.size()):
		if (trigger_state.garage_mask & (1 << i)) != 0:
			remaining_ids.append(level.vehicles[i].id)
	if not instant_animations and not remaining_ids.is_empty():
		var tween: Tween = _make_tween()
		tween.set_parallel(true)
		var any: bool = false
		var tscale_af: float = max(0.05, animation_speed_scale)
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
			var exit_distance: float = _garage_exit_travel_distance(vv, vec)
			var out_pos: Vector2 = vv.position + vec * exit_distance
			var af_duration: float = _garage_exit_duration(vv, vec, tscale_af)
			tween.tween_property(vv, "position", out_pos, af_duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tween.tween_property(vv, "modulate:a", 0.0, af_duration)
			any = true
		if any:
			await tween.finished
		if gen != _animation_generation:
			return
	for vid2 in remaining_ids:
		var vv2: Control = _vehicle_views.get(vid2)
		if vv2 != null:
			vv2.visible = false
			vv2.modulate = Color.WHITE
			vv2.scale = Vector2.ONE
			vv2.set_hint_highlight(false)
			vv2.queue_redraw()
		_visual_vehicle_state[vid2] = {"location": "transit", "bay": -1, "onboard": 0}
	await _play_events(auto_result.events, true)

func _wait(seconds: float) -> void:
	if instant_animations:
		return
	var remaining: float = seconds / max(0.05, animation_speed_scale)
	var gen: int = _animation_generation
	while remaining > 0.0 and is_inside_tree() and gen == _animation_generation:
		if _animations_paused:
			await get_tree().process_frame
			continue
		await get_tree().process_frame
		remaining -= get_process_delta_time()


func _apply_state_to_view(new_state: RefCounted) -> void:
	state = new_state
	_clear_hint_highlight()
	var parked_by_index: Dictionary = {}
	for p in state.parked:
		parked_by_index[p.vehicle_index] = p
	_visual_vehicle_state.clear()
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		var vv: Control = _vehicle_views[v.id]
		if _pre_exit_vehicles.has(v.id):
			# A queued legal bus may already be driving out of the garage while
			# the previous action's state is being applied; keep its visual
			# transit untouched until its own queue turn brings it to parking.
			_visual_vehicle_state[v.id] = {"location": "transit", "bay": -1, "onboard": 0}
			continue
		if _departing_vehicles.has(v.id):
			# Full bus departure runs asynchronously while cascades continue;
			# keep its view/tween alive until it leaves the viewport.
			_visual_vehicle_state[v.id] = {"location": "departed", "bay": -1, "onboard": 0}
			continue
		if (state.garage_mask & (1 << i)) != 0:
			_visual_vehicle_state[v.id] = {"location": "garage", "bay": -1, "onboard": 0}
		elif parked_by_index.has(i):
			var p = parked_by_index[i]
			_visual_vehicle_state[v.id] = {"location": "parking", "bay": p.bay, "onboard": p.onboard}
		else:
			_visual_vehicle_state[v.id] = {"location": "departed", "bay": -1, "onboard": 0}
		vv.set_hint_highlight(false)
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()
	_visual_waiting = _copy_string_array(state.waiting_slots)
	_visual_feed_cursor = state.feed_cursor
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	_position_vehicle_views_from_visual()
	_apply_visuals_to_board()
	_refresh_overlay_result()
	overlay_view.set_mode(mode)
	overlay_view.queue_redraw()
	state_changed.emit()


func _refresh_overlay_result() -> void:
	if overlay_view == null:
		return
	if mode == UI.WON and not score_breakdown.is_empty():
		overlay_view.set_result_breakdown(score_breakdown)
	else:
		overlay_view.set_result(final_elapsed_ms, placeholder_score)


func _clear_result() -> void:
	if overlay_view != null:
		overlay_view.set_result(0, 0)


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
	var screen_rect: Rect2 = board_view.garage_screen_rect()
	_garage_layer.position = screen_rect.position
	_garage_layer.size = screen_rect.size.max(Vector2(1.0, 1.0))
	if _garage_fx != null:
		_garage_fx.position = screen_rect.position
		_garage_fx.size = screen_rect.size.max(Vector2(1.0, 1.0))
	_parking_layer.position = Vector2.ZERO
	_parking_layer.size = board_view.size
	for vid in _vehicle_views.keys():
		var vv: Control = _vehicle_views[vid]
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		var loc: String = str(vs.get("location", "departed"))
		if _departing_vehicles.has(vid):
			continue
		if loc == "garage":
			var idx: int = level.vehicle_index(vid)
			_place_vehicle_in_garage(vv, idx)
		elif loc == "parking":
			var idx2: int = level.vehicle_index(vid)
			var bay: int = int(vs.get("bay", 0))
			var footprint := Vector2i(level.vehicles[idx2].length, level.vehicles[idx2].width)
			_place_vehicle_in_parking(vv, bay, footprint)
		elif loc == "transit":
			# Pre-exit tween owns this view until its queued turn takes over.
			continue
		else:
			vv.visible = false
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
