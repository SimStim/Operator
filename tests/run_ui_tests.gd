extends SceneTree
## Headless presentation flow tests for Milestone 2.
## Usage: godot --headless --path . --script res://tests/run_ui_tests.gd
## Verifies UI state machine, input lock, feedback, auto-finish, loss overlay,
## timer pause/resume, Back confirm, restart and visual/core consistency over
## randomized taps.

const TestContext = preload("res://tests/test_ctx.gd")
const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const GameState = preload("res://src/core/game_state.gd")
const ParkedVehicle = preload("res://src/core/parked_vehicle.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const UI = preload("res://src/presentation/ui_state.gd")

const SCENE_PATH: String = "res://src/presentation/level_screen.tscn"
const APP_SCENE_PATH: String = "res://src/presentation/app_root.tscn"

var t = null
var _save_counter: int = 0


func _cleanup_save_file(path: String) -> void:
	if path == "":
		return
	var abs_path: String = ProjectSettings.globalize_path(path)
	for suffix in ["", ".tmp", ".bak"]:
		var p: String = abs_path + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


func _spawn_screen(clock: Callable = Callable(), instant: bool = true, save_path_override: String = "") -> Control:
	var scene: Control = load(SCENE_PATH).instantiate()
	scene.level_path = "res://tests/fixtures/ui-flow-level.json"
	scene.instant_animations = instant
	scene.animation_speed_scale = 1.0 if instant else 120.0
	_save_counter += 1
	if save_path_override != "":
		scene.save_path = save_path_override
	else:
		scene.save_path = "user://operator_ui_test_%d_%d.json" % [OS.get_process_id(), _save_counter]
	if clock.is_valid():
		scene.timer_clock = clock
	root.add_child(scene)
	await process_frame
	return scene


func _play_witness(screen: Control) -> void:
	var witness: Array = screen.level.solver_metadata.get("witness", [])
	for raw_vid in witness:
		if screen.mode != UI.READY:
			break
		await screen.request_dispatch(str(raw_vid))


func _spawn_app(save_path_override: String = "", pack_id: String = "") -> Control:
	var scene: Control = load(APP_SCENE_PATH).instantiate()
	_save_counter += 1
	if save_path_override != "":
		scene.save_path = save_path_override
	else:
		scene.save_path = "user://operator_ui_app_%d_%d.json" % [OS.get_process_id(), _save_counter]
	if pack_id != "":
		scene.pack_id_override = pack_id
	root.add_child(scene)
	await process_frame
	return scene


func _free_screen(screen: Control, cleanup_save: bool = true) -> void:
	var save_path_to_clean: String = str(screen.save_path)
	screen.queue_free()
	await process_frame
	if cleanup_save:
		_cleanup_save_file(save_path_to_clean)


func _wait_ui_idle(screen: Control, max_frames: int = 400) -> int:
	var frames: int = 0
	while frames < max_frames:
		if screen.mode != UI.RESOLVING and screen.mode != UI.AUTO_FINISHING and not screen._feedback_busy:
			return frames
		await process_frame
		frames += 1
	return frames


func _expected_after(level: RefCounted, state: RefCounted, vid: String, cache: Dictionary) -> Dictionary:
	var result = Core.apply_action(level, state, vid, {"solver_cache": cache})
	if not result.ok:
		return {"ok": false, "state": state, "outcome": state.outcome, "mode": UI.READY}
	var final_state = result.state_after
	var outcome: int = result.outcome
	if outcome == GameState.OUTCOME_AUTO_FINISH:
		var auto_res = Core.auto_finish(level, final_state)
		if auto_res.ok:
			final_state = auto_res.state_after
			outcome = GameState.OUTCOME_WIN
	var next_mode: String = UI.READY
	if outcome == GameState.OUTCOME_WIN:
		next_mode = UI.WON
	elif outcome == GameState.OUTCOME_DEADLOCK_LOSS:
		next_mode = UI.DEADLOCK_LOSS
	elif outcome == GameState.OUTCOME_DOOMED_LOSS:
		next_mode = UI.DOOMED_LOSS
	return {"ok": true, "state": final_state, "outcome": outcome, "mode": next_mode}


func _assert_visual_sync(screen: Control, label: String) -> void:
	var level = screen.level
	var state = screen.state
	t.eq(screen._visual_waiting, state.waiting_slots, "%s: waiting visual matches state" % label)
	t.eq(screen.board_view.waiting_visual, state.waiting_slots, "%s: board waiting matches state" % label)
	var expected_cols: Array = []
	for q in range(level.queues.size()):
		expected_cols.append([])
	for i in range(state.feed_cursor, level.feed_stream.size()):
		var src: int = int(level.feed_sources[i])
		(expected_cols[src] as Array).append(level.feed_stream[i])
	t.eq(screen._visual_queues_remaining, expected_cols, "%s: queue visual matches feed cursor" % label)
	t.eq(screen.board_view.queues_remaining, expected_cols, "%s: board queues match feed cursor" % label)
	var parked_by_idx: Dictionary = {}
	for p in state.parked:
		parked_by_idx[p.vehicle_index] = p
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		var vv: Control = screen._vehicle_views[v.id]
		var vs: Dictionary = screen._visual_vehicle_state.get(v.id, {})
		if (state.garage_mask & (1 << i)) != 0:
			t.eq(str(vs.get("location", "")), "garage", "%s: %s visual garage" % [label, v.id])
			t.check(vv.visible, "%s: %s visible in garage" % [label, v.id])
			var data: Dictionary = screen.board_view.garage_vehicle_visual_rect(i)
			t.check(vv.get_parent() == screen._garage_layer, "%s: %s clipped in garage layer" % [label, v.id])
			var dims: Vector2 = data["size"]
			var center_board: Vector2 = data["center"]
			var center_actual: Vector2 = screen._garage_layer.position + vv.position + vv.pivot_offset
			t.check(vv.size.distance_to(dims) < 0.05, "%s: %s garage size" % [label, v.id])
			t.check(vv.pivot_offset.distance_to(dims * 0.5) < 0.05, "%s: %s pivot center" % [label, v.id])
			t.check(center_actual.distance_to(center_board) < 0.05, "%s: %s garage center" % [label, v.id])
			t.check(abs(vv.rotation - deg_to_rad(float(data["angle"]))) < 0.001, "%s: %s rotation matches pose angle" % [label, v.id])
			var unblocked = Core.is_unblocked(level, state, v.id)
			t.eq(vv.unblocked, unblocked, "%s: %s unblocked highlight matches core" % [label, v.id])
		elif parked_by_idx.has(i):
			var p = parked_by_idx[i]
			t.eq(str(vs.get("location", "")), "parking", "%s: %s visual parking" % [label, v.id])
			t.eq(int(vs.get("bay", -1)), p.bay, "%s: %s bay matches" % [label, v.id])
			t.check(vv.visible, "%s: %s parked visible" % [label, v.id])
			t.check(vv.get_parent() == screen._parking_layer, "%s: %s parked in parking layer" % [label, v.id])
			var p_rect: Rect2 = screen.board_view.parking_vehicle_rect(p.bay, Vector2i(v.length, v.width))
			t.check(vv.position.distance_to(p_rect.position) < 0.05, "%s: %s bay position" % [label, v.id])
			t.check(vv.size.distance_to(p_rect.size) < 0.05, "%s: %s bay size" % [label, v.id])
			t.check(abs(vv.rotation) < 0.001, "%s: %s parked aligned horizontally" % [label, v.id])
			t.check(not vv.unblocked, "%s: %s parked not highlighted" % [label, v.id])
		else:
			t.eq(str(vs.get("location", "")), "departed", "%s: %s visual departed" % [label, v.id])
			t.check(not vv.visible, "%s: %s departed hidden" % [label, v.id])


func _initialize() -> void:
	t = TestContext.new()
	t.begin("ui")
	print("Running Operator UI flow tests (Godot %s)" % Engine.get_version_info()["string"])
	await _test_initial_and_hud()
	await _test_rejected_feedback()
	await _test_legal_dispatch_timer_and_visuals()
	await _test_input_locks()
	await _test_auto_finish_and_restart()
	await _test_early_doom_fail_overlay()
	await _test_deadlock_fail_overlay()
	await _test_back_confirm_and_lifecycle()
	await _test_save_and_settings()
	await _test_level_select_and_progression()
	await _test_vault_flow()
	await _test_all_vaulted_select()
	await _test_randomized_taps()
	if t.failures.is_empty():
		print("All UI tests passed: %d checks, 0 failures" % t.checks)
		quit(0)
	else:
		print("UI TESTS FAILED: %d checks, %d failure(s)" % [t.checks, t.failures.size()])
		for failure in t.failures:
			print("  - " + failure)
		quit(1)


func _test_initial_and_hud() -> void:
	var screen = await _spawn_screen()
	var level = screen.level
	var initial = Core.initial_state(level)
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, initial), "initial UI state matches core initial state")
	t.eq(screen.mode, UI.READY, "initial UI mode READY")
	t.eq(screen.overlay_view.mode, UI.READY, "initial overlay READY")
	t.check(not screen.run_timer.is_started(), "timer not started on level load")
	t.check(not screen.run_timer.is_running(), "timer not running on level load")
	t.eq(screen.run_timer.elapsed_ms(), 0, "timer elapsed zero on level load")
	t.eq(screen._vehicle_views.size(), level.vehicles.size(), "vehicle views created for every vehicle")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_back_center()), "back", "HUD back hit area")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "HUD restart hit area")
	_assert_visual_sync(screen, "initial")
	await _free_screen(screen)


