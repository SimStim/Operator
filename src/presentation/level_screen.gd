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
const CrtMonitorView = preload("res://src/presentation/crt_monitor_view.gd")
const TouristToken = preload("res://src/presentation/tourist_token.gd")
const Palette = preload("res://src/themes/default_palette.gd")
const UI = preload("res://src/presentation/ui_state.gd")
const Geometry = preload("res://src/core/geometry.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const DEFAULT_LEVEL_PATH: String = "res://data/levels/level-0001.json"

signal state_changed
signal sequence_finished
signal run_finished(outcome: int)
signal next_level_requested(level_id: String)
signal level_select_requested
signal vault_screen_requested
signal level_vaulted(level_id: String)
signal idle_timeout

var level_path: String = DEFAULT_LEVEL_PATH
var save_path: String = SaveStore.DEFAULT_PATH
var instant_animations: bool = false
var animation_speed_scale: float = 1.0
var timer_clock: Callable = Callable()
var last_feedback_kind: String = ""
var demo_mode: bool = false
var demo_loop: bool = true
var auto_play_idle_seconds: float = 15.0
var _demo_internal_call: bool = false
var _auto_play_active: bool = false
var _demo_playback_serial: int = 0
var _demo_idle_elapsed: float = 0.0
const PASS_WAVE_SECONDS: float = 0.16
const BOARDING_FLIGHT_SECONDS: float = 0.72
const REFILL_FLIGHT_SECONDS: float = 0.48 / 1.5
const QUEUE_SHIFT_SECONDS: float = 0.20 / 1.5
const DEMO_HIGHLIGHT_SECONDS: float = 0.65
const AUTO_RESOLVE_SPEED_MULTIPLIER: float = 3.0

var _dispatch_queue: Array = []  # kept empty; actions apply immediately (non-blocking workflow)
var _dispatch_processing: bool = false
var _preview_state: RefCounted = null
var _preview_terminal: bool = false
var _departing_vehicles: Dictionary = {}  # vid -> true while a full bus's departure animation is active
var _departure_tweens: Dictionary = {}  # vid -> Tween
var _departures_in_flight: int = 0
var _arrivals_in_flight: int = 0
var _departure_generation: int = 0
var _active_tweens: Array[Tween] = []
var _paused_tweens: Array[Tween] = []
var _animations_paused: bool = false
var _animation_generation: int = 0
var _visual_jobs: int = 0
var _pending_terminal_outcome: int = -1
var _vehicle_jobs: Dictionary = {}  # vid -> Array[Dictionary{job, gen}]
var _vehicle_job_active: Dictionary = {}  # vid -> true while worker coroutine runs
var _approach_wait_queue: Array = []  # approaching vids waiting to be assigned a vacant bay (FIFO)
var _preferred_bays: Dictionary = {}  # vid -> core bay preference while waiting for assignment
var _followup_order: Array = []  # pending {events, ready} in dispatch/logical order
var _lane_owner_vid: String = ""  # single bus currently using the terminal drive lane
var _lane_arrival_queue: Array = []  # approaching buses waiting for lane access (priority)
var _lane_departure_queue: Array = []  # departing buses waiting for lane access

var save_store_override: RefCounted = null
var save_store: RefCounted = null
var progression_override: RefCounted = null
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
var _pre_about_mode: String = ""
var _about_timer_was_running: bool = false
var perf_probe_enabled: bool = false
var _perf_frames: int = 0
var _perf_delta_sum: float = 0.0
var _perf_delta_max: float = 0.0
var auto_resolution_count: int = 0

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
var _garage_monitor: Control = null
var _parking_layer: Control = null
var _vehicle_views: Dictionary = {}
var _visual_vehicle_state: Dictionary = {}
var _visual_waiting: Array[String] = []
var _visual_feed_cursor: int = 0
var _visual_queues_remaining: Array = []
var _followup_visual_queue: Array = []
var _followup_visual_worker_running: bool = false
var _feedback_busy: bool = false
var _preconfirm_mode: String = ""
var _confirm_timer_was_running: bool = false
var _prevault_mode: String = ""
var _vault_timer_was_running: bool = false
var _vault_confirm_action: String = "vault_open"
var _app_paused: bool = false
var _paused_by_background: bool = false
var _android_back_guard_until_ms: int = 0
var _license_drag_active: bool = false
var _license_drag_moved: bool = false
var _license_drag_last_y: float = 0.0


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
	Palette.apply_settings(save_store.get_settings())
	_load_level()
	set_process(true)
	resized.connect(_on_resized)
	if demo_mode:
		call_deferred("_start_auto_play")
	if perf_probe_enabled:
		set_process(true)
		print("OPERATOR_PERF ready_ms=%d viewport=%dx%d godot=%s" % [
			Time.get_ticks_msec(),
			int(size.x), int(size.y),
			str(Engine.get_version_info().get("string", "")),
		])


func _process(delta: float) -> void:
	if demo_mode:
		_process_demo_idle(delta)
	else:
		_process_level_idle(delta)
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
	_garage_monitor = CrtMonitorView.new()
	board_view.add_child(_garage_monitor)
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
		overlay_view.set_settings(
			bool(saved_settings.get("sound", true)),
			bool(saved_settings.get("music", true)),
			bool(saved_settings.get("autoPlay", true)),
			str(saved_settings.get("theme", "system"))
		)
		if audio_service != null:
			audio_service.configure(bool(saved_settings.get("sound", true)), bool(saved_settings.get("music", true)))
	_refresh_level_record()
	overlay_view.demo_mode = demo_mode
	overlay_view.set_next_available(next_level_id != "" and not demo_mode)
	if demo_mode:
		vault_available = true
		overlay_view.set_vault_available(true)
		if board_view != null:
			board_view.vault_available = true

	mode = UI.READY
	run_outcome = GameState.OUTCOME_ONGOING
	final_elapsed_ms = 0
	placeholder_score = 0
	hint_calls = 0
	hint_vehicle_id = ""
	current_run_assisted = false
	score_breakdown = {}
	auto_resolution_count = 0
	run_timer.reset()
	var initial = Core.initial_state(level)
	_apply_state_to_view(initial)
	_clear_result()
	overlay_view.set_mode(mode)
	_on_resized()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Godot/Android can deliver the back request more than once per press.
		if OS.get_name() == "Android":
			var now_ms: int = Time.get_ticks_msec()
			if now_ms < _android_back_guard_until_ms:
				return
			_android_back_guard_until_ms = now_ms + 180
		_on_back_pressed()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = true
		_demo_idle_elapsed = 0.0
		if not _paused_by_background and mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT and mode != UI.SETTINGS and mode != UI.ABOUT and mode != UI.VAULTING and run_timer != null and run_timer.is_running():
			run_timer.pause()
			_paused_by_background = true
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_paused = false
		_demo_idle_elapsed = 0.0
		if save_store != null and Palette.apply_settings(save_store.get_settings()) and is_inside_tree():
			Palette.redraw_tree(get_tree().root)
		if _paused_by_background:
			_paused_by_background = false
			if mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT and mode != UI.SETTINGS and mode != UI.ABOUT and mode != UI.VAULTING and run_timer != null and run_timer.is_paused():
				run_timer.resume()


func _input(event: InputEvent) -> void:
	if _handle_about_license_input(event):
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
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
		# Android back arrives as NOTIFICATION_WM_GO_BACK_REQUEST; avoid
		# handling it a second time as a desktop Escape key.
		if OS.get_name() == "Android":
			return
		var key: InputEventKey = event
		if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.is_action_pressed("ui_cancel")):
			_on_back_pressed()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _handle_about_license_input(event: InputEvent) -> bool:
	if overlay_view == null or mode != UI.ABOUT or not overlay_view.about_license_open:
		_license_drag_active = false
		return false
	var scroll_step: float = float(Palette.BODY_FONT_SIZE) * 2.0
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			overlay_view.scroll_about_license(-scroll_step)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			overlay_view.scroll_about_license(scroll_step)
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_license_drag_active = true
				_license_drag_moved = false
				_license_drag_last_y = mb.position.y
			elif _license_drag_active:
				_license_drag_active = false
				if not _license_drag_moved:
					_handle_pointer(mb.position)
			return true
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _license_drag_active and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var dy: float = _license_drag_last_y - mm.position.y
			if absf(dy) > 6.0:
				_license_drag_moved = true
			if _license_drag_moved:
				overlay_view.scroll_about_license(dy)
				_license_drag_last_y = mm.position.y
		return _license_drag_active
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_license_drag_active = true
			_license_drag_moved = false
			_license_drag_last_y = st.position.y
		elif _license_drag_active:
			_license_drag_active = false
			if not _license_drag_moved:
				_handle_pointer(st.position)
		return true
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _license_drag_active:
			var dy2: float = _license_drag_last_y - sd.position.y
			if absf(dy2) > 6.0:
				_license_drag_moved = true
			if _license_drag_moved:
				overlay_view.scroll_about_license(dy2)
				_license_drag_last_y = sd.position.y
		return true
	return false


func _convert_demo_to_playable() -> void:
	if not demo_mode:
		return
	demo_mode = false
	if overlay_view != null:
		overlay_view.demo_mode = false
	# Start a clean, normal run from the initial state so auto-play progress is
	# never carried into the player's save/score.
	_restart_level()


func _handle_pointer(pos: Vector2) -> void:
	_demo_idle_elapsed = 0.0
	if demo_mode:
		if _auto_play_active:
			# Stop auto-play on any tap, but never swallow the tap: an icon
			# under the pointer still performs its own action.
			_stop_auto_play()
		var demo_button: String = overlay_view.button_at(pos)
		if demo_button == "":
			# Board tap: take over the level for normal play from its start.
			_convert_demo_to_playable()
		elif demo_button == "restart":
			# Restart while watching the demo should yield a playable level.
			_convert_demo_to_playable()
			return
		else:
			_on_overlay_button(demo_button)
			return
	match mode:
		UI.CONFIRM_FORFEIT, UI.CONFIRM_VAULT, UI.MENU, UI.WON, UI.DEADLOCK_LOSS, UI.DOOMED_LOSS, UI.SETTINGS, UI.ABOUT:
			var button: String = overlay_view.button_at(pos)
			if button != "":
				_on_overlay_button(button)
				return
			if (mode == UI.WON or mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS) and _vault_door_at(pos):
				_on_overlay_button("vault_door")
		UI.RESOLVING:
			# Top-bar menu buttons always remain active; bus taps apply
			# immediately against the latest logical state (no queue wait).
			var resolving_hud: String = overlay_view.button_at(pos)
			if resolving_hud != "":
				_on_overlay_button(resolving_hud)
				return
			if not _feedback_busy and _frank_billboard_at(pos):
				request_hint()
				return
			if _vault_door_at(pos):
				_on_overlay_button("vault_door")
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
			if _vault_door_at(pos):
				_on_overlay_button("vault_door")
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
			if _vault_door_at(pos):
				_on_overlay_button("vault_door")
				return
			var tapped: String = _vehicle_at(pos)
			if tapped != "":
				request_dispatch(tapped)


func _frank_billboard_at(pos: Vector2) -> bool:
	if board_view == null or demo_mode:
		return false
	return board_view.frank_billboard_rect().grow(6.0).has_point(pos)


func _vault_door_at(pos: Vector2) -> bool:
	if board_view == null or demo_mode or not vault_available:
		return false
	return board_view.vault_door_rect().grow(4.0).has_point(pos)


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
	if button.begins_with("settings_theme_"):
		_set_theme_setting(button.trim_prefix("settings_theme_"))
		return
	if demo_mode:
		match button:
			"back", "levels":
				_exit_demo()
			"restart":
				_restart_level()
			"settings":
				if mode == UI.SETTINGS:
					_close_settings()
				else:
					_open_settings()
			"about":
				if mode == UI.ABOUT:
					_close_about()
				else:
					_open_about_from_bar()
			"settings_sound":
				_toggle_setting("sound")
			"settings_music":
				_toggle_setting("music")
			"settings_auto_play":
				_toggle_setting("autoPlay")
			"settings_about":
				_open_about()
			"about_close":
				_close_about()
			"about_license":
				overlay_view.open_about_license()
			"about_license_close":
				overlay_view.close_about_license()
			"settings_close":
				_close_settings()
			"vault":
				_abort_runtime_animations()
				demo_mode = false
				vault_screen_requested.emit()
		return
	match button:
		"back":
			_on_back_pressed()
		"levels":
			_handle_levels_button()
		"restart", "play":
			_restart_level()
		"cancel":
			_cancel_confirm()
		"forfeit":
			_confirm_forfeit()
		"cancel_vault":
			_cancel_vault_confirm()
		"confirm_vault":
			_confirm_vault()
		"settings":
			if mode == UI.SETTINGS:
				_close_settings()
			else:
				_open_settings()
		"about":
			if mode == UI.ABOUT:
				_close_about()
			else:
				_open_about_from_bar()
		"settings_sound":
			_toggle_setting("sound")
		"settings_music":
			_toggle_setting("music")
		"settings_auto_play":
			_toggle_setting("autoPlay")
		"settings_about":
			_open_about()
		"about_close":
			_close_about()
		"about_license":
			overlay_view.open_about_license()
		"about_license_close":
			overlay_view.close_about_license()
		"settings_close":
			_close_settings()
		"vault":
			if mode == UI.CONFIRM_VAULT:
				_cancel_vault_confirm()
			elif mode == UI.CONFIRM_FORFEIT:
				_cancel_confirm(false)
				_request_open_vault_screen()
			elif mode == UI.SETTINGS:
				_close_settings(false)
				_request_open_vault_screen()
			else:
				_request_open_vault_screen()
		"vault_door":
			_request_vault_door()
		"next":
			_request_next_level()


func _handle_levels_button() -> void:
	## Top-bar Choose Level button: returns to level select (forfeiting an
	## active run via the leave-level confirm), matching the current leave
	## behavior without marking the level vaulted.
	if demo_mode:
		_exit_demo()
		return
	if mode == UI.VAULTING:
		return
	if mode == UI.MENU:
		level_select_requested.emit()
		return
	if mode == UI.CONFIRM_FORFEIT:
		_cancel_confirm()
		return
	if mode == UI.SETTINGS:
		_close_settings(false)
		if mode == UI.CONFIRM_FORFEIT:
			_cancel_confirm(false)
		elif mode == UI.CONFIRM_VAULT:
			_cancel_vault_confirm(false)
	elif mode == UI.CONFIRM_VAULT:
		_cancel_vault_confirm(false)
	_on_back_pressed()


func _run_needs_leave_confirm() -> bool:
	## Leaving/vaulting only needs a forfeit confirmation while a run is in
	## progress: before the first dispatch or after the level has fully settled
	## (score saved / fail resolved) no confirmation is needed.
	if run_timer == null:
		return false
	if run_timer.is_running() or run_timer.is_paused():
		return true
	if run_outcome != GameState.OUTCOME_ONGOING:
		return false
	if mode == UI.RESOLVING or mode == UI.AUTO_FINISHING:
		return true
	return false


func _on_back_pressed() -> void:
	if mode == UI.ABOUT:
		if overlay_view != null and overlay_view.about_license_open:
			overlay_view.close_about_license()
		else:
			_close_about()
		return
	if mode == UI.SETTINGS:
		_close_settings()
		return
	if demo_mode:
		_exit_demo()
		return
	if mode == UI.CONFIRM_FORFEIT:
		_cancel_confirm()
		return
	if mode == UI.CONFIRM_VAULT:
		_cancel_vault_confirm()
		return
	if mode == UI.MENU or mode == UI.VAULTING:
		return
	if not _run_needs_leave_confirm():
		_leave_level_to_select()
		return
	_preconfirm_mode = mode
	_confirm_timer_was_running = run_timer.is_running()
	if _confirm_timer_was_running:
		run_timer.pause()
	_pause_animations()
	mode = UI.CONFIRM_FORFEIT
	overlay_view.set_mode(mode)


func _cancel_confirm(allow_auto: bool = true) -> void:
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
	if allow_auto:
		_maybe_start_auto_resolution()


func _confirm_forfeit() -> void:
	if mode != UI.CONFIRM_FORFEIT:
		return
	_leave_level_to_select()


func _leave_level_to_select() -> void:
	_abort_runtime_animations()
	mode = UI.MENU
	run_timer.stop()
	_confirm_timer_was_running = false
	_preconfirm_mode = ""
	_prevault_mode = ""
	_vault_timer_was_running = false
	_vault_confirm_action = "vault_open"
	_pre_settings_mode = ""
	_settings_timer_was_running = false
	_pre_about_mode = ""
	_about_timer_was_running = false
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