func _test_rejected_feedback() -> void:
	# Blocked tap (instant path and animated tween path) is a pure no-op.
	var screen = await _spawn_screen()
	var level = screen.level
	var key_before: String = Core.canonical_key(level, screen.state)
	await screen.request_dispatch("v3")
	t.eq(Core.canonical_key(level, screen.state), key_before, "blocked tap leaves state unchanged")
	t.eq(screen.state.action_count, 0, "blocked tap does not increment action count")
	t.check(not screen.run_timer.is_started(), "blocked tap does not start timer")
	t.eq(screen.mode, UI.READY, "blocked tap returns to READY")
	t.eq(screen.last_feedback_kind, "blocked", "blocked tap uses blocked feedback path")
	_assert_visual_sync(screen, "after blocked")
	await _free_screen(screen)

	screen = await _spawn_screen(Callable(), false)
	level = screen.level
	key_before = Core.canonical_key(level, screen.state)
	await screen.request_dispatch("v3")
	t.eq(Core.canonical_key(level, screen.state), key_before, "animated blocked bump leaves state unchanged")
	t.eq(screen.last_feedback_kind, "blocked", "animated blocked bump kind")
	t.eq(screen.mode, UI.READY, "animated blocked bump returns READY")
	t.check(not screen._feedback_busy, "blocked feedback releases input lock")
	t.check(not screen.run_timer.is_started(), "animated blocked bump does not start timer")
	await _free_screen(screen)

	# Unknown/not-in-garage taps are ignored no-ops.
	screen = await _spawn_screen()
	level = screen.level
	key_before = Core.canonical_key(level, screen.state)
	await screen.request_dispatch("does-not-exist")
	t.eq(Core.canonical_key(level, screen.state), key_before, "unknown vehicle no-op")
	t.check(not screen.run_timer.is_started(), "unknown vehicle does not start timer")
	await screen.request_dispatch("v0")
	var after_v0 = screen.state
	await screen.request_dispatch("v0")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, after_v0), "tapping parked vehicle no-op")
	await _free_screen(screen)

	# Parking-full rejection cue is distinct and does not change state/timer.
	screen = await _spawn_screen()
	level = screen.level
	var parked: Array = [
		ParkedVehicle.new(1, 0, 0),
		ParkedVehicle.new(2, 0, 1),
		ParkedVehicle.new(3, 0, 2),
		ParkedVehicle.new(4, 0, 3),
	]
	var full_state = GameState.new(
		screen.state.waiting_slots, screen.state.feed_cursor,
		1 << 0, parked, GameState.OUTCOME_ONGOING, 4
	)
	screen.mode = UI.READY
	screen._apply_state_to_view(full_state)
	screen.run_timer.reset()
	var full_key: String = Core.canonical_key(level, full_state)
	await screen.request_dispatch("v0")
	t.eq(screen.last_feedback_kind, "parking_full", "parking-full tap uses distinct feedback path")
	t.eq(Core.canonical_key(level, screen.state), full_key, "parking-full tap leaves state unchanged")
	t.check(not screen.run_timer.is_started(), "parking-full tap does not start timer")
	t.eq(screen.mode, UI.READY, "parking-full tap returns READY")
	_assert_visual_sync(screen, "after parking full")
	await _free_screen(screen)

	# Animated parking-full cue executes tweens and restores presentation state.
	screen = await _spawn_screen(Callable(), false)
	level = screen.level
	var parked2: Array = [
		ParkedVehicle.new(1, 0, 0),
		ParkedVehicle.new(2, 0, 1),
		ParkedVehicle.new(3, 0, 2),
		ParkedVehicle.new(4, 0, 3),
	]
	var full_state2 = GameState.new(
		screen.state.waiting_slots, screen.state.feed_cursor,
		1 << 0, parked2, GameState.OUTCOME_ONGOING, 4
	)
	screen.mode = UI.READY
	screen._apply_state_to_view(full_state2)
	var full_key2: String = Core.canonical_key(level, full_state2)
	await screen.request_dispatch("v0")
	t.eq(screen.last_feedback_kind, "parking_full", "animated parking-full feedback path")
	t.eq(Core.canonical_key(level, screen.state), full_key2, "animated parking-full state unchanged")
	t.check(not screen._feedback_busy, "animated parking-full releases input lock")
	t.check(not screen.run_timer.is_started(), "animated parking-full does not start timer")
	t.eq(screen.board_view.parking_shake_offset, Vector2.ZERO, "animated parking shake resets")
	t.eq(screen.board_view.parking_warning, 0.0, "animated parking warning resets")
	await _free_screen(screen)


func _test_legal_dispatch_timer_and_visuals() -> void:
	var now: Array = [1000]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	var expected = Core.initial_state(level)
	var expected_cache: Dictionary = Solver.new_cache()

	var expected_v0 = _expected_after(level, expected, "v0", expected_cache)
	await screen.request_dispatch("v0")
	expected = expected_v0["state"]
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected), "v0 state matches core replay")
	t.eq(screen.mode, UI.READY, "v0 ongoing returns READY")
	t.check(screen.run_timer.is_started(), "first legal dispatch starts timer")
	t.check(screen.run_timer.is_running(), "timer running during play")
	now[0] += 250
	t.eq(screen.run_timer.elapsed_ms(), 250, "timer advances with clock")
	t.check(screen._vehicle_views["v3"].unblocked, "v3 becomes highlighted unblocked after v0 clears the corridor")
	_assert_visual_sync(screen, "after v0")

	now[0] += 100
	var expected_v1 = _expected_after(level, expected, "v1", expected_cache)
	await screen.request_dispatch("v1")
	expected = expected_v1["state"]
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected), "v1 state matches core replay")
	t.eq(screen.run_timer.elapsed_ms(), 350, "timer keeps elapsed across dispatches")
	_assert_visual_sync(screen, "after v1")

	var key_before: String = Core.canonical_key(level, screen.state)
	await screen.request_dispatch("v5")
	t.eq(Core.canonical_key(level, screen.state), key_before, "blocked v5 rejected after v0/v1")
	t.eq(screen.run_timer.elapsed_ms(), 350, "rejected tap does not alter timer")
	t.eq(screen.last_feedback_kind, "blocked", "v5 blocked feedback")
	_assert_visual_sync(screen, "after rejected v5")
	await _free_screen(screen)