func _request_open_vault_screen() -> void:
	if mode != UI.READY and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS:
		return
	if _run_needs_leave_confirm():
		_open_vault_confirm("vault_open")
	else:
		_exit_run_to_vault_screen()


func _request_vault_door() -> void:
	if demo_mode or not vault_available:
		return
	if _run_needs_leave_confirm():
		_open_vault_confirm("vault_door")
	else:
		_request_vault()


func _open_vault_confirm(action: String = "vault_open") -> void:
	if demo_mode:
		return
	if mode != UI.READY and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS:
		return
	if level == null or state == null:
		return
	_vault_confirm_action = action
	_prevault_mode = mode
	_vault_timer_was_running = run_timer.is_running()
	if _vault_timer_was_running:
		run_timer.pause()
	_pause_animations()
	mode = UI.CONFIRM_VAULT
	overlay_view.set_mode(mode)


func _cancel_vault_confirm(allow_auto: bool = true) -> void:
	if mode != UI.CONFIRM_VAULT:
		return
	mode = _prevault_mode if _prevault_mode != "" else UI.READY
	if _vault_timer_was_running and run_timer.is_paused():
		run_timer.resume()
	_vault_timer_was_running = false
	_prevault_mode = ""
	_vault_confirm_action = "vault_open"
	_resume_animations()
	overlay_view.set_mode(mode)
	_refresh_overlay_result()
	if allow_auto:
		_maybe_start_auto_resolution()


func _confirm_vault() -> void:
	if mode != UI.CONFIRM_VAULT:
		return
	var action: String = _vault_confirm_action
	mode = _prevault_mode if _prevault_mode != "" else UI.READY
	_prevault_mode = ""
	_vault_timer_was_running = false
	_vault_confirm_action = "vault_open"
	if action == "vault_door" and vault_available:
		_request_vault()
		return
	# Top-left Vault opens the vaulted-levels screen; it forfeits an active
	# run without adding the current level to the Vault (that is the vault-door
	# image's action). Solved levels also land here.
	_exit_run_to_vault_screen()


func _exit_run_to_vault_screen() -> void:
	_abort_runtime_animations()
	mode = UI.MENU
	run_timer.stop()
	_confirm_timer_was_running = false
	_preconfirm_mode = ""
	_pre_settings_mode = ""
	_settings_timer_was_running = false
	_pre_about_mode = ""
	_about_timer_was_running = false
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
	vault_screen_requested.emit()


func _open_settings() -> void:
	if mode != UI.READY and mode != UI.MENU and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS \
			and mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT:
		return
	_pre_settings_mode = mode
	_settings_timer_was_running = run_timer.is_running()
	if _settings_timer_was_running:
		run_timer.pause()
	_pause_animations()
	_demo_idle_elapsed = 0.0
	mode = UI.SETTINGS
	if save_store != null:
		var s: Dictionary = save_store.get_settings()
		overlay_view.set_settings(
			bool(s.get("sound", true)),
			bool(s.get("music", true)),
			bool(s.get("autoPlay", true)),
			str(s.get("theme", "system"))
		)
	overlay_view.set_mode(mode)


func _open_about() -> void:
	if mode != UI.SETTINGS:
		return
	_pre_about_mode = UI.SETTINGS
	_about_timer_was_running = false
	mode = UI.ABOUT
	overlay_view.set_mode(mode)


func _open_about_from_bar() -> void:
	if mode == UI.ABOUT:
		return
	if mode == UI.SETTINGS:
		_pre_about_mode = UI.SETTINGS
		_about_timer_was_running = false
		mode = UI.ABOUT
		overlay_view.set_mode(mode)
		return
	if mode != UI.READY and mode != UI.MENU and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS \
			and mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT:
		return
	_pre_about_mode = mode
	_about_timer_was_running = run_timer.is_running()
	if _about_timer_was_running:
		run_timer.pause()
	_pause_animations()
	_demo_idle_elapsed = 0.0
	mode = UI.ABOUT
	overlay_view.set_mode(mode)


func _close_about() -> void:
	if mode != UI.ABOUT:
		return
	var return_mode: String = _pre_about_mode if _pre_about_mode != "" else UI.READY
	_pre_about_mode = ""
	if return_mode == UI.SETTINGS:
		mode = UI.SETTINGS
		overlay_view.set_mode(mode)
		return
	mode = return_mode
	if _about_timer_was_running and run_timer.is_paused():
		run_timer.resume()
	_about_timer_was_running = false
	if mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT:
		_resume_animations()
	overlay_view.set_mode(mode)
	if mode == UI.WON or mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS:
		_refresh_overlay_result()
	_maybe_start_auto_resolution()


func _close_settings(allow_auto: bool = true) -> void:
	if mode != UI.SETTINGS:
		return
	mode = _pre_settings_mode if _pre_settings_mode != "" else UI.READY
	if _settings_timer_was_running and run_timer.is_paused():
		run_timer.resume()
	_settings_timer_was_running = false
	_pre_settings_mode = ""
	if demo_mode:
		_demo_idle_elapsed = 0.0
		if not _is_auto_play_enabled():
			_stop_auto_play()
	if mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT:
		_resume_animations()
	overlay_view.set_mode(mode)
	if mode == UI.WON or mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS:
		_refresh_overlay_result()
	if allow_auto:
		_maybe_start_auto_resolution()


func _toggle_setting(key: String) -> void:
	if mode != UI.SETTINGS or save_store == null:
		return
	var current: Dictionary = save_store.get_settings()
	var next_value: bool = not bool(current.get(key, true))
	save_store.set_setting(key, next_value)
	var updated: Dictionary = save_store.get_settings()
	var sound_on: bool = bool(updated.get("sound", true))
	var music_on: bool = bool(updated.get("music", true))
	var auto_play_on: bool = bool(updated.get("autoPlay", true))
	overlay_view.set_settings(sound_on, music_on, auto_play_on, str(updated.get("theme", "system")))
	if key == "autoPlay" and demo_mode:
		_demo_idle_elapsed = 0.0
		if not auto_play_on:
			_stop_auto_play()
	if audio_service != null:
		audio_service.set_sound_enabled(sound_on)
		audio_service.set_music_enabled(music_on)
		audio_service.play_cue("settings")


func _set_theme_setting(theme_id: String) -> void:
	if mode != UI.SETTINGS or save_store == null:
		return
	if not Palette.THEME_MODES.has(theme_id):
		return
	if not save_store.set_setting("theme", theme_id):
		return
	var updated: Dictionary = save_store.get_settings()
	overlay_view.set_settings(
		bool(updated.get("sound", true)),
		bool(updated.get("music", true)),
		bool(updated.get("autoPlay", true)),
		str(updated.get("theme", "system"))
	)
	Palette.apply_settings(updated)
	if is_inside_tree():
		Palette.redraw_tree(get_tree().root)
	if audio_service != null:
		audio_service.play_cue("settings")


func _refresh_vault_count() -> void:
	if overlay_view == null:
		return
	var count: int = 0
	if progression_override != null:
		count = progression_override.vault_count()
	overlay_view.set_vault_count(count)


func _refresh_level_record() -> void:
	level_record = {}
	best_score = 0
	if save_store == null or level == null:
		_refresh_vault_count()
		return
	level_record = save_store.get_level(level.id)
	var best_raw: Variant = level_record.get("bestScore", null)
	if best_raw != null:
		best_score = int(best_raw)
	vault_available = not bool(level_record.get("solved", false))
	if overlay_view != null:
		overlay_view.set_vault_available(vault_available)
	if board_view != null:
		board_view.vault_available = vault_available
	_refresh_vault_count()