func _test_input_locks() -> void:
	# Real async animation path: second tap while RESOLVING is ignored.
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock, false)
	var level = screen.level
	screen.request_dispatch("v0")
	t.eq(screen.mode, UI.RESOLVING, "legal dispatch locks UI to RESOLVING")
	screen.request_dispatch("v1")
	var frames: int = await _wait_ui_idle(screen)
	t.check(frames < 400, "resolving animation completes")
	t.eq(screen.mode, UI.READY, "UI returns READY after resolution")
	t.eq(screen.state.action_count, 1, "double tap during resolving dispatches only once")
	var expected_cache: Dictionary = Solver.new_cache()
	var expected_res = Core.apply_action(level, Core.initial_state(level), "v0", {"solver_cache": expected_cache})
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected_res.state_after), "locked second tap did not dispatch v1")
	_assert_visual_sync(screen, "after double tap lock")
	# Back ignored during RESOLVING.
	screen.request_dispatch("v1")
	t.eq(screen.mode, UI.RESOLVING, "second dispatch locks again")
	screen._on_back_pressed()
	t.eq(screen.mode, UI.RESOLVING, "Back ignored while RESOLVING")
	await _wait_ui_idle(screen)
	screen.mode = UI.AUTO_FINISHING
	screen.overlay_view.set_mode(UI.AUTO_FINISHING)
	var key_lock: String = Core.canonical_key(level, screen.state)
	screen.request_dispatch("v2")
	await process_frame
	t.eq(Core.canonical_key(level, screen.state), key_lock, "dispatch ignored while AUTO_FINISHING")
	screen._on_back_pressed()
	t.eq(screen.mode, UI.AUTO_FINISHING, "Back ignored while AUTO_FINISHING")
	await _free_screen(screen)


func _test_auto_finish_and_restart() -> void:
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	var path: Array[String] = ["v0", "v1", "v2", "v4", "v5"]
	for vid in path:
		now[0] += 100
		await screen.request_dispatch(vid)
	t.eq(screen.mode, UI.WON, "auto-finish resolves UI to WON")
	t.eq(screen.run_outcome, GameState.OUTCOME_WIN, "auto-finish run outcome WIN")
	t.check(screen.state.is_won(), "auto-finish final core state is won")
	t.check(screen.state.garage_mask == 0 and screen.state.parked.is_empty(), "auto-finish board empty")
	t.check(not screen.run_timer.is_running(), "timer stopped at auto-finish")
	# Timer starts on the first legal dispatch at t=100; the fifth dispatch triggers auto-finish at t=500.
	t.eq(screen.final_elapsed_ms, 400, "auto-finish elapsed time is trigger-time value")
	now[0] += 9999
	t.eq(screen.final_elapsed_ms, 400, "auto-finish animation time excluded from result time")
	t.eq(screen.run_timer.elapsed_ms(), 400, "stopped timer ignores animation time")
	t.eq(screen.overlay_view.mode, UI.WON, "win panel overlay shown")
	t.check(screen.placeholder_score > 0, "placeholder score shown on win panel")
	_assert_visual_sync(screen, "auto finish won")
	var layout: Dictionary = screen.overlay_view._panel_button_layout(screen.overlay_view._win_panel_rect())
	var restart_center: Vector2 = layout["left_center"]
	var back_center: Vector2 = layout["right_center"]
	t.eq(screen.overlay_view.button_at(restart_center), "restart", "win panel Restart button hit")
	t.eq(screen.overlay_view.button_at(back_center), "back", "win panel Back button hit")
	screen._handle_pointer(restart_center)
	await process_frame
	var initial = Core.initial_state(level)
	t.eq(screen.mode, UI.READY, "win Restart returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, initial), "win Restart rebuilds initial state")
	t.check(not screen.run_timer.is_started(), "Restart resets timer")
	t.eq(screen.final_elapsed_ms, 0, "Restart clears elapsed placeholder")
	t.eq(screen.placeholder_score, 0, "Restart clears score placeholder")
	_assert_visual_sync(screen, "after restart from win")
	await _free_screen(screen)

	# Animated (non-instant) auto-finish path executes overlapped tweens + events.
	screen = await _spawn_screen(clock, false)
	screen.animation_speed_scale = 150.0
	for vid2 in path:
		screen.request_dispatch(vid2)
		await _wait_ui_idle(screen)
	t.eq(screen.mode, UI.WON, "animated auto-finish reaches WON")
	t.check(screen.state.is_won(), "animated auto-finish board empty")
	t.check(not screen.run_timer.is_running(), "animated auto-finish timer stopped")
	_assert_visual_sync(screen, "animated auto finish")
	await _free_screen(screen)


func _test_early_doom_fail_overlay() -> void:
	var now: Array = [500]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	await screen.request_dispatch("v0")
	now[0] += 200
	await screen.request_dispatch("v3")
	t.eq(screen.mode, UI.DOOMED_LOSS, "v0->v3 triggers early doom fail mode")
	t.eq(screen.run_outcome, GameState.OUTCOME_DOOMED_LOSS, "early doom run outcome")
	t.check(not screen.run_timer.is_running(), "timer stopped at early doom")
	t.eq(screen.final_elapsed_ms, 200, "elapsed stops at logical early-doom outcome")
	t.eq(screen.placeholder_score, 0, "failed run score zero")
	t.eq(screen.overlay_view.mode, UI.DOOMED_LOSS, "doom fail overlay visible")
	t.check(screen.state.action_count == 2, "doomed board frozen with both actions")
	_assert_visual_sync(screen, "early doom board")
	# Fail panel is anchored in the upper queue region and leaves lower board free.
	var fail_panel: Rect2 = screen.overlay_view._fail_panel_rect()
	var metrics: Dictionary = screen.board_view.layout_metrics()
	var waiting_rect: Rect2 = metrics["waiting_rect"]
	t.check(fail_panel.end.y <= waiting_rect.position.y + 1.0, "fail panel stays over upper/queue region")
	t.check(fail_panel.size.y < screen.size.y * 0.30, "fail overlay is compact not full-screen")
	# Board taps are ignored while frozen.
	var key_before: String = Core.canonical_key(level, screen.state)
	screen.request_dispatch("v1")
	await process_frame
	t.eq(Core.canonical_key(level, screen.state), key_before, "frozen loss board ignores dispatch")
	var layout: Dictionary = screen.overlay_view._panel_button_layout(fail_panel)
	t.eq(screen.overlay_view.button_at(layout["left_center"]), "restart", "fail panel Restart hit")
	t.eq(screen.overlay_view.button_at(layout["right_center"]), "back", "fail panel Back hit")
	# Back from fail opens confirm and cancel returns to frozen fail overlay.
	screen._on_back_pressed()
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Back from fail opens confirm")
	screen._cancel_confirm()
	t.eq(screen.mode, UI.DOOMED_LOSS, "cancel returns to frozen fail overlay")
	t.eq(Core.canonical_key(level, screen.state), key_before, "cancel preserves doomed board")
	# Restart from fail resets to initial state and timer.
	screen._handle_pointer(layout["left_center"])
	await process_frame
	t.eq(screen.mode, UI.READY, "fail Restart returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "fail Restart resets core state")
	t.check(not screen.run_timer.is_started(), "fail Restart resets timer")
	_assert_visual_sync(screen, "after restart from fail")
	await _free_screen(screen)


func _test_deadlock_fail_overlay() -> void:
	var screen = await _spawn_screen()
	var level = screen.level
	for vid in ["v0", "v1", "v2", "v3"]:
		await screen.request_dispatch(vid)
	t.eq(screen.mode, UI.DEADLOCK_LOSS, "parking jam reaches immediate deadlock fail mode")
	t.eq(screen.run_outcome, GameState.OUTCOME_DEADLOCK_LOSS, "deadlock run outcome")
	t.eq(screen.overlay_view.mode, UI.DEADLOCK_LOSS, "deadlock overlay mode")
	t.check(not screen.run_timer.is_running(), "timer stopped at deadlock")
	_assert_visual_sync(screen, "deadlock board")
	var panel: Rect2 = screen.overlay_view._fail_panel_rect()
	t.check(panel.end.y <= (screen.board_view.layout_metrics()["waiting_rect"] as Rect2).position.y + 1.0, "deadlock fail panel upper-only")
	await _free_screen(screen)


func _test_back_confirm_and_lifecycle() -> void:
	var now: Array = [200]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	await screen.request_dispatch("v0")
	now[0] += 300
	t.eq(screen.run_timer.elapsed_ms(), 300, "timer before back confirm")
	screen._on_back_pressed()
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Back opens forfeit confirm")
	t.eq(screen.overlay_view.mode, UI.CONFIRM_FORFEIT, "confirm overlay mode")
	t.check(screen.run_timer.is_paused(), "back confirm pauses timer")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_panel_rect())["left_center"]), "cancel", "confirm cancel hit")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_panel_rect())["right_center"]), "forfeit", "confirm forfeit hit")
	now[0] += 1000
	t.eq(screen.run_timer.elapsed_ms(), 300, "timer paused while confirm open")
	screen._cancel_confirm()
	t.eq(screen.mode, UI.READY, "cancel returns READY")
	t.check(screen.run_timer.is_running(), "cancel resumes timer")
	now[0] += 200
	t.eq(screen.run_timer.elapsed_ms(), 500, "timer continues after cancel")

	# Application background pause/resume.
	screen._notification(screen.NOTIFICATION_APPLICATION_PAUSED)
	t.check(screen.run_timer.is_paused(), "background pauses timer")
	now[0] += 400
	t.eq(screen.run_timer.elapsed_ms(), 500, "background pause freezes elapsed")
	screen._notification(screen.NOTIFICATION_APPLICATION_RESUMED)
	t.check(screen.run_timer.is_running(), "foreground resumes timer")
	now[0] += 100
	t.eq(screen.run_timer.elapsed_ms(), 600, "timer continues after foreground resume")

	# Confirm forfeit discards run, stops timer, goes to menu placeholder, no score.
	screen._on_back_pressed()
	screen._confirm_forfeit()
	t.eq(screen.mode, UI.MENU, "forfeit enters menu placeholder")
	t.eq(screen.overlay_view.mode, UI.MENU, "menu overlay shown")
	t.check(not screen.run_timer.is_running(), "forfeit stops timer")
	t.eq(screen.placeholder_score, 0, "forfeit yields no score")
	now[0] += 500
	t.eq(screen.run_timer.elapsed_ms(), 600, "forfeit frozen elapsed")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._menu_play_center()), "play", "menu play hit")
	screen._on_overlay_button("play")
	await process_frame
	t.eq(screen.mode, UI.READY, "play from menu returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "play restarts level")
	t.check(not screen.run_timer.is_started(), "play resets timer")
	t.eq(screen.run_timer.elapsed_ms(), 0, "play clears elapsed")
	_assert_visual_sync(screen, "after play from menu")
	await _free_screen(screen)


func _test_save_and_settings() -> void:
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var save_path: String = "user://operator_ui_test_save_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var screen = await _spawn_screen(clock, true, save_path)
	var level = screen.level
	var settings_center: Vector2 = screen.overlay_view._hud_settings_center()
	t.eq(screen.overlay_view.button_at(settings_center), "settings", "READY HUD settings hit area")
	# Complete a level cleanly and verify local save status/best.
	for vid in ["v0", "v1", "v2", "v4", "v5"]:
		now[0] += 100
		await screen.request_dispatch(vid)
	t.eq(screen.mode, UI.WON, "save test reaches win")
	t.eq(screen.best_score, screen.placeholder_score, "win updates best score")
	t.eq(bool(screen.level_record.get("solved", false)), true, "win records solved status")
	t.eq(bool(screen.level_record.get("solvedClean", false)), true, "clean win records solvedClean")
	t.eq(int(screen.level_record.get("bestCleanScore", -1)), screen.placeholder_score, "clean win records clean best")
	t.check(FileAccess.file_exists(save_path), "win writes local save file")
	var win_score: int = screen.placeholder_score
	# Restart and win slower -> lower placeholder score does not overwrite best.
	screen._restart_level()
	await process_frame
	now[0] = 0
	for vid2 in ["v0", "v1", "v2", "v4", "v5"]:
		now[0] += 1000
		await screen.request_dispatch(vid2)
	t.eq(screen.mode, UI.WON, "slower save test reaches win")
	t.check(screen.placeholder_score < win_score, "slower run scores lower than prior best")
	t.eq(screen.best_score, win_score, "lower score does not overwrite saved best")
	t.eq(int(screen.level_record.get("bestCleanScore", -1)), win_score, "lower score keeps clean best")
	await _free_screen(screen, false)

	# New screen with same save path loads saved record and settings.
	var screen2 = await _spawn_screen(clock, true, save_path)
	t.eq(screen2.best_score, win_score, "reload restores saved best score")
	t.eq(bool(screen2.level_record.get("solved", false)), true, "reload restores solved status")
	t.eq(screen2.overlay_view.settings_sound, true, "default sound setting shown")
	t.eq(screen2.overlay_view.settings_music, true, "default music setting shown")

	# Open settings from READY after a dispatch: timer pauses and resumes on close.
	await screen2.request_dispatch("v0")
	now[0] += 50
	t.eq(screen2.run_timer.elapsed_ms(), 50, "timer running before settings")
	screen2._handle_pointer(screen2.overlay_view._hud_settings_center())
	t.eq(screen2.mode, UI.SETTINGS, "settings button opens settings mode")
	t.eq(screen2.overlay_view.mode, UI.SETTINGS, "settings overlay mode")
	t.check(screen2.run_timer.is_paused(), "settings pauses hidden timer")
	now[0] += 500
	t.eq(screen2.run_timer.elapsed_ms(), 50, "timer frozen while settings open")
	# Toggle sound + music icon buttons.
	screen2._handle_pointer(screen2.overlay_view._settings_sound_center())
	t.eq(screen2.overlay_view.settings_sound, false, "sound toggle off")
	t.eq(bool(screen2.save_store.get_settings()["sound"]), false, "sound setting saved")
	screen2._handle_pointer(screen2.overlay_view._settings_music_center())
	t.eq(screen2.overlay_view.settings_music, false, "music toggle off")
	t.eq(bool(screen2.save_store.get_settings()["music"]), false, "music setting saved")
	# Back/Escape closes settings and resumes the paused timer.
	screen2._on_back_pressed()
	t.eq(screen2.mode, UI.READY, "backs closes settings to READY")
	t.check(screen2.run_timer.is_running(), "closing settings resumes timer")
	now[0] += 25
	t.eq(screen2.run_timer.elapsed_ms(), 75, "timer continues after settings close")
	# Settings accessible from MENU and returns to MENU.
	screen2._on_back_pressed()
	screen2._confirm_forfeit()
	t.eq(screen2.mode, UI.MENU, "forfeit reaches menu for settings test")
	var menu_settings: Vector2 = screen2.overlay_view._menu_settings_center()
	t.eq(screen2.overlay_view.button_at(menu_settings), "settings", "MENU settings hit area")
	screen2._handle_pointer(menu_settings)
	t.eq(screen2.mode, UI.SETTINGS, "menu opens settings")
	t.eq(screen2.overlay_view.settings_sound, false, "reloaded settings sound off")
	t.eq(screen2.overlay_view.settings_music, false, "reloaded settings music off")
	screen2._handle_pointer(screen2.overlay_view._settings_close_center())
	t.eq(screen2.mode, UI.MENU, "settings close returns MENU")
	await _free_screen(screen2, false)

	# Toggled settings persist across fresh reload.
	var screen3 = await _spawn_screen(clock, true, save_path)
	t.eq(screen3.overlay_view.settings_sound, false, "persisted sound setting reloaded")
	t.eq(screen3.overlay_view.settings_music, false, "persisted music setting reloaded")
	await _free_screen(screen3, false)
	_cleanup_save_file(save_path)


func _test_level_select_and_progression() -> void:
	var save_path: String = "user://operator_ui_m4_select_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	t.check(select_view != null, "app starts on level select screen")
	t.eq(select_view.vault_mode, false, "level select main mode")
	t.eq(select_view.card_count(), 18, "level select shows 18 campaign cards")
	t.eq(str(select_view.display_entry(0)["id"]), "tutorial-01", "first card is tutorial-01")
	t.eq(str(select_view.display_entry(1)["id"]), "tutorial-02", "second card is tutorial-02")
	t.check(app.progression.is_unlocked("tutorial-01"), "first level unlocked on select")
	t.check(not app.progression.is_unlocked("tutorial-02"), "second level locked initially")
	# Locked card tap does nothing.
	select_view._handle_pointer(select_view.card_rect_for_index(1).get_center())
	await process_frame
	t.check(app.current_view == select_view, "locked card tap does not open level")
	# Tap first card opens level screen.
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await process_frame
	t.check(app.current_view is Control and app.level_screen != null, "unlocked card opens level screen")
	t.eq(app.active_level_id, "tutorial-01", "active level id set")
	t.check(app.level_screen.level_path.ends_with("tutorial-01.json"), "active level path opened")
	t.eq(app.level_screen.mode, UI.READY, "opened level READY")
	t.check(app.level_screen.vault_available, "unsolved level vault button available")
	var level_screen = app.level_screen
	level_screen.instant_animations = true
	await _play_witness(level_screen)
	t.eq(level_screen.mode, UI.WON, "tutorial-01 wins")
	t.eq(level_screen.next_level_id, "tutorial-02", "Next Level set after clean win")
	t.check(level_screen.overlay_view.next_available, "win panel Next button available")
	t.check(not level_screen.vault_available, "solved level vault button disabled")
	var win_panel: Rect2 = level_screen.overlay_view._win_panel_rect()
	var next_center: Vector2 = level_screen.overlay_view._win_next_center(win_panel)
	t.eq(level_screen.overlay_view.button_at(next_center), "next", "win Next hit area")
	level_screen._handle_pointer(next_center)
	await process_frame
	t.eq(app.active_level_id, "tutorial-02", "Next Level opens tutorial-02")
	t.check(app.level_screen != null and app.level_screen.mode == UI.READY, "next level READY")
	# Forfeit from READY returns to level select with no score.
	var screen2 = app.level_screen
	screen2.instant_animations = true
	var legal2: Array[String] = Core.legal_actions(screen2.level, screen2.state)
	await screen2.request_dispatch(legal2[0])
	t.check(screen2.run_timer.is_started(), "dispatch starts timer before forfeit")
	screen2._on_back_pressed()
	t.eq(screen2.mode, UI.CONFIRM_FORFEIT, "back opens confirm on level screen")
	screen2._confirm_forfeit()
	await process_frame
	t.check(app.current_view != null and not (app.current_view is Control and app.current_view == screen2), "forfeit returns to level select")
	t.eq(app.active_level_id, "", "active level cleared on select")
	var select2 = app.current_view
	t.eq(select2.card_count(), 18, "main path still shows all non-vaulted levels")
	t.check(app.progression.is_solved("tutorial-01"), "tutorial-01 remains solved after forfeit")
	t.check(app.progression.is_unlocked("tutorial-02"), "tutorial-02 unlocked after win")
	t.check(not app.progression.is_solved("tutorial-02"), "forfeited tutorial-02 not solved")
	t.check(app.progression.best_score("tutorial-01") > 0, "best score recorded for solved level")
	await _free_screen(app, true)
	_cleanup_save_file(save_path)


func _test_vault_flow() -> void:
	var save_path: String = "user://operator_ui_m4_vault_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	# Open tutorial-01 and Vault from READY.
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await process_frame
	var screen = app.level_screen
	screen.instant_animations = true
	t.eq(app.active_level_id, "tutorial-01", "vault test opens tutorial-01")
	var vault_center: Vector2 = screen.overlay_view._hud_vault_center()
	t.eq(screen.overlay_view.button_at(vault_center), "vault", "READY HUD vault hit area")
	var legal_v: Array[String] = Core.legal_actions(screen.level, screen.state)
	await screen.request_dispatch(legal_v[0])
	t.check(screen.run_timer.is_started(), "timer running before vault")
	screen._handle_pointer(vault_center)
	await process_frame
	t.check(app.current_view != null and app.active_level_id == "", "vault exits to level select")
	t.check(app.progression.is_vaulted("tutorial-01"), "vaulted flag set on select return")
	t.check(not app.progression.is_solved("tutorial-01"), "vault does not solve level")
	t.eq(app.progression.vault_count(), 1, "vault count 1")
	var select2 = app.current_view
	t.eq(select2.card_count(), 17, "main path hides vaulted level")
	t.check(select2.button_at(select2._header_vault_center()) == "vault", "level select vault icon hit")
	select2._handle_pointer(select2._header_vault_center())
	await process_frame
	var vault_view = app.current_view
	t.eq(vault_view.vault_mode, true, "vault screen mode")
	t.eq(vault_view.card_count(), 1, "vault screen lists vaulted level")
	t.eq(str(vault_view.display_entry(0)["id"]), "tutorial-01", "vault card is tutorial-01")
	t.eq(vault_view.button_at(vault_view._header_back_center()), "back", "vault back hit")
	vault_view._handle_pointer(vault_view.card_rect_for_index(0).get_center())
	await process_frame
	t.eq(app.active_level_id, "tutorial-01", "vault card opens level")
	var screen2 = app.level_screen
	screen2.instant_animations = true
	t.check(screen2.vault_available, "vaulted unsolved level still can be vaulted/replayed")
	# Win from Vault: marks solved, removes from Vault, unlocks next.
	await _play_witness(screen2)
	t.eq(screen2.mode, UI.WON, "vault replay reaches win")
	t.check(app.progression.is_solved("tutorial-01"), "winning from vault solves level")
	t.check(not app.progression.is_vaulted("tutorial-01"), "winning from vault removes vault flag")
	t.eq(app.progression.vault_count(), 0, "vault count clears after solve")
	t.eq(screen2.next_level_id, "tutorial-02", "next level after vault solve")
	screen2._on_back_pressed()
	screen2._confirm_forfeit()
	await process_frame
	t.check(app.current_view != null and app.active_level_id == "", "win back returns to level select")
	var select3 = app.current_view
	t.eq(select3.card_count(), 18, "solved vaulted level back in main path")
	# Vault from fail overlay on a doomed branch.
	app._open_level("medium-03")
	await process_frame
	var fail_screen = app.level_screen
	fail_screen.instant_animations = true
	t.check(fail_screen != null, "opened medium-03 for fail vault test")
	await fail_screen.request_dispatch("v4")
	t.eq(fail_screen.mode, UI.DOOMED_LOSS, "medium-03 losing move reaches early doom")
	var fail_panel: Rect2 = fail_screen.overlay_view._fail_panel_rect()
	var fail_vault_center: Vector2 = fail_screen.overlay_view._fail_vault_center(fail_panel)
	t.eq(fail_screen.overlay_view.button_at(fail_vault_center), "vault", "fail overlay vault hit area")
	fail_screen._handle_pointer(fail_vault_center)
	await process_frame
	t.check(app.active_level_id == "", "vault from fail returns to level select")
	t.check(app.progression.is_vaulted("medium-03"), "fail-overlay vault sets vaulted")
	t.check(not app.progression.is_solved("medium-03"), "fail-overlay vault not solved")
	t.eq(app.progression.vault_count(), 1, "vaulted fail level counted")
	# Vault ignored during RESOLVING/AUTO_FINISHING.
	app._open_level("tutorial-02")
	await process_frame
	var lock_screen = app.level_screen
	lock_screen.mode = UI.RESOLVING
	await lock_screen._request_vault()
	t.eq(lock_screen.mode, UI.RESOLVING, "vault ignored while RESOLVING")
	lock_screen.mode = UI.AUTO_FINISHING
	await lock_screen._request_vault()
	t.eq(lock_screen.mode, UI.AUTO_FINISHING, "vault ignored while AUTO_FINISHING")
	t.check(not app.progression.is_vaulted("tutorial-02"), "ignored vault does not alter save")
	await _free_screen(app, true)
	_cleanup_save_file(save_path)

	# Animated vault path settles/reset board suction and vault state.
	var anim_path: String = "user://operator_ui_m4_vault_anim_%d.json" % OS.get_process_id()
	_cleanup_save_file(anim_path)
	var anim_screen = await _spawn_screen(Callable(), false, anim_path)
	anim_screen.animation_speed_scale = 120.0
	t.eq(anim_screen.mode, UI.READY, "animated vault screen READY")
	await anim_screen._request_vault()
	t.eq(anim_screen.mode, UI.MENU, "animated vault returns MENU when standalone")
	t.eq(anim_screen.board_view.vault_suction, 0.0, "animated vault resets board suction")
	t.eq(anim_screen.overlay_view.vault_progress, 0.0, "animated vault resets overlay progress")
	t.eq(bool(anim_screen.save_store.get_level("ui-flow-level").get("vaulted", false)), true, "animated vault persisted")
	await _free_screen(anim_screen, true)
	_cleanup_save_file(anim_path)


func _test_all_vaulted_select() -> void:
	var save_path: String = "user://operator_ui_m4_allvault_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var store = load("res://src/app/save_store.gd").new(save_path)
	store.load_save()
	var catalog = load("res://src/app/level_catalog.gd").new()
	for i in range(catalog.count()):
		store.set_vaulted(str(catalog.level_entry_at(i)["id"]), true)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	t.eq(select_view.vault_mode, false, "all-vaulted main select still shows")
	t.eq(select_view.card_count(), 0, "all-vaulted main path has no cards")
	t.eq(select_view.button_at(select_view._header_vault_center()), "vault", "all-vaulted vault button accessible")
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await process_frame
	t.check(app.current_view == select_view, "empty all-vaulted main ignores empty grid tap")
	select_view._handle_pointer(select_view._header_vault_center())
	await process_frame
	t.eq(app.current_view.vault_mode, true, "all-vaulted opens Vault screen")
	t.eq(app.current_view.card_count(), 18, "Vault screen lists all vaulted levels")
	t.eq(app.current_view.button_at(app.current_view._header_back_center()), "back", "Vault back hit")
	app.current_view._handle_pointer(app.current_view._header_back_center())
	await process_frame
	t.eq(app.current_view.vault_mode, false, "Vault back returns main select")
	await _free_screen(app, true)
	_cleanup_save_file(save_path)


func _test_randomized_taps() -> void:
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	var expected = Core.initial_state(level)
	var expected_cache: Dictionary = Solver.new_cache()
	var ids: Array[String] = level.vehicle_id_list()
	var rng_state: int = 987654321
	var accepted: int = 0
	var rejected: int = 0
	for step in range(100):
		if screen.mode != UI.READY:
			screen._restart_level()
			await process_frame
			expected = Core.initial_state(level)
			expected_cache = Solver.new_cache()
			t.eq(screen.mode, UI.READY, "random step %d restart READY" % step)
			t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected), "random step %d restart initial state" % step)
		rng_state = (rng_state * 48271) % 2147483647
		if rng_state == 0:
			rng_state = 1
		var vid: String = ids[rng_state % ids.size()]
		var exp: Dictionary = _expected_after(level, expected, vid, expected_cache)
		await screen.request_dispatch(vid)
		if bool(exp["ok"]):
			accepted += 1
		else:
			rejected += 1
		expected = exp["state"]
		t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected), "random step %d (%s) state matches core" % [step, vid])
		t.eq(screen.mode, str(exp["mode"]), "random step %d (%s) UI mode matches outcome" % [step, vid])
		if str(exp["mode"]) == UI.READY:
			t.check(screen.run_timer.is_started() == (expected.action_count > 0), "random step %d timer started matches action count" % step)
			if expected.action_count > 0:
				t.check(screen.run_timer.is_running(), "random step %d timer running while READY" % step)
		else:
			t.check(not screen.run_timer.is_running(), "random step %d timer stopped at terminal UI" % step)
		_assert_visual_sync(screen, "random step %d (%s)" % [step, vid])
	t.check(accepted >= 15, "randomized taps exercised legal dispatches (accepted %d)" % accepted)
	t.check(rejected >= 15, "randomized taps exercised rejections/no-ops (rejected %d)" % rejected)
	await _free_screen(screen)