func _restart_level() -> void:
	if level == null:
		return
	if mode != UI.READY and mode != UI.RESOLVING and mode != UI.AUTO_FINISHING \
			and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS \
			and mode != UI.MENU and mode != UI.CONFIRM_FORFEIT and mode != UI.CONFIRM_VAULT \
			and mode != UI.SETTINGS and mode != UI.ABOUT:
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
	auto_resolution_count = 0
	_refresh_level_record()
	if demo_mode:
		vault_available = true
		overlay_view.set_vault_available(true)
		if board_view != null:
			board_view.vault_available = true
	_feedback_busy = false
	last_feedback_kind = ""
	_demo_idle_elapsed = 0.0
	_preconfirm_mode = ""
	_confirm_timer_was_running = false
	_prevault_mode = ""
	_vault_timer_was_running = false
	_vault_confirm_action = "vault_open"
	_pre_settings_mode = ""
	_settings_timer_was_running = false
	_pre_about_mode = ""
	_about_timer_was_running = false
	_paused_by_background = false
	board_view.parking_shake_offset = Vector2.ZERO
	board_view.parking_warning = 0.0
	board_view.highlight_slot = -1
	board_view.vault_suction = 0.0
	board_view.vault_target = Vector2.ZERO
	overlay_view.vault_target_rect = Rect2()
	overlay_view.vault_progress = 0.0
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
	_visual_jobs = 0
	_pending_terminal_outcome = -1
	_vehicle_jobs.clear()
	_vehicle_job_active.clear()
	_approach_wait_queue.clear()
	_preferred_bays.clear()
	_followup_order.clear()
	_lane_owner_vid = ""
	_lane_arrival_queue.clear()
	_lane_departure_queue.clear()
	_followup_visual_queue.clear()
	_followup_visual_worker_running = false
	if board_view != null:
		board_view.clear_queue_visual_offsets()
	_clear_dispatch_queue()
	_feedback_busy = false


func _clear_dispatch_queue() -> void:
	_dispatch_queue.clear()
	_dispatch_processing = false
	_preview_state = null
	_preview_terminal = false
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
	_lane_owner_vid = ""
	_lane_arrival_queue.clear()
	_lane_departure_queue.clear()
	_approach_wait_queue.clear()
	_preferred_bays.clear()


func _spawn_visual_job(job: Callable) -> void:
	var gen: int = _animation_generation
	_visual_jobs += 1
	_await_visual_job(job, gen)


func _await_visual_job(job: Callable, gen: int) -> void:
	await job.call()
	if gen != _animation_generation:
		return
	_finish_visual_job_count(gen)


func _finish_visual_job_count(gen: int) -> void:
	if gen != _animation_generation:
		return
	_visual_jobs = max(0, _visual_jobs - 1)
	if _visual_jobs == 0:
		_on_visual_jobs_settled()


func _on_visual_jobs_settled() -> void:
	if _pending_terminal_outcome != -1:
		var outcome: int = _pending_terminal_outcome
		_pending_terminal_outcome = -1
		_finish_run(outcome)
		return
	if mode == UI.RESOLVING:
		mode = UI.READY
		overlay_view.set_mode(mode)
		_refresh_overlay_result()
		sequence_finished.emit()
	_maybe_start_auto_resolution()


func _is_steady_idle() -> bool:
	if level == null or state == null:
		return false
	if _visual_jobs != 0 or _feedback_busy:
		return false
	if _lane_owner_vid != "" or not _lane_arrival_queue.is_empty() \
			or not _lane_departure_queue.is_empty() or not _approach_wait_queue.is_empty():
		return false
	return true


func _maybe_start_auto_resolution() -> void:
	## Auto-resolution is only triggered in a steady idle state, after all
	## arrival-triggered boarding cycles/animations have settled. While buses
	## are still approaching or the player keeps tapping, it must not start.
	if mode != UI.READY:
		return
	# Demo plays the witness one bus at a time so each move can be highlighted.
	if demo_mode:
		return
	if _pending_terminal_outcome != -1 or run_outcome != GameState.OUTCOME_ONGOING:
		return
	if state == null or state.outcome != GameState.OUTCOME_ONGOING:
		return
	if not _is_steady_idle():
		return
	if not Core.can_auto_finish(level, state):
		return
	_start_auto_resolution()


func _start_auto_resolution() -> void:
	auto_resolution_count += 1
	run_timer.stop()
	mode = UI.AUTO_FINISHING
	overlay_view.set_mode(mode)
	var trigger_state: RefCounted = state
	var auto_res: RefCounted = Core.auto_finish(level, trigger_state)
	if auto_res.ok:
		state = auto_res.state_after
		_preview_state = state
		_preview_terminal = true
		_play_events_parallel(auto_res.events)
		_pending_terminal_outcome = GameState.OUTCOME_WIN
	else:
		_pending_terminal_outcome = GameState.OUTCOME_DEADLOCK_LOSS
	state_changed.emit()
	if _visual_jobs == 0:
		var pending: int = _pending_terminal_outcome
		_pending_terminal_outcome = -1
		_finish_run(pending)


func _queue_vehicle_job(vid: String, job: Callable) -> void:
	## Per-vehicle motion jobs (garage exit -> lane -> parking, then departure)
	## run sequentially for the same bus but fully concurrently across buses.
	var gen: int = _animation_generation
	_visual_jobs += 1
	if not _vehicle_jobs.has(vid):
		_vehicle_jobs[vid] = []
	(_vehicle_jobs[vid] as Array).append({"job": job, "gen": gen})
	if not bool(_vehicle_job_active.get(vid, false)):
		_vehicle_job_active[vid] = true
		_run_vehicle_worker(vid, gen)


func _run_vehicle_worker(vid: String, gen: int) -> void:
	while is_inside_tree() and gen == _animation_generation:
		var q: Array = _vehicle_jobs.get(vid, [])
		if q.is_empty():
			break
		var entry: Dictionary = q.pop_front()
		await (entry["job"] as Callable).call()
		if gen != _animation_generation:
			return
		_visual_jobs = max(0, _visual_jobs - 1)
		if _visual_jobs == 0:
			_on_visual_jobs_settled()
	if gen != _animation_generation:
		return
	_vehicle_job_active.erase(vid)
	_vehicle_jobs.erase(vid)


func _vehicle_has_pending_job(vid: String) -> bool:
	return bool(_vehicle_job_active.get(vid, false)) or _vehicle_jobs.has(vid)


func _cycle_delay(cycle: int) -> float:
	if cycle <= 1:
		return 0.0
	return float(cycle - 1) * PASS_WAVE_SECONDS


func _mark_followup_ready(entry: Dictionary) -> void:
	entry["ready"] = true
	_drain_ready_followups()


func _drain_ready_followups() -> void:
	## Followups fire in dispatch/logical order so concurrent arrivals cannot
	## apply waiting-row/feed-cursor updates out of order.
	while not _followup_order.is_empty():
		var head: Dictionary = _followup_order[0]
		if not bool(head.get("ready", false)):
			break
		_followup_order.pop_front()
		_trigger_followup_events(head.get("events", []))


func _visual_bay_vacant(bay: int, except_vid: String) -> bool:
	## Presentation-only check for a platform bay that is not visibly occupied
	## or reserved by another bus approaching it right now.
	for other_vid in _visual_vehicle_state.keys():
		if str(other_vid) == except_vid:
			continue
		var vs: Dictionary = _visual_vehicle_state[other_vid]
		var loc: String = str(vs.get("location", ""))
		if int(vs.get("bay", -1)) == bay and (loc == "parking" or loc == "transit"):
			return false
	return true


func _choose_visual_bay(core_bay: int, vid: String) -> int:
	## Bays are interchangeable in the rules. Prefer the core-assigned bay if
	## it is visually vacant; otherwise use any currently vacant platform bay
	## instead of waiting for an occupied bay to be vacated. Returns -1 when no
	## bay is vacant right now (bus waits for dynamic assignment on a vacancy).
	if _visual_bay_vacant(core_bay, vid):
		return core_bay
	for b in range(level.parking_bays):
		if _visual_bay_vacant(b, vid):
			return b
	return -1


func _assign_waiting_approaches() -> void:
	## Re-evaluate buses waiting for a platform: whenever any bay becomes vacant,
	## the first bus in the approach line gets that vacant slot (FIFO), so a bus
	## never stays stuck waiting for one specific bay to vacate.
	var i: int = 0
	while i < _approach_wait_queue.size():
		var vid: String = str(_approach_wait_queue[i])
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		if str(vs.get("location", "")) != "transit" or int(vs.get("bay", -1)) >= 0:
			_approach_wait_queue.remove_at(i)
			_preferred_bays.erase(vid)
			continue
		var picked: int = -1
		var pref: int = int(_preferred_bays.get(vid, -1))
		if pref >= 0 and _visual_bay_vacant(pref, vid):
			picked = pref
		else:
			for b in range(level.parking_bays):
				if _visual_bay_vacant(b, vid):
					picked = b
					break
		if picked < 0:
			break
		_approach_wait_queue.remove_at(i)
		_preferred_bays.erase(vid)
		_visual_vehicle_state[vid] = {"location": "transit", "bay": picked, "onboard": 0}
		var idx: int = level.vehicle_index(vid)
		if idx >= 0:
			_reassign_state_parked_bay(idx, picked)


func _wait_for_bay_assignment(vid: String, gen: int) -> bool:
	while is_inside_tree() and gen == _animation_generation:
		if _animations_paused:
			await get_tree().process_frame
			continue
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		if str(vs.get("location", "")) == "transit" and int(vs.get("bay", -1)) >= 0:
			return true
		if not _approach_wait_queue.has(vid):
			_approach_wait_queue.append(vid)
		_assign_waiting_approaches()
		var vs2: Dictionary = _visual_vehicle_state.get(vid, {})
		if str(vs2.get("location", "")) == "transit" and int(vs2.get("bay", -1)) >= 0:
			return true
		await get_tree().process_frame
	return false


func _has_ready_approach_waiting() -> bool:
	## True while any approaching bus already has a bay assignment and is still
	## travelling toward / parking at the terminal. Departures yield to it.
	for vid in _visual_vehicle_state.keys():
		var vs: Dictionary = _visual_vehicle_state[vid]
		if str(vs.get("location", "")) == "transit" and int(vs.get("bay", -1)) >= 0:
			return true
	return false


func _reassign_state_parked_bay(vehicle_index: int, new_bay: int) -> void:
	## `bay` is presentation/determinism metadata (not part of the solver key);
	## keep the logical parked record aligned with the visually chosen bay so
	## later dispatches see the same bay as occupied.
	var target_state: RefCounted = state
	if target_state != null:
		for p in target_state.parked:
			if p.vehicle_index == vehicle_index:
				p.bay = new_bay
				break
	if _preview_state != null and _preview_state != target_state:
		for p2 in _preview_state.parked:
			if p2.vehicle_index == vehicle_index:
				p2.bay = new_bay
				break


func _trigger_vehicle_dispatched(ev: Dictionary, followup_events: Array) -> void:
	## Non-blocking dispatch trigger: garage exit + right-lane approach + park
	## run as one per-vehicle motion job. The followup boarding/departure events
	## are NOT fired until this bus has actually parked at its platform.
	var vid: String = str(ev.get("vehicle_id", ""))
	var core_bay: int = int(ev.get("bay", 0))
	var idx: int = level.vehicle_index(vid)
	var bay: int = _choose_visual_bay(core_bay, vid)
	if bay >= 0 and bay != core_bay and idx >= 0:
		_reassign_state_parked_bay(idx, bay)
	var vv: Control = _vehicle_views.get(vid)
	var entry: Dictionary = {"events": followup_events, "ready": false}
	_followup_order.append(entry)
	_visual_vehicle_state[vid] = {"location": "transit", "bay": bay, "onboard": 0}
	if vv == null or idx < 0:
		if bay < 0:
			bay = core_bay
			_visual_vehicle_state[vid] = {"location": "transit", "bay": bay, "onboard": 0}
		_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
		_mark_followup_ready(entry)
		return
	if instant_animations:
		if bay < 0:
			bay = core_bay
			if idx >= 0:
				_reassign_state_parked_bay(idx, bay)
			if _approach_wait_queue.has(vid):
				_approach_wait_queue.erase(vid)
			_preferred_bays.erase(vid)
		_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
		_place_vehicle_in_parking(vv, bay, Vector2i(level.vehicles[idx].length, level.vehicles[idx].width))
		_mark_followup_ready(entry)
		return
	if bay < 0:
		_preferred_bays[vid] = core_bay
		_approach_wait_queue.append(vid)
	vv.set_hint_highlight(false)
	_queue_vehicle_job(vid, Callable(self, "_run_vehicle_dispatch_job").bind(vid, idx, entry))


func _wait_for_lane_arrival(vid: String, gen: int) -> bool:
	## Single shared drive lane: approaching buses queue FIFO and take priority
	## over waiting departures.
	while is_inside_tree() and gen == _animation_generation:
		if _animations_paused:
			await get_tree().process_frame
			continue
		if _lane_owner_vid == "" and not _lane_arrival_queue.is_empty() and str(_lane_arrival_queue[0]) == vid:
			_lane_arrival_queue.pop_front()
			_lane_owner_vid = vid
			return true
		await get_tree().process_frame
	return false


func _wait_for_lane_departure(vid: String, gen: int) -> bool:
	## Departures wait until no bus is leaving or approaching; an approaching
	## bus always gets the lane first because it may continue an ongoing cascade.
	if not _lane_departure_queue.has(vid):
		_lane_departure_queue.append(vid)
	while is_inside_tree() and gen == _animation_generation:
		if _animations_paused:
			await get_tree().process_frame
			continue
		if _lane_owner_vid == "" and str(_lane_departure_queue[0]) == vid \
				and _lane_arrival_queue.is_empty() and not _has_ready_approach_waiting():
			_lane_departure_queue.pop_front()
			_lane_owner_vid = vid
			return true
		await get_tree().process_frame
	return false


func _release_lane(vid: String) -> void:
	if _lane_owner_vid == vid:
		_lane_owner_vid = ""


func _run_vehicle_dispatch_job(vid: String, idx: int, followup_entry: Dictionary) -> void:
	var gen: int = _animation_generation
	var vv: Control = _vehicle_views.get(vid)
	if vv == null or not is_inside_tree():
		return
	var footprint := Vector2i(level.vehicles[idx].length, level.vehicles[idx].width)
	if vv.get_parent() == _garage_layer:
		# Drive straight out of the clipped CRT camera viewport along the clear corridor.
		var angle_deg: int = int(level.vehicles[idx].pose_angle)
		var vec: Vector2 = Vector2.from_angle(deg_to_rad(float(angle_deg)))
		var exit_distance: float = _garage_exit_travel_distance(vv, vec)
		var out_pos: Vector2 = vv.position + vec * exit_distance
		var exit_tween: Tween = _make_tween()
		exit_tween.tween_property(vv, "position", out_pos, _garage_exit_duration(vv, vec, _anim_speed())).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await exit_tween.finished
		if gen != _animation_generation:
			return
		vv.visible = false
		await _wait(0.04)
		if gen != _animation_generation:
			return
	# Wait until this approaching bus has been assigned a currently vacant bay
	# (either at dispatch time or when any platform slot becomes vacant).
	if not await _wait_for_bay_assignment(vid, gen):
		return
	var bay: int = int((_visual_vehicle_state.get(vid, {}) as Dictionary).get("bay", -1))
	if bay < 0:
		return
	var vis: Dictionary = board_view.parking_vehicle_visual(bay, footprint)
	if vis.is_empty():
		_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
		_mark_followup_ready(followup_entry)
		return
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
	vv.scale = Vector2.ONE
	vv.visible = true
	vv.queue_redraw()
	_lane_arrival_queue.append(vid)
	if not await _wait_for_lane_arrival(vid, gen):
		return
	_arrivals_in_flight += 1
	var tscale: float = _anim_speed()
	var lane_dist: float = max(1.0, start_center.distance_to(approach_center))
	var lane_time: float = clampf(lane_dist / 1040.0, 0.09, 0.36) / tscale
	var lane_tween: Tween = _make_tween()
	lane_tween.tween_property(vv, "position", approach_center - target_size * 0.5, lane_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	await lane_tween.finished
	if gen != _animation_generation:
		return
	var park_time: float = 0.13 / tscale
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
	_release_lane(vid)
	_visual_vehicle_state[vid] = {"location": "parking", "bay": bay, "onboard": 0}
	vv.queue_redraw()
	# Arrival at the platform is the new state that triggers boarding evaluation.
	_mark_followup_ready(followup_entry)


func _trigger_vehicle_departed(ev: Dictionary, cycle: int) -> void:
	var vid: String = str(ev.get("vehicle_id", ""))
	var vv: Control = _vehicle_views.get(vid)
	board_view.highlight_slot = -1
	if vv == null:
		_visual_vehicle_state[vid] = {"location": "departed", "bay": -1, "onboard": 0}
		_assign_waiting_approaches()
		return
	vv.set_hint_highlight(false)
	if instant_animations:
		_visual_vehicle_state[vid] = {"location": "departed", "bay": -1, "onboard": 0}
		_assign_waiting_approaches()
		vv.visible = false
		vv.modulate = Color.WHITE
		vv.scale = Vector2.ONE
		vv.queue_redraw()
		return
	# Keep the bus parked visually (bay occupied) until its departure animation
	# actually begins; boarding token flights finish first.
	_queue_vehicle_job(vid, Callable(self, "_run_vehicle_departure_job").bind(vid, cycle))


func _run_vehicle_departure_job(vid: String, cycle: int) -> void:
	var gen: int = _animation_generation
	await _wait(_cycle_delay(cycle) + BOARDING_FLIGHT_SECONDS)
	if gen != _animation_generation or not is_inside_tree():
		return
	var vv: Control = _vehicle_views.get(vid)
	if vv == null:
		return
	if not await _wait_for_lane_departure(vid, gen):
		return
	_visual_vehicle_state[vid] = {"location": "departed", "bay": -1, "onboard": 0}
	# The platform slot is now vacant: re-evaluate waiting approaching buses and
	# assign the first in line to this newly freed bay.
	_assign_waiting_approaches()
	_departing_vehicles[vid] = true
	_departures_in_flight += 1
	var center: Vector2 = vv.position + vv.pivot_offset
	var lane_y: float = board_view.parking_lane_center_y()
	var back_dir := Vector2(cos(deg_to_rad(45.0)), sin(deg_to_rad(45.0)))
	var reverse_dist: float = max(0.0, (lane_y - center.y) / max(0.001, back_dir.y))
	var lane_center: Vector2 = center + back_dir * reverse_dist
	var tscale: float = _anim_speed()
	var rev_time: float = clampf(reverse_dist / 840.0, 0.08, 0.25) / tscale
	var turn_time: float = 0.09 / tscale
	var out_center := Vector2(-vv.size.x * 0.85 - 40.0, lane_center.y)
	var drive_dist: float = max(1.0, lane_center.distance_to(out_center))
	var drive_time: float = max(0.11, drive_dist / 1040.0) / tscale
	var tw: Tween = _make_tween()
	tw.tween_property(vv, "position", lane_center - vv.size * 0.5, rev_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(vv, "rotation", deg_to_rad(180.0), turn_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_property(vv, "position", out_center - vv.size * 0.5, drive_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_departure_tweens[vid] = tw
	await tw.finished
	if gen != _animation_generation:
		return
	if _departure_tweens.get(vid) == tw:
		_departure_tweens.erase(vid)
	_departing_vehicles.erase(vid)
	_departures_in_flight = max(0, _departures_in_flight - 1)
	_release_lane(vid)
	vv.visible = false
	vv.modulate = Color.WHITE
	vv.scale = Vector2.ONE
	vv.rotation = deg_to_rad(180.0)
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
	# Halved garage-exit timing (840 logical px/s, QUAD EASE_IN).
	var dist: float = _garage_exit_travel_distance(vv, vec)
	return max(0.06, dist / 840.0) / max(0.05, time_scale)


func _exit_demo() -> void:
	if not demo_mode:
		return
	_stop_auto_play()
	_abort_runtime_animations()
	demo_mode = false
	level_select_requested.emit()


func _is_auto_play_enabled() -> bool:
	if save_store == null:
		return true
	return bool(save_store.get_settings().get("autoPlay", true))


func _start_auto_play() -> void:
	if not demo_mode or level == null or not is_inside_tree():
		return
	if _auto_play_active or not _is_auto_play_enabled():
		return
	_auto_play_active = true
	_demo_idle_elapsed = 0.0
	_demo_playback_serial += 1
	_start_demo_playback(_demo_playback_serial)


func _stop_auto_play() -> void:
	if not demo_mode:
		return
	_clear_hint_highlight()
	_auto_play_active = false
	_demo_idle_elapsed = 0.0
	_demo_playback_serial += 1


func _is_level_run_active() -> bool:
	if run_timer != null and (run_timer.is_running() or run_timer.is_paused()):
		return true
	return mode == UI.RESOLVING or mode == UI.AUTO_FINISHING or mode == UI.VAULTING


func _process_level_idle(delta: float) -> void:
	## Auto-play is blocked only while a level run is actually in progress; on
	## a fresh/win/loss level screen the shared 5s idle timer asks AppRoot to
	## open the demo screen like any other view.
	if _app_paused or _is_level_run_active() or not _is_auto_play_enabled() or auto_play_idle_seconds <= 0.0:
		_demo_idle_elapsed = 0.0
		return
	_demo_idle_elapsed += maxf(delta, 0.0)
	if _demo_idle_elapsed >= auto_play_idle_seconds:
		_demo_idle_elapsed = 0.0
		idle_timeout.emit()


func _process_demo_idle(delta: float) -> void:
	if not demo_mode:
		return
	if _auto_play_active:
		_demo_idle_elapsed = 0.0
		return
	if _app_paused:
		_demo_idle_elapsed = 0.0
		return
	if mode != UI.READY and mode != UI.WON and mode != UI.DEADLOCK_LOSS and mode != UI.DOOMED_LOSS:
		_demo_idle_elapsed = 0.0
		return
	if not _is_auto_play_enabled() or auto_play_idle_seconds <= 0.0:
		_demo_idle_elapsed = 0.0
		return
	_demo_idle_elapsed += maxf(delta, 0.0)
	if _demo_idle_elapsed >= auto_play_idle_seconds:
		_demo_idle_elapsed = 0.0
		_start_auto_play()


func _demo_highlight_before_dispatch(vehicle_id: String, serial: int) -> bool:
	## Tutorial cue: reuse Call Frank's pulsing ring to show which bus is about
	## to leave the garage, then let it move.
	_set_hint_highlight(vehicle_id)
	await _wait(DEMO_HIGHLIGHT_SECONDS)
	if not demo_mode or not _auto_play_active or not is_inside_tree() \
			or serial != _demo_playback_serial or mode != UI.READY:
		_clear_hint_highlight()
		return false
	return true


func _start_demo_playback(serial: int) -> void:
	if not demo_mode or level == null:
		return
	await get_tree().process_frame
	var need_between_delay: bool = false
	while demo_mode and _auto_play_active and is_inside_tree() \
			and serial == _demo_playback_serial:
		if mode == UI.SETTINGS or mode == UI.CONFIRM_FORFEIT or mode == UI.CONFIRM_VAULT:
			await get_tree().process_frame
			continue
		if mode == UI.READY:
			if need_between_delay:
				await _wait(0.35)
				need_between_delay = false
				if not demo_mode or not _auto_play_active or serial != _demo_playback_serial:
					return
			var wit: Array[String] = Solver.witness(level, state, solver_cache)
			if wit.is_empty():
				break
			var next_vid: String = str(wit[0])
			if not await _demo_highlight_before_dispatch(next_vid, serial):
				if not demo_mode or not _auto_play_active or serial != _demo_playback_serial:
					return
				await get_tree().process_frame
				continue
			_demo_internal_call = true
			request_dispatch(next_vid)
			_demo_internal_call = false
			need_between_delay = true
			await get_tree().process_frame
			continue
		if mode == UI.RESOLVING or mode == UI.AUTO_FINISHING or mode == UI.VAULTING:
			await get_tree().process_frame
			continue
		if mode == UI.WON:
			if not demo_loop:
				break
			if not instant_animations:
				await _wait(1.2)
				if not demo_mode or not _auto_play_active or serial != _demo_playback_serial:
					return
			_restart_level()
			need_between_delay = false
			await get_tree().process_frame
			continue
		if mode == UI.DEADLOCK_LOSS or mode == UI.DOOMED_LOSS:
			break
		await get_tree().process_frame
	if demo_mode and serial == _demo_playback_serial:
		_auto_play_active = false


func request_dispatch(vehicle_id: String) -> void:
	## Accepts bus taps immediately (READY or while previous triggers/animation
	## jobs are still running): Core resolves the action synchronously against
	## the latest logical state, and presentation triggers all visual effects
	## non-blocking (no await on tweens) so slots/buses run in parallel.
	if demo_mode and not _demo_internal_call:
		return
	if level == null or state == null:
		return
	if mode != UI.READY and mode != UI.RESOLVING:
		return
	if _pending_terminal_outcome != -1:
		return
	if state.outcome != GameState.OUTCOME_ONGOING:
		return
	_clear_hint_visuals(true)
	var previous_state: RefCounted = state
	var solver_t0: int = Time.get_ticks_usec()
	# Keep the logical run ONGOING even if this cascade reaches an auto-finish
	# candidate state: the player may still dispatch garage buses manually while
	# animations play. Auto-resolution is decided only at steady idle state in
	# `_maybe_start_auto_resolution`.
	var result = Core.apply_action(level, previous_state, vehicle_id, {"solver_cache": solver_cache, "auto_finish": false})
	var solver_usec: int = Time.get_ticks_usec() - solver_t0
	if perf_probe_enabled:
		print("OPERATOR_PERF action vehicle=%s ok=%s outcome=%s usec=%d cache_winnable=%d" % [
			vehicle_id, str(result.ok), str(result.outcome), solver_usec,
			(solver_cache.get("winnable", {}) as Dictionary).size(),
		])
	if not result.ok:
		_handle_rejected_action(vehicle_id, result)
		return
	if not run_timer.is_started() and not demo_mode:
		run_timer.start()
	if audio_service != null:
		audio_service.play_cue("dispatch")
	var outcome: int = result.outcome
	state = result.state_after
	_preview_state = state
	_preview_terminal = outcome != GameState.OUTCOME_ONGOING
	_play_events_parallel(result.events)
	state_changed.emit()
	if outcome == GameState.OUTCOME_WIN \
			or outcome == GameState.OUTCOME_DEADLOCK_LOSS \
			or outcome == GameState.OUTCOME_DOOMED_LOSS:
		run_timer.stop()
		_pending_terminal_outcome = outcome
		if _visual_jobs == 0:
			_pending_terminal_outcome = -1
			_finish_run(outcome)
		else:
			mode = UI.RESOLVING
			overlay_view.set_mode(mode)
		return
	if _visual_jobs == 0:
		mode = UI.READY
		overlay_view.set_mode(mode)
		_refresh_overlay_result()
		sequence_finished.emit()
		_maybe_start_auto_resolution()
	else:
		mode = UI.RESOLVING
		overlay_view.set_mode(mode)


func request_hint() -> Dictionary:
	## Call Frank: one proven winning dispatch highlighted for the player.
	## Never dispatches, mutates GameState or pauses the timer. No charge when
	## no winning move exists.
	last_frank_call = {"ok": false, "vehicle_id": "", "quip": "", "reason": "not_ready"}
	if demo_mode or (mode != UI.READY and mode != UI.RESOLVING) or _feedback_busy or _pending_terminal_outcome != -1 or level == null or state == null or run_outcome != GameState.OUTCOME_ONGOING or state.outcome != GameState.OUTCOME_ONGOING:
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
	var tscale: float = _anim_speed()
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
		overlay_view.set_next_available(next_level_id != "" and not demo_mode)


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
	_prevault_mode = ""
	_vault_timer_was_running = false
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
	var door_rect: Rect2 = board_view.vault_door_rect()
	overlay_view.vault_target_rect = door_rect
	board_view.vault_target = door_rect.get_center()
	board_view.vault_suction = 0.0
	overlay_view.queue_redraw()
	board_view.queue_redraw()
	if not instant_animations:
		var tscale: float = _anim_speed()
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
		_refresh_vault_count()
	var did_vault: bool = bool(level_record.get("vaulted", false))
	run_timer.stop()
	overlay_view.vault_progress = 0.0
	overlay_view.vault_target_rect = Rect2()
	board_view.vault_suction = 0.0
	board_view.vault_target = Vector2.ZERO
	overlay_view.queue_redraw()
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
	else:
		vault_screen_requested.emit()


func _finish_run(outcome: int) -> void:
	var elapsed_at_finish: int = run_timer.elapsed_ms()
	_dispatch_queue.clear()
	_preview_state = null
	_preview_terminal = false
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
			_refresh_vault_count()
		if not demo_mode:
			vault_available = false
			if overlay_view != null:
				overlay_view.set_vault_available(false)
			if board_view != null:
				board_view.vault_available = false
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
	if _feedback_busy:
		return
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
	var tscale: float = _anim_speed()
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
	_maybe_start_auto_resolution()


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
	var tscale2: float = _anim_speed()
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
	_maybe_start_auto_resolution()


func _play_events_parallel(events: Array) -> void:
	## Split an action event stream into dispatch groups. Each bus exits the
	## garage and drives to its platform first; its followup boarding/refill/
	## departure events are fired only from the arrival completion trigger.
	var groups: Array = []
	var current: Dictionary = {}
	for raw_ev in events:
		var ev: Dictionary = raw_ev
		var ev_type: String = str(ev.get("type", ""))
		if ev_type == "vehicle_dispatched":
			current = {"dispatch": ev, "followup": []}
			groups.append(current)
		elif ev_type == "outcome_changed":
			continue
		else:
			if current.is_empty():
				current = {"dispatch": {}, "followup": []}
				groups.append(current)
			(current["followup"] as Array).append(ev)
	for group in groups:
		var dispatch_ev: Dictionary = group.get("dispatch", {})
		var followup: Array = group.get("followup", [])
		if dispatch_ev.is_empty():
			var entry: Dictionary = {"events": followup, "ready": true}
			_followup_order.append(entry)
			_drain_ready_followups()
		else:
			_trigger_vehicle_dispatched(dispatch_ev, followup)


func _trigger_followup_events(events: Array) -> void:
	## Boarding-evaluation events fired when a bus arrives at its platform.
	## Each cycle is presented in phases: waiting-slot sweep boardings, full-bus
	## departures, then a separate sequential refill sweep. Cycles and followup
	## batches run in logical order so waiting slots are never overwritten out of
	## order by later cycles.
	if events.is_empty():
		return
	if instant_animations:
		_apply_followup_events_instant(events)
		return
	_followup_visual_queue.append(events)
	if not _followup_visual_worker_running:
		_followup_visual_worker_running = true
		_spawn_visual_job(Callable(self, "_run_followup_visual_worker"))


func _apply_followup_events_instant(events: Array) -> void:
	var boarding_step: int = 0
	for raw_ev in events:
		var ev: Dictionary = raw_ev
		var ev_type: String = str(ev.get("type", ""))
		var cycle: int = int(ev.get("cycle", 0))
		match ev_type:
			"tourist_boarded":
				if audio_service != null:
					audio_service.play_cue("boarding", boarding_step)
				boarding_step += 1
				_trigger_tourist_boarded(ev, cycle)
			"slot_refilled":
				if audio_service != null:
					audio_service.play_cue("refill")
				_apply_refill_immediate(int(ev.get("slot", -1)), str(ev.get("color", "")))
			"vehicle_departed":
				if audio_service != null:
					audio_service.play_cue("departure")
				_trigger_vehicle_departed(ev, cycle)
			"outcome_changed":
				pass
	board_view.highlight_slot = -1
	_apply_visuals_to_board()


func _run_followup_visual_worker() -> void:
	var gen: int = _animation_generation
	while is_inside_tree() and gen == _animation_generation:
		if _followup_visual_queue.is_empty():
			break
		var events: Array = _followup_visual_queue.pop_front()
		await _run_followup_cycles(events, gen)
		if gen != _animation_generation:
			return
	if gen == _animation_generation:
		_followup_visual_worker_running = false


func _run_followup_cycles(events: Array, gen: int) -> void:
	var cycle_order: Array[int] = []
	var cycles: Dictionary = {}
	for raw_ev in events:
		var ev: Dictionary = raw_ev
		var ev_type: String = str(ev.get("type", ""))
		if ev_type != "tourist_boarded" and ev_type != "vehicle_departed" and ev_type != "slot_refilled":
			continue
		var cycle: int = int(ev.get("cycle", 1))
		if not cycles.has(cycle):
			cycles[cycle] = {"board": [], "depart": [], "refill": []}
			cycle_order.append(cycle)
		var bucket: Dictionary = cycles[cycle]
		match ev_type:
			"tourist_boarded":
				(bucket["board"] as Array).append(ev)
			"vehicle_departed":
				(bucket["depart"] as Array).append(ev)
			"slot_refilled":
				(bucket["refill"] as Array).append(ev)
	for cycle in cycle_order:
		if gen != _animation_generation or not is_inside_tree():
			return
		var bucket: Dictionary = cycles[cycle]
		# Phase 1: sweep waiting slots; board tourists and empty their slots.
		var boarding_step: int = 0
		for raw_ev in bucket["board"]:
			var ev: Dictionary = raw_ev
			if audio_service != null:
				audio_service.play_cue("boarding", boarding_step)
			boarding_step += 1
			_trigger_tourist_boarded(ev, cycle)
		_apply_visuals_to_board()
		# Phase 2: check full buses and trigger departures.
		for raw_ev in bucket["depart"]:
			var ev: Dictionary = raw_ev
			if audio_service != null:
				audio_service.play_cue("departure")
			_trigger_vehicle_departed(ev, cycle)
		# Phase 3: sweep vacant waiting slots and refill from the feed.
		for raw_ev in bucket["refill"]:
			if gen != _animation_generation or not is_inside_tree():
				return
			var ev: Dictionary = raw_ev
			if audio_service != null:
				audio_service.play_cue("refill")
			await _run_refill_sequence(int(ev.get("slot", -1)), str(ev.get("color", "")), gen)
			if gen != _animation_generation or not is_inside_tree():
				return
		board_view.highlight_slot = -1
		_apply_visuals_to_board()


func _parking_target_center(vid: String) -> Vector2:
	var vs: Dictionary = _visual_vehicle_state.get(vid, {})
	var idx: int = level.vehicle_index(vid)
	if str(vs.get("location", "")) == "parking" and idx >= 0:
		var bay: int = int(vs.get("bay", 0))
		var vis: Dictionary = board_view.parking_vehicle_visual(bay, Vector2i(level.vehicles[idx].length, level.vehicles[idx].width))
		if not vis.is_empty():
			return vis["center"]
	var vv: Control = _vehicle_views.get(vid)
	if vv != null:
		var vv_global_center: Vector2 = vv.get_global_transform_with_canvas() * (vv.size * 0.5)
		return board_view.get_global_transform_with_canvas().affine_inverse() * vv_global_center
	return Vector2.ZERO


func _trigger_tourist_boarded(ev: Dictionary, cycle: int) -> void:
	var slot: int = int(ev.get("slot", -1))
	var vid: String = str(ev.get("vehicle_id", ""))
	var color: String = str(ev.get("color", ""))
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = ""
		board_view.highlight_slot = slot
	if instant_animations or slot < 0:
		return
	var target_center: Vector2 = _parking_target_center(vid)
	_spawn_visual_job(Callable(self, "_run_board_token_job").bind(slot, color, target_center, _cycle_delay(cycle)))


func _run_board_token_job(slot: int, color: String, target_center: Vector2, delay: float) -> void:
	var gen: int = _animation_generation
	await _wait(delay)
	if gen != _animation_generation or not is_inside_tree():
		return
	var slot_rect: Rect2 = board_view.waiting_slot_rect(slot)
	if slot_rect.size.x <= 0.0:
		return
	var tscale: float = _anim_speed()
	var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
	var token: Control = TouristToken.new()
	token.color_id = color
	token.size = Vector2(d, d)
	token.position = slot_rect.get_center() - Vector2(d, d) * 0.5
	board_view.add_child(token)
	var target: Vector2 = target_center - Vector2(d, d) * 0.5
	var move_time: float = BOARDING_FLIGHT_SECONDS / tscale
	var tween: Tween = _make_tween()
	tween.set_parallel(true)
	tween.tween_property(token, "position", target, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(token, "modulate", Color(1, 1, 1, 0), 0.06 / tscale).set_delay(max(0.0, move_time - 0.05 / tscale))
	await tween.finished
	if gen != _animation_generation:
		return
	if is_instance_valid(token):
		token.queue_free()


func _apply_refill_immediate(slot: int, color: String) -> void:
	if _visual_feed_cursor >= 0 and _visual_feed_cursor < level.feed_sources.size():
		_visual_feed_cursor = min(_visual_feed_cursor + 1, level.feed_stream.size())
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = color
		board_view.highlight_slot = slot


func _run_refill_sequence(slot: int, color: String, gen: int) -> void:
	var slot_rect: Rect2 = board_view.waiting_slot_rect(slot)
	if slot_rect.size.x <= 0.0:
		return
	var source_queue: int = -1
	if _visual_feed_cursor >= 0 and _visual_feed_cursor < level.feed_sources.size():
		source_queue = int(level.feed_sources[_visual_feed_cursor])
	var source_center: Vector2 = slot_rect.get_center()
	if source_queue >= 0:
		source_center = board_view.queue_token_center(source_queue, 0)
	# Lift this queue's front tourist out of the vertical queue without moving
	# the remaining stack yet; the stack slides down after the token lands.
	_visual_feed_cursor = min(_visual_feed_cursor + 1, level.feed_stream.size())
	_visual_queues_remaining = _compute_queues_remaining(_visual_feed_cursor)
	var step: float = board_view.queue_token_step()
	if source_queue >= 0:
		board_view.set_queue_visual_offset(source_queue, -step)
	_apply_visuals_to_board()
	var tscale: float = _anim_speed()
	var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
	var token: Control = TouristToken.new()
	token.color_id = color
	token.size = Vector2(d, d)
	token.position = source_center - Vector2(d, d) * 0.5
	board_view.add_child(token)
	var move_time: float = REFILL_FLIGHT_SECONDS / tscale
	var tween: Tween = _make_tween()
	tween.tween_property(token, "position", slot_rect.get_center() - Vector2(d, d) * 0.5, move_time).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	if gen != _animation_generation or not is_inside_tree():
		if is_instance_valid(token):
			token.queue_free()
		return
	if is_instance_valid(token):
		token.visible = false
		token.queue_free()
	if slot >= 0 and slot < _visual_waiting.size():
		_visual_waiting[slot] = color
		board_view.highlight_slot = slot
	_apply_visuals_to_board()
	if source_queue >= 0:
		var shift_time: float = QUEUE_SHIFT_SECONDS / tscale
		var shift_tween: Tween = _make_tween()
		shift_tween.tween_method(
			func(offset: float) -> void: board_view.set_queue_visual_offset(source_queue, offset),
			-step, 0.0, shift_time
		).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		await shift_tween.finished
		if gen != _animation_generation or not is_inside_tree():
			return
		board_view.set_queue_visual_offset(source_queue, 0.0)
	if board_view.highlight_slot == slot:
		board_view.highlight_slot = -1
	_apply_visuals_to_board()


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

func _anim_speed() -> float:
	var speed: float = animation_speed_scale
	if mode == UI.AUTO_FINISHING:
		speed *= AUTO_RESOLVE_SPEED_MULTIPLIER
	return maxf(0.05, speed)


func _wait(seconds: float) -> void:
	if instant_animations:
		return
	var remaining: float = seconds / _anim_speed()
	var gen: int = _animation_generation
	while remaining > 0.0 and is_inside_tree() and gen == _animation_generation:
		if _animations_paused:
			await get_tree().process_frame
			continue
		await get_tree().process_frame
		remaining -= get_process_delta_time()


func _apply_state_to_view(new_state: RefCounted) -> void:
	state = new_state
	_followup_visual_queue.clear()
	_followup_visual_worker_running = false
	if board_view != null:
		board_view.clear_queue_visual_offsets()
	_clear_hint_highlight()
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
	if _garage_monitor != null:
		var garage_rect: Rect2 = board_view.layout_metrics()["garage_rect"]
		_garage_monitor.position = garage_rect.position
		_garage_monitor.size = garage_rect.size.max(Vector2(1.0, 1.0))
	_parking_layer.position = Vector2.ZERO
	_parking_layer.size = board_view.size
	for vid in _vehicle_views.keys():
		var vv: Control = _vehicle_views[vid]
		var vs: Dictionary = _visual_vehicle_state.get(vid, {})
		var loc: String = str(vs.get("location", "departed"))
		if _vehicle_has_pending_job(vid) or _departing_vehicles.has(vid):
			# Active per-vehicle motion job owns this view until it finishes.
			continue
		if loc == "garage":
			var idx: int = level.vehicle_index(vid)
			_place_vehicle_in_garage(vv, idx)
		elif loc == "parking":
			var idx2: int = level.vehicle_index(vid)
			var bay: int = int(vs.get("bay", 0))
			var footprint := Vector2i(level.vehicles[idx2].length, level.vehicles[idx2].width)
			_place_vehicle_in_parking(vv, bay, footprint)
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
