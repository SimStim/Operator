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
const TouristToken = preload("res://src/presentation/tourist_token.gd")
const AssetArt = preload("res://src/presentation/asset_art.gd")
const Palette = preload("res://src/themes/default_palette.gd")
const Fonts = preload("res://src/themes/fonts.gd")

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


func _wait_level_screen(app: Control, max_frames: int = 30) -> Control:
	var frames: int = 0
	while frames < max_frames and app.level_screen == null:
		await process_frame
		frames += 1
	await process_frame
	return app.level_screen


func _free_screen(screen: Control, cleanup_save: bool = true) -> void:
	var save_path_to_clean: String = str(screen.save_path)
	screen.queue_free()
	await process_frame
	if cleanup_save:
		_cleanup_save_file(save_path_to_clean)


func _wait_ui_idle(screen: Control, max_frames: int = 400) -> int:
	var frames: int = 0
	while frames < max_frames:
		if screen.mode != UI.RESOLVING and screen.mode != UI.AUTO_FINISHING \
				and not screen._feedback_busy and not screen._dispatch_processing \
				and screen._departing_vehicles.is_empty() and screen._arrivals_in_flight == 0:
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
	for q in range(level.queues.size()):
		t.check(absf(screen.board_view.queue_visual_offset(q)) < 0.01, "%s: queue %d visual shift settled" % [label, q])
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
			# No persistent blocked/unblocked state marker or chevron in M5.
			t.eq(vv.get("unblocked"), null, "%s: %s has no unblocked marker property" % [label, v.id])
			t.check(not vv.has_method("_draw_chevron"), "%s: %s has no chevron drawing" % [label, v.id])
		elif parked_by_idx.has(i):
			var p = parked_by_idx[i]
			t.eq(str(vs.get("location", "")), "parking", "%s: %s visual parking" % [label, v.id])
			t.eq(int(vs.get("bay", -1)), p.bay, "%s: %s bay matches" % [label, v.id])
			t.check(vv.visible, "%s: %s parked visible" % [label, v.id])
			t.check(vv.get_parent() == screen._parking_layer, "%s: %s parked in parking layer" % [label, v.id])
			var p_vis: Dictionary = screen.board_view.parking_vehicle_visual(p.bay, Vector2i(v.length, v.width))
			var p_center: Vector2 = screen._parking_layer.position + vv.position + vv.pivot_offset
			t.check(p_center.distance_to(p_vis["center"]) < 0.05, "%s: %s bay center" % [label, v.id])
			t.check(vv.size.distance_to(p_vis["size"]) < 0.05, "%s: %s bay size" % [label, v.id])
			t.check(abs(vv.rotation - deg_to_rad(float(p_vis["angle"]))) < 0.001, "%s: %s parked on 45-degree platform" % [label, v.id])
			t.check(not vv.hint_active, "%s: %s parked no hint highlight" % [label, v.id])
		else:
			t.eq(str(vs.get("location", "")), "departed", "%s: %s visual departed" % [label, v.id])
			t.check(not vv.visible, "%s: %s departed hidden" % [label, v.id])


func _initialize() -> void:
	t = TestContext.new()
	t.begin("ui")
	print("Running Operator UI flow tests (Godot %s)" % Engine.get_version_info()["string"])
	await _test_initial_and_hud()
	await _test_graphics_assets()
	await _test_fonts_and_assets()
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
	await _test_call_frank_and_scoring()
	await _test_top_bar_always_active()
	await _test_audio_and_coverage()
	await _test_parallel_triggers()
	await _test_continuous_boarding_and_road_clear()
	await _test_auto_resolution_steady_state()
	await _test_demo_mode()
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
	var ov = screen.overlay_view
	t.check(not ov.has_method("_hud_back_center"), "no on-screen back button in level HUD")
	t.eq(ov.button_at(ov._hud_vault_center()), "vault", "HUD Vault top-left hit area")
	t.eq(ov.button_at(ov._hud_levels_center()), "levels", "HUD Levels hit area")
	t.eq(ov.button_at(ov._hud_restart_center()), "restart", "HUD Restart top-centre hit area")
	t.eq(ov.button_at(ov._hud_about_center()), "about", "HUD About hit area")
	t.eq(ov.button_at(ov._hud_settings_center()), "settings", "HUD Settings top-right hit area")
	t.check(ov._hud_vault_center().x < ov._hud_levels_center().x and ov._hud_levels_center().x < ov._hud_restart_center().x and ov._hud_restart_center().x < ov._hud_about_center().x and ov._hud_about_center().x < ov._hud_settings_center().x, "top bar order Vault / Levels / Restart / About / Settings")
	t.check(absf(ov._hud_restart_center().x - ov.size.x * 0.5) < 0.01, "Restart is centred in top bar")
	t.check(ov._hud_vault_center().x < ov.size.x * 0.25, "Vault sits in top-left corner")
	t.check(ov._hud_settings_center().x > ov.size.x * 0.75, "Settings sits in top-right corner")
	_assert_visual_sync(screen, "initial")
	await _free_screen(screen)


func _test_graphics_assets() -> void:
	t.check(AssetArt.FRANK_BILLBOARD != null, "imported billboard texture loads")
	t.eq(AssetArt.FRANK_BILLBOARD.get_size(), Vector2(1152, 384), "imported billboard keeps 3:1 aspect")
	t.check(AssetArt.VAULT_DOOR != null, "imported vault door texture loads")
	t.eq(AssetArt.VAULT_DOOR.get_size(), Vector2(512, 512), "imported vault door is square")
	t.check(AssetArt.FRANK_PORTRAIT != null, "imported Frank portrait texture loads")
	t.eq(AssetArt.FRANK_PORTRAIT.get_size(), Vector2(648, 864), "imported portrait keeps 3:4 aspect")
	t.check(AssetArt.SPLASH != null, "composed splash texture loads")
	t.check(AssetArt.GODOT_ICON != null, "official Godot icon texture loads")
	t.eq(AssetArt.GODOT_ICON.get_size(), Vector2(1024, 1024), "official Godot icon keeps square aspect")
	t.eq(str(ProjectSettings.get_setting("application/boot_splash/image", "")), "res://assets/splash.png", "boot splash uses composed mascot splash")
	var screen = await _spawn_screen()
	var m: Dictionary = screen.board_view.layout_metrics()
	var queue_rect: Rect2 = m["queue_rect"]
	var bb: Rect2 = screen.board_view.frank_billboard_rect()
	var door: Rect2 = screen.board_view.vault_door_rect()
	t.check(queue_rect.encloses(bb), "billboard rect stays inside queue panel")
	t.check(queue_rect.encloses(door), "vault door rect stays inside queue panel")
	t.check(absf(bb.size.x / bb.size.y - 3.0) < 0.01, "billboard rect matches 3:1 image aspect")
	t.check(absf(door.size.x - door.size.y) < 0.01, "vault door rect is square")
	t.check(not bb.intersects(door), "billboard and vault door rects do not overlap")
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
	t.eq(screen.mode, UI.READY, "animated blocked bump stays READY")
	t.check(screen._feedback_busy, "animated blocked bump starts non-blocking feedback")
	await _wait_ui_idle(screen, 1200)
	t.check(not screen._feedback_busy, "animated blocked bump releases feedback flag")
	t.check(not screen.run_timer.is_started(), "animated blocked bump does not start timer")
	await _free_screen(screen)

	# Tap during blocked-bump feedback applies immediately (no serialized wait).
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 2.0
	level = screen.level
	screen.request_dispatch("v3")
	t.check(screen._feedback_busy, "blocked feedback animation is active")
	screen.request_dispatch("v0")
	t.eq(screen.state.action_count, 1, "tap during feedback applies immediately without waiting")
	var fb_frames: int = await _wait_ui_idle(screen, 1200)
	t.check(fb_frames < 1200, "feedback + concurrent dispatch completes")
	t.eq(screen.state.action_count, 1, "concurrent dispatch remains applied after feedback")
	var expected_after_fb: Dictionary = Solver.new_cache()
	var fb_expected = Core.apply_action(level, Core.initial_state(level), "v0", {"solver_cache": expected_after_fb})
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, fb_expected.state_after), "during-feedback dispatch state matches core")
	await _free_screen(screen)

	# Bump timing: the blocker stays still while the tapped bus approaches and
	# only starts shaking at contact when the bumping bus begins backing off.
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 0.5
	level = screen.level
	var bump_vv: Control = screen._vehicle_views["v3"]
	var blocker_vv: Control = screen._vehicle_views["v0"]
	var bump_base: Vector2 = bump_vv.position
	var blocker_base: Vector2 = blocker_vv.position
	screen.request_dispatch("v3")
	await process_frame
	await create_timer(0.06).timeout
	t.check(bump_vv.position.distance_to(bump_base) > 0.1, "bumping bus is moving forward before contact")
	t.check(blocker_vv.position.distance_to(blocker_base) < 0.01, "blocker does not shake before being bumped")
	var bump_frames: int = await _wait_ui_idle(screen, 1200)
	t.check(bump_frames < 1200, "slow blocked bump completes")
	t.check(bump_vv.position.distance_to(bump_base) < 0.01, "bumping bus returns to original spot")
	t.check(blocker_vv.position.distance_to(blocker_base) < 0.01, "blocker returns to original spot after shake")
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
	t.check(screen._feedback_busy, "animated parking-full starts non-blocking feedback")
	await _wait_ui_idle(screen, 1200)
	t.check(not screen._feedback_busy, "animated parking-full releases feedback flag")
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
	t.check(Core.is_unblocked(level, screen.state, "v3"), "core still tracks v3 unblocked after v0 (not shown as marker)")
	t.check(not screen._vehicle_views["v3"].hint_active, "unblocked bus has no persistent highlight marker")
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
	# Real async animation path: taps during RESOLVING are queued and dispatched
	# one by one after the current cascade finishes (never ignored/lost).
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock, false)
	var level = screen.level
	screen.request_dispatch("v0")
	t.eq(screen.mode, UI.RESOLVING, "legal dispatch enters RESOLVING")
	screen.request_dispatch("v1")
	t.eq(screen.mode, UI.RESOLVING, "animation remains RESOLVING while next tap queues")
	var frames: int = await _wait_ui_idle(screen)
	t.check(frames < 400, "resolving animation + queued dispatch completes")
	t.eq(screen.mode, UI.READY, "UI returns READY after queued dispatches resolve")
	t.eq(screen.state.action_count, 2, "tap during resolving queues and dispatches v1 one by one")
	var expected_cache: Dictionary = Solver.new_cache()
	var step0 = Core.apply_action(level, Core.initial_state(level), "v0", {"solver_cache": expected_cache})
	var expected_res = Core.apply_action(level, step0.state_after, "v1", {"solver_cache": expected_cache})
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, expected_res.state_after), "queued second tap applies after first cascade")
	_assert_visual_sync(screen, "after queued tap during resolving")
	# Duplicate queued tap for the same bus is ignored.
	screen._restart_level()
	await process_frame
	screen.request_dispatch("v0")
	screen.request_dispatch("v1")
	screen.request_dispatch("v1")
	await _wait_ui_idle(screen)
	t.eq(screen.state.action_count, 2, "duplicate queued tap is ignored")
	# Back ignored during RESOLVING.
	screen._restart_level()
	await process_frame
	var legal_now: Array[String] = Core.legal_actions(level, screen.state)
	screen.request_dispatch(legal_now[0])
	t.eq(screen.mode, UI.RESOLVING, "dispatch enters RESOLVING")
	screen._on_back_pressed()
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Back button active during RESOLVING opens confirm")
	t.check(screen._animations_paused, "confirm pauses cascade animations")
	screen._cancel_confirm()
	t.eq(screen.mode, UI.RESOLVING, "cancel resumes RESOLVING cascade")
	t.check(not screen._animations_paused, "cancel resumes animations")
	await _wait_ui_idle(screen)
	screen.mode = UI.AUTO_FINISHING
	screen.overlay_view.set_mode(UI.AUTO_FINISHING)
	var key_lock: String = Core.canonical_key(level, screen.state)
	screen.request_dispatch("v2")
	await process_frame
	t.eq(Core.canonical_key(level, screen.state), key_lock, "dispatch ignored while AUTO_FINISHING")
	screen._on_back_pressed()
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Back button active during AUTO_FINISHING opens confirm")
	screen._cancel_confirm()
	t.eq(screen.mode, UI.AUTO_FINISHING, "cancel returns AUTO_FINISHING")
	await _free_screen(screen)

	# Non-blocking taps during an active cascade: second legal tap applies
	# logically immediately and starts its garage exit concurrently.
	screen = await _spawn_screen(clock, false)
	screen.animation_speed_scale = 1.0
	level = screen.level
	var second_vv: Control = screen._vehicle_views["v1"]
	var second_base: Vector2 = second_vv.position
	screen.request_dispatch("v0")
	await process_frame
	screen.request_dispatch("v1")
	t.eq(screen.state.action_count, 2, "tap during ongoing cascade applies immediately without queue wait")
	t.eq(str((screen._visual_vehicle_state.get("v1", {}) as Dictionary).get("location", "")), "transit", "second dispatched bus enters transit toward its platform")
	await create_timer(0.05).timeout
	t.eq(screen.mode, UI.RESOLVING, "previous cascade still animating while second bus exits garage")
	t.check(second_vv.position.distance_to(second_base) > 0.1, "second bus visibly moves out of garage concurrently")
	var immediate_frames: int = await _wait_ui_idle(screen, 1200)
	t.check(immediate_frames < 1200, "concurrent dispatch animation completes")
	t.eq(screen.mode, UI.READY, "concurrent dispatches return READY")
	var exp_cache2: Dictionary = Solver.new_cache()
	var e0 = Core.apply_action(level, Core.initial_state(level), "v0", {"solver_cache": exp_cache2})
	var e1 = Core.apply_action(level, e0.state_after, "v1", {"solver_cache": exp_cache2})
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, e1.state_after), "concurrent dispatch actions match core sequence")
	_assert_visual_sync(screen, "after concurrent dispatch")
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
	var win_panel: Rect2 = screen.overlay_view._win_panel_rect()
	var layout: Dictionary = screen.overlay_view._panel_button_layout(win_panel)
	t.eq(screen.overlay_view.button_at(layout["left_center"]), "", "win panel has no duplicate Restart button")
	t.eq(screen.overlay_view.button_at(layout["right_center"]), "", "win panel has no on-screen Back button")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_vault_center()), "vault", "win top-bar Vault active")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "win top-bar Restart active")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_settings_center()), "settings", "win top-bar Settings active")
	screen._handle_pointer(screen.overlay_view._hud_restart_center())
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
	t.eq(screen.overlay_view.button_at(layout["left_center"]), "", "fail panel has no left-side button")
	t.eq(screen.overlay_view.button_at(layout["right_center"]), "", "fail panel has no on-screen Back button")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._fail_restart_center()), "restart", "fail modal Restart active")
	t.check(screen.overlay_view._fail_restart_radius() > float(screen.overlay_view._metrics()["hud_radius"]), "fail modal Restart icon larger than top-bar icon")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "fail top-bar Restart active")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_vault_center()), "vault", "fail top-bar Vault active")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_settings_center()), "settings", "fail top-bar Settings active")
	# Restart from fail top bar resets to initial state and timer.
	screen._handle_pointer(screen.overlay_view._hud_restart_center())
	await process_frame
	t.eq(screen.mode, UI.READY, "fail Restart returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "fail Restart resets core state")
	t.check(not screen.run_timer.is_started(), "fail Restart resets timer")
	_assert_visual_sync(screen, "after restart from fail")
	# Android Back from a resolved fail state exits directly (no active timer).
	await screen.request_dispatch("v0")
	now[0] += 200
	await screen.request_dispatch("v3")
	t.eq(screen.mode, UI.DOOMED_LOSS, "replayed doomed branch reaches fail")
	screen._notification(screen.NOTIFICATION_WM_GO_BACK_REQUEST)
	t.eq(screen.mode, UI.MENU, "Android Back from resolved fail exits directly")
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
	t.eq(screen.overlay_view.button_at(screen.overlay_view._fail_restart_center()), "restart", "deadlock modal Restart active")
	screen._handle_pointer(screen.overlay_view._fail_restart_center())
	await process_frame
	t.eq(screen.mode, UI.READY, "deadlock modal Restart returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "deadlock modal Restart resets core state")
	_assert_visual_sync(screen, "after modal restart from deadlock")
	await _free_screen(screen)


func _test_back_confirm_and_lifecycle() -> void:
	var now: Array = [200]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock)
	var level = screen.level
	await screen.request_dispatch("v0")
	now[0] += 300
	t.eq(screen.run_timer.elapsed_ms(), 300, "timer before back confirm")
	screen._notification(screen.NOTIFICATION_WM_GO_BACK_REQUEST)
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Android Back opens forfeit confirm")
	t.eq(screen.overlay_view.mode, UI.CONFIRM_FORFEIT, "confirm overlay mode")
	t.check(screen.run_timer.is_paused(), "back confirm pauses timer")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_panel_rect())["left_center"]), "cancel", "confirm cancel hit")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_panel_rect())["right_center"]), "forfeit", "confirm forfeit hit")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_vault_center()), "vault", "top-bar Vault active in leave confirm")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "top-bar Restart active in leave confirm")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_settings_center()), "settings", "top-bar Settings active in leave confirm")
	now[0] += 1000
	t.eq(screen.run_timer.elapsed_ms(), 300, "timer paused while confirm open")
	screen._notification(screen.NOTIFICATION_WM_GO_BACK_REQUEST)
	t.eq(screen.mode, UI.READY, "Android Back cancels forfeit confirm to READY")
	t.check(screen.run_timer.is_running(), "cancel resumes timer")
	now[0] += 200
	t.eq(screen.run_timer.elapsed_ms(), 500, "timer continues after cancel")
	# New top-bar Levels button uses the same leave-level confirm.
	screen._handle_pointer(screen.overlay_view._hud_levels_center())
	t.eq(screen.mode, UI.CONFIRM_FORFEIT, "Levels button opens leave-level confirm")
	screen._cancel_confirm()
	t.eq(screen.mode, UI.READY, "cancel returns READY after Levels confirm")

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
	t.eq(screen2.overlay_view.settings_auto_play, true, "default auto play on idle setting shown")
	t.eq(screen2.overlay_view.settings_theme, "system", "default theme setting shown")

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
	# Theme selector: System / Light / Dark buttons switch the live palette.
	for i in range(Palette.THEME_MODES.size()):
		var theme_id: String = Palette.THEME_MODES[i]
		t.eq(screen2.overlay_view.button_at(screen2.overlay_view._settings_theme_button_center(i)), "settings_theme_" + theme_id, "theme button %s hit" % theme_id)
	screen2._handle_pointer(screen2.overlay_view._settings_theme_button_center(1))
	t.eq(str(screen2.save_store.get_settings()["theme"]), "light", "light theme saved")
	t.eq(screen2.overlay_view.settings_theme, "light", "light theme selected")
	t.check(not Palette.is_dark(), "light palette applied")
	screen2._handle_pointer(screen2.overlay_view._settings_theme_button_center(2))
	t.eq(str(screen2.save_store.get_settings()["theme"]), "dark", "dark theme saved")
	t.eq(screen2.overlay_view.settings_theme, "dark", "dark theme selected")
	t.check(Palette.is_dark(), "dark palette applied")
	# Toggle sound + music icon buttons.
	screen2._handle_pointer(screen2.overlay_view._settings_sound_center())
	t.eq(screen2.overlay_view.settings_sound, false, "sound toggle off")
	t.eq(bool(screen2.save_store.get_settings()["sound"]), false, "sound setting saved")
	screen2._handle_pointer(screen2.overlay_view._settings_music_center())
	t.eq(screen2.overlay_view.settings_music, false, "music toggle off")
	t.eq(bool(screen2.save_store.get_settings()["music"]), false, "music setting saved")
	var about_center: Vector2 = screen2.overlay_view._hud_about_center()
	t.eq(screen2.overlay_view.button_at(about_center), "about", "level top-bar About hit")
	screen2._handle_pointer(about_center)
	t.eq(screen2.mode, UI.ABOUT, "level top-bar About page opens")
	t.eq(screen2.overlay_view.button_at(screen2.overlay_view._about_close_rect().get_center()), "about_close", "level About Close hit")
	screen2._handle_pointer(screen2.overlay_view._about_close_rect().get_center())
	t.eq(screen2.mode, UI.SETTINGS, "level About closes back to Settings")
	# License popover opens/closes via About buttons; backdrop closes it first.
	screen2._handle_pointer(about_center)
	t.eq(screen2.mode, UI.ABOUT, "About reopens from Settings")
	screen2._handle_pointer(screen2.overlay_view._about_license_rect().get_center())
	t.check(screen2.overlay_view.about_license_open, "licenses popover opens")
	screen2._handle_pointer(Vector2(4.0, screen2.size.y - 4.0))
	t.check(not screen2.overlay_view.about_license_open, "backdrop tap closes licenses popover")
	t.eq(screen2.mode, UI.ABOUT, "licenses close returns to About")
	screen2._handle_pointer(screen2.overlay_view._about_close_rect().get_center())
	t.eq(screen2.mode, UI.SETTINGS, "About closes back to Settings")
	screen2._handle_pointer(screen2.overlay_view._settings_auto_play_center())
	t.eq(screen2.overlay_view.settings_auto_play, false, "auto play on idle toggle off")
	t.eq(bool(screen2.save_store.get_settings()["autoPlay"]), false, "auto play on idle setting saved")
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
	t.eq(screen2.overlay_view.settings_auto_play, false, "reloaded settings auto play off")
	screen2._handle_pointer(screen2.overlay_view._settings_close_center())
	t.eq(screen2.mode, UI.MENU, "settings close returns MENU")
	await _free_screen(screen2, false)

	# Toggled settings persist across fresh reload.
	var screen3 = await _spawn_screen(clock, true, save_path)
	t.eq(screen3.overlay_view.settings_sound, false, "persisted sound setting reloaded")
	t.eq(screen3.overlay_view.settings_music, false, "persisted music setting reloaded")
	t.eq(screen3.overlay_view.settings_auto_play, false, "persisted auto play setting reloaded")
	t.eq(screen3.overlay_view.settings_theme, "dark", "persisted theme setting reloaded")
	await _free_screen(screen3, false)
	_cleanup_save_file(save_path)
	Palette.apply_theme("system")


func _test_fonts_and_assets() -> void:
	t.eq(Fonts.heading(), load("res://assets/fonts/comfortaa.ttf"), "Comfortaa heading font loads")
	t.eq(Fonts.body(), load("res://assets/fonts/ebgaramond.ttf"), "EB Garamond body font loads")
	t.eq(Fonts.body_italic(), load("res://assets/fonts/ebgaramond_italic.ttf"), "EB Garamond italic font loads")
	t.check(AssetArt.CRT_MONITOR != null and AssetArt.CRT_MONITOR.get_width() == 780, "CRT monitor asset loads")
	t.check(AssetArt.BUS_PLATFORMS != null and AssetArt.BUS_PLATFORMS.get_width() == 1262, "bus platforms asset loads")
	t.check(AssetArt.TERMINAL_INDOORS != null and AssetArt.TERMINAL_INDOORS.get_width() == 1239, "terminal indoors asset loads")
	t.eq(Palette.resolve_is_dark("system", true), true, "system follows dark phone setting")
	t.eq(Palette.resolve_is_dark("system", false), false, "system follows light phone setting")
	t.eq(Palette.resolve_is_dark("light", true), false, "explicit light overrides dark system")
	t.eq(Palette.resolve_is_dark("dark", false), true, "explicit dark overrides light system")


func _test_level_select_and_progression() -> void:
	var save_path: String = "user://operator_ui_m4_select_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	t.check(select_view != null, "app starts on level select screen")
	t.eq(select_view.vault_mode, false, "level select main mode")
	t.eq(select_view.card_count(), 25, "level select shows 25 campaign cards")
	t.eq(str(select_view.display_entry(0)["id"]), "level-0001", "first card is level-0001")
	t.eq(str(select_view.display_entry(1)["id"]), "level-0002", "second card is level-0002")
	t.check(app.progression.is_unlocked("level-0001"), "first level unlocked on select")
	t.check(not app.progression.is_unlocked("level-0002"), "second level locked initially")
	t.check(select_view.tier_entry_count() == 5, "Common category holds 5 levels")
	# Persistent top bar: Vault top-left, Levels, About, Settings; no demo icon.
	t.eq(select_view.button_at(select_view._header_vault_center()), "vault", "level select Vault top-left hit")
	t.eq(select_view.button_at(select_view._header_levels_center()), "levels", "level select Levels hit")
	t.eq(select_view.button_at(select_view._header_about_center()), "about", "level select About hit")
	t.eq(select_view.button_at(select_view._header_settings_center()), "settings", "level select Settings top-right hit")
	t.check(not select_view.has_method("_header_demo_center"), "no demo play icon in level select top bar")
	t.check(select_view._header_vault_center().x < select_view._header_levels_center().x and select_view._header_levels_center().x < select_view._header_settings_center().x, "level select top bar order Vault / Levels / Settings")
	# Settings is available from level select too.
	select_view._handle_pointer(select_view._header_settings_center())
	t.check(select_view.settings_open, "level select opens settings")
	t.check(select_view.settings_overlay != null and select_view.settings_overlay.visible, "level select settings overlay visible")
	t.eq(select_view.button_at(select_view.settings_overlay._settings_sound_center()), "settings_sound", "level select settings sound hit")
	select_view._handle_pointer(select_view.settings_overlay._settings_sound_center())
	t.eq(bool(app.save_store.get_settings().get("sound", true)), false, "level select sound toggle saved")
	select_view._handle_pointer(select_view.settings_overlay._settings_sound_center())
	t.eq(bool(app.save_store.get_settings().get("sound", true)), true, "level select sound toggle restored")
	select_view._handle_pointer(select_view.settings_overlay._settings_close_center())
	t.check(not select_view.settings_open, "level select settings closes")
	# About now has its own top-bar button and closes as a modal.
	select_view._handle_pointer(select_view._header_about_center())
	t.check(select_view.settings_open and select_view.settings_overlay.mode == UI.ABOUT, "level select About page opens")
	t.eq(select_view.button_at(select_view.settings_overlay._about_close_rect().get_center()), "about_close", "About page Close hit")
	select_view._handle_pointer(select_view.settings_overlay._about_close_rect().get_center())
	t.check(not select_view.settings_open, "About Close returns to explorer")
	# Locked card tap does nothing.
	select_view._handle_pointer(select_view.card_rect_for_index(1).get_center())
	await process_frame
	t.check(app.current_view == select_view, "locked card tap does not open level")
	# Tap first card opens level screen (after transition).
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await _wait_level_screen(app)
	t.check(app.current_view is Control and app.level_screen != null, "unlocked card opens level screen")
	t.eq(app.active_level_id, "level-0001", "active level id set")
	t.check(app.level_screen.level_path.ends_with("level-0001.json"), "active level path opened")
	t.eq(app.level_screen.mode, UI.READY, "opened level READY")
	t.check(app.level_screen.vault_available, "unsolved level vault button available")
	var level_screen = app.level_screen
	level_screen.instant_animations = true
	await _play_witness(level_screen)
	t.eq(level_screen.mode, UI.WON, "level-0001 wins")
	t.eq(level_screen.next_level_id, "level-0002", "Next Level set after clean win")
	t.check(level_screen.overlay_view.next_available, "win panel Next button available")
	t.check(not level_screen.vault_available, "solved level vault button disabled")
	var win_panel: Rect2 = level_screen.overlay_view._win_panel_rect()
	var next_center: Vector2 = level_screen.overlay_view._win_next_center(win_panel)
	t.eq(level_screen.overlay_view.button_at(next_center), "next", "win Next hit area")
	level_screen._handle_pointer(next_center)
	await _wait_level_screen(app)
	t.eq(app.active_level_id, "level-0002", "Next Level opens level-0002")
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
	t.eq(select2.card_count(), 25, "explorer still shows all 25 levels")
	t.check(app.progression.is_solved("level-0001"), "level-0001 remains solved after forfeit")
	t.check(app.progression.is_unlocked("level-0002"), "level-0002 unlocked after win")
	t.check(not app.progression.is_solved("level-0002"), "forfeited level-0002 not solved")
	t.check(app.progression.best_score("level-0001") > 0, "best score recorded for solved level")
	await _free_screen(app, true)
	_cleanup_save_file(save_path)


func _test_vault_flow() -> void:
	var save_path: String = "user://operator_ui_m4_vault_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	# Open level-0001 and Vault from READY.
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await _wait_level_screen(app)
	var screen = app.level_screen
	screen.instant_animations = true
	t.eq(app.active_level_id, "level-0001", "vault test opens level-0001")
	var vault_center: Vector2 = screen.overlay_view._hud_vault_center()
	t.eq(screen.overlay_view.button_at(vault_center), "vault", "READY HUD vault hit area")
	var legal_v: Array[String] = Core.legal_actions(screen.level, screen.state)
	await screen.request_dispatch(legal_v[0])
	t.check(screen.run_timer.is_started(), "timer running before vault")
	var mode_before_vault: String = screen.mode
	screen._handle_pointer(vault_center)
	t.eq(screen.mode, UI.CONFIRM_VAULT, "Vault tap opens forfeit warning")
	t.eq(screen.overlay_view.mode, UI.CONFIRM_VAULT, "Vault warning overlay shown")
	t.check(screen.overlay_view.VAULT_WARNING_TEXT.contains("forfeit"), "Vault warning explains forfeiture")
	t.check(screen.run_timer.is_paused(), "Vault warning pauses timer")
	var cv_layout: Dictionary = screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_vault_panel_rect())
	t.eq(screen.overlay_view.button_at(cv_layout["left_center"]), "cancel_vault", "Vault warning Cancel hit")
	t.eq(screen.overlay_view.button_at(cv_layout["right_center"]), "confirm_vault", "Vault warning Enter Vault hit")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_vault_center()), "vault", "top-bar Vault active in vault warning")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "top-bar Restart active in vault warning")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_settings_center()), "settings", "top-bar Settings active in vault warning")
	screen._handle_pointer(cv_layout["left_center"])
	t.eq(screen.mode, mode_before_vault, "Cancel Vault warning returns to prior mode")
	t.check(screen.run_timer.is_running(), "Cancel Vault warning resumes timer")
	# Top-left Vault opens the Vault screen (forfeits run, no vaulting).
	screen._handle_pointer(vault_center)
	screen._handle_pointer(screen.overlay_view._panel_button_layout(screen.overlay_view._confirm_vault_panel_rect())["right_center"])
	await process_frame
	t.check(app.current_view != null and app.active_level_id == "", "Vault icon exits active level")
	t.check(app.current_view.vault_mode, "top-left Vault opens vaulted levels screen")
	t.check(not app.progression.is_vaulted("level-0001"), "top-left Vault does not vault current level")
	t.check(not app.progression.is_solved("level-0001"), "top-left Vault does not solve level")
	t.eq(app.progression.vault_count(), 0, "Vault count stays 0 when browsing Vault")
	t.eq(app.current_view.card_count(), 0, "Vault screen empty before vaulting")
	app.current_view._handle_pointer(app.current_view._header_levels_center())
	await process_frame
	var select_back = app.current_view
	t.eq(select_back.vault_mode, false, "Levels returns to main select")
	t.eq(select_back.card_count(), 25, "explorer shows all levels")
	# Vault-door image on the level page sends the current level into Vault.
	app._open_level("level-0001")
	await _wait_level_screen(app)
	var door_screen = app.level_screen
	door_screen.instant_animations = true
	var queue_rect: Rect2 = door_screen.board_view.layout_metrics()["queue_rect"]
	var door_rect: Rect2 = door_screen.board_view.vault_door_rect()
	var door_center: Vector2 = door_rect.get_center()
	t.check(queue_rect.encloses(door_rect), "vault door sits in upper queue area")
	t.check(door_screen._vault_door_at(door_center), "vault door is an interactive hit target")
	t.check(not door_screen.board_view.frank_billboard_rect().intersects(door_rect), "vault door does not overlap Frank billboard")
	var legal_door: Array[String] = Core.legal_actions(door_screen.level, door_screen.state)
	await door_screen.request_dispatch(legal_door[0])
	t.check(door_screen.run_timer.is_started(), "timer running before vault-door tap")
	door_screen._handle_pointer(door_center)
	t.eq(door_screen.mode, UI.CONFIRM_VAULT, "vault-door tap opens forfeit warning")
	t.check(door_screen.run_timer.is_paused(), "vault-door warning pauses timer")
	var door_cv_layout: Dictionary = door_screen.overlay_view._panel_button_layout(door_screen.overlay_view._confirm_vault_panel_rect())
	door_screen._handle_pointer(door_cv_layout["left_center"])
	t.check(door_screen.run_timer.is_running(), "cancel vault-door warning resumes timer")
	door_screen._handle_pointer(door_center)
	door_screen._handle_pointer(door_screen.overlay_view._panel_button_layout(door_screen.overlay_view._confirm_vault_panel_rect())["right_center"])
	await _wait_level_screen(app)
	t.check(app.active_level_id == "level-0002", "vault door loads next level in board view")
	t.check(app.current_view != null and app.current_view == app.level_screen, "vault door does not open Vault screen")
	t.check(app.progression.is_vaulted("level-0001"), "vault door marks level vaulted")
	t.check(not app.progression.is_solved("level-0001"), "vault door does not solve level")
	t.eq(app.progression.vault_count(), 1, "vault count 1")
	t.eq(app.level_screen.overlay_view.vault_count, 1, "vault count bubble visible on next level")
	# Top-left Vault on READY/resolved opens Vault screen directly (no timer running).
	var next_screen = app.level_screen
	next_screen._handle_pointer(next_screen.overlay_view._hud_vault_center())
	await process_frame
	var vault_view = app.current_view
	t.eq(vault_view.vault_mode, true, "top-left Vault opens vaulted levels screen directly")
	t.eq(vault_view.card_count(), 1, "vault screen lists vaulted level")
	t.eq(str(vault_view.display_entry(0)["id"]), "level-0001", "vault card is level-0001")
	t.eq(vault_view.button_at(vault_view._header_vault_center()), "vault", "Vault screen Vault top-left hit")
	t.eq(vault_view.button_at(vault_view._header_levels_center()), "levels", "Vault screen Levels button hit")
	t.eq(vault_view.button_at(vault_view._header_settings_center()), "settings", "Vault screen Settings top-right hit")
	# Vault icon keeps the Vault (vaulted levels) open; Levels goes to level select.
	vault_view._handle_pointer(vault_view._header_vault_center())
	await process_frame
	t.eq(app.current_view.vault_mode, true, "Vault icon stays in vaulted levels screen")
	app.current_view._handle_pointer(app.current_view._header_levels_center())
	await process_frame
	var select2 = app.current_view
	t.eq(select2.vault_mode, false, "Levels button returns from Vault to level select")
	t.eq(select2.card_count(), 25, "explorer keeps vaulted level visible")
	var vaulted_card_index: int = -1
	var page_entries: Array = select2.current_page_entries()
	for i in range(page_entries.size()):
		if str(page_entries[i]["id"]) == "level-0001":
			vaulted_card_index = i
	t.check(vaulted_card_index >= 0, "vaulted level shown in explorer category")
	if vaulted_card_index >= 0:
		select2._handle_pointer(select2.card_rect_for_index(vaulted_card_index).get_center())
		await process_frame
		t.check(app.current_view == select2 and app.level_screen == null, "vaulted explorer card is not selectable")
	t.check(select2.button_at(select2._header_vault_center()) == "vault", "level select vault icon hit")
	t.eq(select2.button_at(select2._header_levels_center()), "levels", "level select Levels icon hit")
	select2._handle_pointer(select2._header_vault_center())
	await process_frame
	vault_view = app.current_view
	t.eq(vault_view.vault_mode, true, "Vault icon opens vaulted levels")
	vault_view._handle_pointer(vault_view.card_rect_for_index(0).get_center())
	await _wait_level_screen(app)
	t.eq(app.active_level_id, "level-0001", "vault card opens level")
	var screen2 = app.level_screen
	screen2.instant_animations = true
	t.check(screen2.vault_available, "vaulted unsolved level still can be vaulted/replayed")
	# Win from Vault: marks solved, removes from Vault, unlocks next.
	await _play_witness(screen2)
	t.eq(screen2.mode, UI.WON, "vault replay reaches win")
	t.check(app.progression.is_solved("level-0001"), "winning from vault solves level")
	t.check(not app.progression.is_vaulted("level-0001"), "winning from vault removes vault flag")
	t.eq(app.progression.vault_count(), 0, "vault count clears after solve")
	t.eq(screen2.next_level_id, "level-0002", "next level after vault solve")
	screen2._on_back_pressed()
	await process_frame
	t.check(app.current_view != null and app.active_level_id == "", "win back returns to level select")
	var select3 = app.current_view
	t.eq(select3.card_count(), 25, "solved vaulted level back in explorer")
	# Vault from fail overlay on a doomed branch.
	app._open_level("level-0023")
	await _wait_level_screen(app)
	var fail_screen = app.level_screen
	fail_screen.instant_animations = true
	t.check(fail_screen != null, "opened level-0023 for fail vault test")
	await fail_screen.request_dispatch("v4")
	t.eq(fail_screen.mode, UI.DOOMED_LOSS, "level-0023 losing move reaches early doom")
	var fail_door_center: Vector2 = fail_screen.board_view.vault_door_rect().get_center()
	t.check(fail_screen._vault_door_at(fail_door_center), "fail vault-door hit area")
	t.eq(fail_screen.overlay_view.button_at(fail_screen.overlay_view._hud_vault_center()), "vault", "fail top-bar vault active")
	fail_screen._handle_pointer(fail_door_center)
	await _wait_level_screen(app)
	t.eq(app.active_level_id, "level-0024", "vault from fail loads next level")
	t.check(app.current_view != null and app.current_view == app.level_screen, "fail vault does not open Vault screen")
	t.check(app.progression.is_vaulted("level-0023"), "fail-overlay vault sets vaulted")
	t.check(not app.progression.is_solved("level-0023"), "fail-overlay vault not solved")
	t.eq(app.progression.vault_count(), 1, "vaulted fail level counted")
	# Top-bar Vault remains active during RESOLVING/AUTO_FINISHING.
	app._open_level("level-0002")
	await _wait_level_screen(app)
	var lock_screen = app.level_screen
	lock_screen.instant_animations = true
	lock_screen.mode = UI.RESOLVING
	lock_screen.overlay_view.set_mode(UI.RESOLVING)
	t.eq(lock_screen.overlay_view.button_at(lock_screen.overlay_view._hud_vault_center()), "vault", "vault HUD active while RESOLVING")
	t.check(lock_screen._vault_door_at(lock_screen.board_view.vault_door_rect().get_center()), "vault door active while RESOLVING")
	lock_screen._handle_pointer(lock_screen.board_view.vault_door_rect().get_center())
	t.eq(lock_screen.mode, UI.CONFIRM_VAULT, "vault door during RESOLVING opens warning")
	lock_screen._handle_pointer(lock_screen.overlay_view._panel_button_layout(lock_screen.overlay_view._confirm_vault_panel_rect())["right_center"])
	await _wait_level_screen(app)
	t.eq(app.active_level_id, "level-0003", "vault during RESOLVING loads next level")
	t.check(app.current_view != null and app.current_view == app.level_screen, "vault during RESOLVING stays in board view")
	t.check(app.progression.is_vaulted("level-0002"), "vault during RESOLVING marks vaulted")
	app._open_level("level-0003")
	await _wait_level_screen(app)
	var auto_screen = app.level_screen
	auto_screen.instant_animations = true
	auto_screen.mode = UI.AUTO_FINISHING
	auto_screen.overlay_view.set_mode(UI.AUTO_FINISHING)
	t.eq(auto_screen.overlay_view.button_at(auto_screen.overlay_view._hud_vault_center()), "vault", "vault HUD active while AUTO_FINISHING")
	t.check(auto_screen._vault_door_at(auto_screen.board_view.vault_door_rect().get_center()), "vault door active while AUTO_FINISHING")
	auto_screen._handle_pointer(auto_screen.board_view.vault_door_rect().get_center())
	t.eq(auto_screen.mode, UI.CONFIRM_VAULT, "vault door during AUTO_FINISHING opens warning")
	auto_screen._handle_pointer(auto_screen.overlay_view._panel_button_layout(auto_screen.overlay_view._confirm_vault_panel_rect())["right_center"])
	await _wait_level_screen(app)
	t.eq(app.active_level_id, "level-0004", "vault during AUTO_FINISHING loads next level")
	t.check(app.current_view != null and app.current_view == app.level_screen, "vault during AUTO_FINISHING stays in board view")
	t.check(app.progression.is_vaulted("level-0003"), "vault during AUTO_FINISHING marks vaulted")
	# Solved levels cannot be vaulted; top-left Vault still opens Vault screen
	# directly because no timer is running.
	app._open_level("level-0001")
	await _wait_level_screen(app)
	var solved_screen = app.level_screen
	solved_screen.instant_animations = true
	t.check(not solved_screen.vault_available, "solved replay is not vaultable")
	t.eq(solved_screen.overlay_view.button_at(solved_screen.overlay_view._hud_vault_center()), "vault", "solved replay Vault control still actionable")
	t.check(not solved_screen._vault_door_at(solved_screen.board_view.vault_door_rect().get_center()), "solved replay hides vault door hit target")
	solved_screen._handle_pointer(solved_screen.overlay_view._hud_vault_center())
	await process_frame
	t.check(app.current_view != null and app.current_view.vault_mode, "solved replay Vault opens Vault screen directly")
	t.check(app.progression.is_solved("level-0001"), "solved level remains solved")
	t.check(not app.progression.is_vaulted("level-0001"), "solved level not marked vaulted")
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
	t.eq(select_view.card_count(), 25, "explorer keeps all vaulted levels visible")
	t.eq(select_view.button_at(select_view._header_vault_center()), "vault", "all-vaulted vault button accessible")
	select_view._handle_pointer(select_view.card_rect_for_index(0).get_center())
	await process_frame
	t.check(app.current_view == select_view and app.level_screen == null, "vaulted cards are not selectable")
	select_view._handle_pointer(select_view._header_vault_center())
	await process_frame
	t.eq(app.current_view.vault_mode, true, "all-vaulted opens Vault screen")
	t.eq(app.current_view.card_count(), 25, "Vault screen lists all vaulted levels")
	t.eq(app.current_view.button_at(app.current_view._header_vault_center()), "vault", "Vault top-left hit")
	app.current_view._notification(app.current_view.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	t.eq(app.current_view.vault_mode, false, "Android Back returns from Vault to main select")
	await _free_screen(app, true)
	_cleanup_save_file(save_path)


func _test_call_frank_and_scoring() -> void:
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var save_path: String = "user://operator_ui_m5_frank_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var screen = await _spawn_screen(clock, true, save_path)
	var level = screen.level
	var initial = Core.initial_state(level)
	var billboard: Rect2 = screen.board_view.frank_billboard_rect()
	var queue_rect: Rect2 = screen.board_view.layout_metrics()["queue_rect"]
	t.check(queue_rect.encloses(billboard), "Better Call Frank billboard sits in upper queue area")
	t.eq(screen.board_view.billboard_text, "Better Call Frank", "billboard shows localized Better Call Frank text")
	t.check(screen._frank_billboard_at(billboard.get_center()), "billboard is the Call Frank hit target")
	t.check(not screen.overlay_view.has_method("_hud_frank_center"), "no Call Frank button in top HUD")
	t.check(screen.audio_service != null, "audio service attached to level screen")
	# Call Frank on the initial READY state via the billboard: proven winning
	# move, no state/timer change.
	var key_before: String = Core.canonical_key(level, screen.state)
	screen._handle_pointer(billboard.get_center())
	var res1: Dictionary = screen.last_frank_call
	t.check(bool(res1.get("ok", false)), "Call Frank returns a winning move on initial winnable state")
	var hinted_id: String = str(res1.get("vehicle_id", ""))
	var proven: Dictionary = Solver.next_winning_action(level, initial)
	t.eq(hinted_id, str(proven.get("vehicle_id", "")), "Frank highlights the exact solver winning bus")
	t.eq(screen.hint_calls, 1, "successful Frank call increments hint count")
	t.check(screen.current_run_assisted, "successful Frank call marks run assisted")
	t.eq(Core.canonical_key(level, screen.state), key_before, "Frank call never mutates state")
	t.check(not screen.run_timer.is_started(), "Frank call never starts timer")
	t.check(screen.overlay_view.frank_visible, "angry Frank face/quip shown")
	t.check(screen.overlay_view.frank_quip != "", "Frank returns a localized quip")
	var first_quip: String = screen.overlay_view.frank_quip
	t.check(screen._vehicle_views[hinted_id].hint_active, "exact garage bus highlighted")
	var highlighted_count: int = 0
	for vid in screen._vehicle_views.keys():
		if screen._vehicle_views[vid].hint_active:
			highlighted_count += 1
	t.eq(highlighted_count, 1, "only one bus highlighted by Frank")
	# Repeat call increments count, rotates quip, still no state/timer change.
	var res2: Dictionary = screen.request_hint()
	t.check(bool(res2.get("ok", false)), "repeat Frank call still returns winning move")
	t.eq(screen.hint_calls, 2, "repeat Frank call increments hint count again")
	t.check(str(res2.get("quip", "")) != first_quip, "Frank quips rotate")
	t.eq(Core.canonical_key(level, screen.state), key_before, "repeat Frank call never mutates state")
	t.check(not screen.run_timer.is_started(), "repeat Frank call never starts timer")
	# Dispatching a move clears the highlight/quip, starts timer, and Frank does
	# not pause a running timer.
	await screen.request_dispatch(hinted_id)
	t.check(not screen._vehicle_views[hinted_id].hint_active, "dispatch clears Frank highlight")
	t.check(not screen.overlay_view.frank_visible, "dispatch hides Frank quip")
	now[0] += 100
	t.eq(screen.run_timer.elapsed_ms(), 100, "timer starts on legal dispatch")
	if screen.mode == UI.READY:
		var res3: Dictionary = screen.request_hint()
		t.check(bool(res3.get("ok", false)), "Frank call works on later READY state")
		t.eq(screen.hint_calls, 3, "later Frank call increments count")
		now[0] += 50
		t.check(screen.run_timer.is_running(), "Frank call does not pause hidden timer")
		t.eq(screen.run_timer.elapsed_ms(), 150, "timer keeps advancing during Frank quip")
		var next_vid: String = str(res3.get("vehicle_id", ""))
		await screen.request_dispatch(next_vid)
	# Finish the run via exact witness from the current state.
	var rest: Array[String] = Solver.witness(level, screen.state)
	for raw_vid in rest:
		if screen.mode != UI.READY:
			break
		now[0] += 100
		await screen.request_dispatch(str(raw_vid))
	t.eq(screen.mode, UI.WON, "hinted run reaches win")
	t.check(screen.score_breakdown.get("assisted", false), "win breakdown marks assisted")
	t.eq(int(screen.score_breakdown.get("scoreVersion", 0)), 2, "win breakdown uses scoreVersion 2")
	t.eq(int(screen.score_breakdown.get("baseScore", 0)), 2024, "ui-flow-level exact base score 2024")
	var clean_score: int = int(screen.score_breakdown.get("cleanScore", 0))
	var penalty: int = int(screen.score_breakdown.get("hintPenalty", 0))
	t.eq(penalty, int(floor(float(clean_score * 10) / 100.0)), "hint penalty is 10% of clean score (floored)")
	t.eq(int(screen.score_breakdown.get("finalScore", -1)), max(0, clean_score - 3 * penalty), "linear hint penalty final score")
	t.check(int(screen.score_breakdown.get("finalScore", 0)) <= clean_score, "hinted score never exceeds clean score")
	t.check(screen.current_run_assisted, "run remains assisted")
	t.eq(bool(screen.level_record.get("solved", false)), true, "hinted win marks solved")
	t.eq(bool(screen.level_record.get("solvedClean", false)), false, "hinted-only win not solvedClean")
	t.check(screen.level_record.get("bestCleanScore") == null, "hinted-only win leaves clean best empty")
	t.eq(int(screen.level_record.get("bestHintedScore", -1)), int(screen.score_breakdown.get("finalScore", 0)), "hinted best stored separately")
	t.eq(int(screen.overlay_view.result_breakdown.get("finalScore", -1)), int(screen.score_breakdown.get("finalScore", -1)), "overlay receives score breakdown")
	# Restart resets hint count; clean win stores clean best and ranks above hinted.
	screen._restart_level()
	await process_frame
	t.eq(screen.hint_calls, 0, "restart resets hint count")
	t.check(not screen.current_run_assisted, "restart resets assisted flag")
	now[0] = 0
	for vid2 in ["v0", "v1", "v2", "v4", "v5"]:
		now[0] += 100
		await screen.request_dispatch(vid2)
	t.eq(screen.mode, UI.WON, "clean run reaches win")
	t.check(not bool(screen.score_breakdown.get("assisted", true)), "clean run not assisted")
	t.eq(int(screen.score_breakdown.get("hintCalls", -1)), 0, "clean run zero hint calls")
	t.eq(int(screen.score_breakdown.get("finalScore", 0)), int(screen.score_breakdown.get("cleanScore", -1)), "clean final equals clean score")
	t.check(int(screen.score_breakdown.get("cleanScore", 0)) > int(screen.level_record.get("bestHintedScore", 0)), "clean score ranks above hinted score")
	t.eq(int(screen.level_record.get("bestScore", 0)), int(screen.score_breakdown.get("cleanScore", 0)), "headline best prefers clean score")
	t.eq(bool(screen.level_record.get("solvedClean", false)), true, "clean win sets solvedClean")
	# No-winning-move state: no highlight and no charge.
	var bad: RefCounted = null
	var st0 = Core.initial_state(level)
	var r0 = Core.apply_action(level, st0, "v0")
	var r1 = Core.apply_action(level, r0.state_after, "v3")
	t.eq(r1.outcome, GameState.OUTCOME_DOOMED_LOSS, "fixture doomed branch for Frank no-charge test")
	bad = r1.state_after
	screen._restart_level()
	await process_frame
	screen.mode = UI.READY
	screen._apply_state_to_view(bad)
	screen.mode = UI.READY
	screen.run_outcome = GameState.OUTCOME_ONGOING
	screen.overlay_view.set_mode(UI.READY)
	var charges_before: int = screen.hint_calls
	var res_bad: Dictionary = screen.request_hint()
	t.check(not bool(res_bad.get("ok", true)), "Frank returns no move on unwinnable state")
	t.eq(screen.hint_calls, charges_before, "Frank charges no hint when no winning move exists")
	t.check(not screen.current_run_assisted, "no-charge Frank call does not mark assisted")
	var any_highlight: bool = false
	for vid3 in screen._vehicle_views.keys():
		if screen._vehicle_views[vid3].hint_active:
			any_highlight = true
	t.check(not any_highlight, "no-charge Frank call highlights no bus")
	await _free_screen(screen, false)
	_cleanup_save_file(save_path)


func _test_top_bar_always_active() -> void:
	var now: Array = [0]
	var clock := func() -> int: return int(now[0])
	var screen = await _spawn_screen(clock, false)
	screen.animation_speed_scale = 1.0
	var level = screen.level
	screen.request_dispatch("v0")
	await process_frame
	t.eq(screen.mode, UI.RESOLVING, "top-bar test enters RESOLVING")
	var ov = screen.overlay_view
	t.check(not ov.has_method("_hud_back_center"), "back HUD button removed during cascade")
	t.eq(ov.button_at(ov._hud_restart_center()), "restart", "restart HUD active during cascade")
	t.eq(ov.button_at(ov._hud_settings_center()), "settings", "settings HUD active during cascade")
	t.eq(ov.button_at(ov._hud_vault_center()), "vault", "vault HUD active during cascade")
	t.eq(ov.button_at(ov._hud_levels_center()), "levels", "levels HUD active during cascade")
	# Settings opens and pauses the cascade, then resumes it on close.
	screen._handle_pointer(ov._hud_settings_center())
	t.eq(screen.mode, UI.SETTINGS, "settings opens from RESOLVING")
	t.check(screen._animations_paused, "settings pauses cascade animations")
	t.check(screen.run_timer.is_paused(), "settings pauses hidden timer during cascade")
	screen._handle_pointer(ov._settings_close_center())
	t.eq(screen.mode, UI.RESOLVING, "settings close resumes RESOLVING")
	t.check(not screen._animations_paused, "settings close resumes animations")
	t.check(screen.run_timer.is_running(), "settings close resumes timer")
	# Restart immediately aborts a long cascade and rebuilds the initial board.
	screen._handle_pointer(ov._hud_restart_center())
	await process_frame
	t.eq(screen.mode, UI.READY, "restart during cascade returns READY immediately")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "restart during cascade resets core state")
	t.check(not screen.run_timer.is_started(), "restart during cascade resets timer")
	t.check(not screen._dispatch_processing, "restart during cascade clears processing flag")
	t.check(screen._dispatch_queue.is_empty(), "restart during cascade clears tap queue")
	t.check(screen._departing_vehicles.is_empty(), "restart during cascade clears departures")
	_assert_visual_sync(screen, "restart during cascade")
	# AUTO_FINISHING HUD is active too; restart aborts it cleanly.
	screen.mode = UI.AUTO_FINISHING
	ov.set_mode(UI.AUTO_FINISHING)
	t.eq(ov.button_at(ov._hud_restart_center()), "restart", "restart HUD active during AUTO_FINISHING")
	t.eq(ov.button_at(ov._hud_settings_center()), "settings", "settings HUD active during AUTO_FINISHING")
	screen._handle_pointer(ov._hud_restart_center())
	await process_frame
	t.eq(screen.mode, UI.READY, "restart during AUTO_FINISHING returns READY")
	t.eq(Core.canonical_key(level, screen.state), Core.canonical_key(level, Core.initial_state(level)), "restart during AUTO_FINISHING resets core state")
	_assert_visual_sync(screen, "restart during auto-finishing")
	await _free_screen(screen)


func _test_audio_and_coverage() -> void:
	var screen = await _spawn_screen(Callable(), true)
	# CRT camera overlay/vehicle layer wiring and terminal lane.
	t.check(screen._garage_fx != null and screen._garage_fx.get_parent() == screen.board_view, "CRT scanline overlay above garage viewport")
	t.check(screen._garage_layer.clip_contents, "garage layer clipped to CRT viewport")
	# Android AudioTrack crash workaround: runtime WAV music is non-looping and
	# restarted on `finished` instead of using AudioStreamWAV loop_mode.
	screen.audio_service._ensure_music()
	t.eq(screen.audio_service._music_stream.loop_mode, AudioStreamWAV.LOOP_DISABLED, "music stream avoids runtime WAV loop mode")
	var screen_rect: Rect2 = screen.board_view.garage_screen_rect()
	t.check(screen._garage_layer.position.distance_to(screen_rect.position) < 0.01, "garage layer aligned to CRT screen")
	t.check(screen._garage_fx.size.distance_to(screen_rect.size) < 0.01, "CRT overlay sized to garage screen")
	var lane: Rect2 = screen.board_view.parking_lane_rect()
	t.check(lane.size.x > 100.0 and lane.size.y > 10.0, "terminal drive lane present")
	# Audio cues fire on rejection and obey sound setting; settings toggle audio service.
	await screen.request_dispatch("v3")
	t.eq(screen.audio_service.last_cue, "blocked", "blocked feedback plays audio cue")
	t.check(screen.audio_service.cues_played >= 1, "audio cue count increments")
	var settings_c: Vector2 = screen.overlay_view._hud_settings_center()
	screen._handle_pointer(settings_c)
	t.eq(screen.mode, UI.SETTINGS, "settings opens for audio test")
	screen._handle_pointer(screen.overlay_view._settings_sound_center())
	t.check(not screen.audio_service.sound_enabled, "sound toggle disables audio cues")
	t.eq(bool(screen.save_store.get_settings().get("sound", true)), false, "sound toggle saved")
	screen._handle_pointer(screen.overlay_view._settings_music_center())
	t.check(not screen.audio_service.music_enabled, "music toggle disables music")
	t.eq(bool(screen.save_store.get_settings().get("music", true)), false, "music toggle saved")
	screen._handle_pointer(screen.overlay_view._settings_close_center())
	t.eq(screen.mode, UI.READY, "settings closes after audio test")
	await _free_screen(screen)


func _test_parallel_triggers() -> void:
	# Boarding evaluation must wait until the dispatched bus has actually
	# arrived at its platform; boarding token flights run concurrently while
	# queue refills animate one tourist at a time.
	var screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 2.0
	var initial = Core.initial_state(screen.level)
	screen.request_dispatch("v0")
	t.eq(screen.mode, UI.RESOLVING, "parallel dispatch starts resolving")
	t.eq(screen.state.action_count, 1, "dispatch applies logically immediately")
	t.eq(str((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("location", "")), "transit", "dispatched bus is still travelling to platform")
	t.eq(screen._visual_waiting, initial.waiting_slots, "waiting row is not evaluated on tap before bus arrival")
	var tokens_now: int = 0
	for child in screen.board_view.get_children():
		if child is TouristToken:
			tokens_now += 1
	t.eq(tokens_now, 0, "no boarding token flights start before bus arrives")
	var frames: int = 0
	var tokens: int = 0
	while frames < 1200:
		tokens = 0
		for child in screen.board_view.get_children():
			if child is TouristToken:
				tokens += 1
		if tokens >= 2:
			break
		await process_frame
		frames += 1
	t.check(tokens >= 2, "boarding/refill token flights start after arrival (tokens=%d frames=%d)" % [tokens, frames])
	t.check(frames > 0, "boarding evaluation waited for arrival animation")
	t.eq(str((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("location", "")), "parking", "bus parked before boarding evaluation triggers")
	var expected_cache: Dictionary = Solver.new_cache()
	var exp0 = Core.apply_action(screen.level, initial, "v0", {"solver_cache": expected_cache})
	await _wait_ui_idle(screen, 1200)
	t.eq(screen._visual_waiting, exp0.state_after.waiting_slots, "waiting row updated after sequential refill animations settle")
	t.eq(screen.mode, UI.READY, "arrival-triggered evaluation settles back to READY")
	t.eq(Core.canonical_key(screen.level, screen.state), Core.canonical_key(screen.level, exp0.state_after), "parallel triggers match core action")
	_assert_visual_sync(screen, "parallel triggers final")
	await _free_screen(screen)

	# Taps during ongoing visual jobs still apply immediately without a queue.
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 4.0
	screen.request_dispatch("v0")
	screen.request_dispatch("v1")
	t.eq(screen.state.action_count, 2, "second tap applies immediately during active visual jobs")
	t.eq(screen.mode, UI.RESOLVING, "visual jobs remain parallel resolving")
	await _wait_ui_idle(screen, 1200)
	var exp_cache2: Dictionary = Solver.new_cache()
	var e0 = Core.apply_action(screen.level, Core.initial_state(screen.level), "v0", {"solver_cache": exp_cache2})
	var e1 = Core.apply_action(screen.level, e0.state_after, "v1", {"solver_cache": exp_cache2})
	t.eq(Core.canonical_key(screen.level, screen.state), Core.canonical_key(screen.level, e1.state_after), "parallel taps match core action sequence")
	_assert_visual_sync(screen, "parallel taps final")
	await _free_screen(screen)

	# Rapid full-witness tapping without waiting: repeated bay reuse must not
	# deadlock arrivals (queue head must ignore later queued arrivals), and all
	# arrival-triggered boarding/departures must still reach WON.
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 2.0
	var witness: Array = screen.level.solver_metadata.get("witness", [])
	for raw_vid in witness:
		screen.request_dispatch(str(raw_vid))
	t.check(screen.state.is_won(), "rapid full-witness taps apply all logical actions")
	var rapid_tokens: bool = false
	var rapid_frames: int = 0
	while rapid_frames < 1400 and screen.mode != UI.WON:
		for child2 in screen.board_view.get_children():
			if child2 is TouristToken:
				rapid_tokens = true
				break
		await process_frame
		rapid_frames += 1
	t.eq(screen.mode, UI.WON, "rapid multi-tap arrival/boarding workflow does not deadlock")
	t.check(rapid_tokens, "rapid multi-tap workflow plays boarding flights after arrivals")
	t.eq(screen._approach_wait_queue.size(), 0, "approach waiting queue drains")
	t.check(screen._preferred_bays.is_empty(), "approach bay preferences drain")
	_assert_visual_sync(screen, "rapid full-witness final")
	await _free_screen(screen)

	# Approaching buses get lane priority over waiting departures.
	screen = await _spawn_screen(Callable(), true)
	var lane_gen: int = screen._animation_generation
	screen._lane_owner_vid = ""
	screen._lane_arrival_queue = ["arrival_bus"]
	screen._lane_departure_queue = ["departure_bus"]
	var dep_done: Array = [false]
	var dep_job: Callable = func() -> void:
		await screen._wait_for_lane_departure("departure_bus", lane_gen)
		dep_done[0] = true
	dep_job.call()
	await process_frame
	t.check(not dep_done[0], "departure waits while an approach is queued")
	t.eq(screen._lane_owner_vid, "", "departure does not take the lane ahead of an approach")
	var arr_done: Array = [false]
	var arr_job: Callable = func() -> void:
		await screen._wait_for_lane_arrival("arrival_bus", lane_gen)
		arr_done[0] = true
	arr_job.call()
	await process_frame
	t.check(arr_done[0], "approaching bus gets lane priority over waiting departure")
	t.eq(screen._lane_owner_vid, "arrival_bus", "approach owns lane while departure waits")
	screen._release_lane("arrival_bus")
	await process_frame
	t.check(dep_done[0], "departure proceeds after approach clears the lane")
	await _free_screen(screen)

	# Prefer a currently vacant platform bay over waiting for an occupied bay:
	# core assigns bay 0, but bay 0 is visibly occupied and bay 1 is free.
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 4.0
	screen._visual_vehicle_state["v5"] = {"location": "parking", "bay": 0, "onboard": 0}
	screen.request_dispatch("v0")
	t.eq(str((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("location", "")), "transit", "dispatched bus starts transit")
	t.eq(int((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("bay", -1)), 1, "approaching bus uses a visually vacant bay instead of occupied core bay")
	t.eq(int(screen.state.parked[0].bay), 1, "parked record bay synced to visually chosen bay")
	await _wait_ui_idle(screen, 1200)
	t.eq(int((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("bay", -1)), 1, "bus parks at visually chosen vacant bay")
	var v0_vis: Dictionary = screen.board_view.parking_vehicle_visual(1, Vector2i(screen.level.vehicles[0].length, screen.level.vehicles[0].width))
	var v0_center: Vector2 = screen._parking_layer.position + screen._vehicle_views["v0"].position + screen._vehicle_views["v0"].pivot_offset
	t.check(v0_center.distance_to(v0_vis["center"]) < 0.05, "bus view centered on chosen vacant bay")
	await _free_screen(screen)

	# Re-evaluate waiting approaching buses on any vacancy: when all bays are
	# occupied, waiting buses get no fixed bay; the first in line takes the next
	# bay that becomes free (wherever it is), then the next waiting bus does too.
	screen = await _spawn_screen(Callable(), false)
	screen.animation_speed_scale = 4.0
	screen._visual_vehicle_state["v2"] = {"location": "parking", "bay": 0, "onboard": 0}
	screen._visual_vehicle_state["v3"] = {"location": "parking", "bay": 1, "onboard": 0}
	screen._visual_vehicle_state["v4"] = {"location": "parking", "bay": 2, "onboard": 0}
	screen._visual_vehicle_state["v5"] = {"location": "parking", "bay": 3, "onboard": 0}
	screen.request_dispatch("v0")
	screen.request_dispatch("v1")
	t.eq(int((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("bay", -1)), -1, "waiting approach bus has no locked bay when platforms full")
	t.eq(int((screen._visual_vehicle_state.get("v1", {}) as Dictionary).get("bay", -1)), -1, "second waiting bus has no locked bay")
	t.arr_eq(screen._approach_wait_queue, ["v0", "v1"], "approach waiting line is FIFO")
	screen._visual_vehicle_state["v4"] = {"location": "departed", "bay": -1, "onboard": 0}
	screen._assign_waiting_approaches()
	t.eq(int((screen._visual_vehicle_state.get("v0", {}) as Dictionary).get("bay", -1)), 2, "first approaching bus assigned newly vacant bay 2")
	t.eq(int(screen.state.parked[0].bay), 2, "first waiting bus parked bay synced")
	t.eq(int((screen._visual_vehicle_state.get("v1", {}) as Dictionary).get("bay", -1)), -1, "second bus still waits for next vacancy")
	t.arr_eq(screen._approach_wait_queue, ["v1"], "second bus stays first in line")
	screen._visual_vehicle_state["v2"] = {"location": "departed", "bay": -1, "onboard": 0}
	screen._assign_waiting_approaches()
	t.eq(int((screen._visual_vehicle_state.get("v1", {}) as Dictionary).get("bay", -1)), 0, "next vacancy assigned to next bus in line")
	t.eq(int(screen.state.parked[1].bay), 0, "second waiting bus parked bay synced")
	t.eq(screen._approach_wait_queue.size(), 0, "approach waiting line drains after assignments")
	screen._restart_level()
	await process_frame
	await _free_screen(screen)


func _test_continuous_boarding_and_road_clear() -> void:
	var screen = await _spawn_screen(Callable(), true)
	var level = screen.level
	# Reach the pre-auto-finish state instantly, then switch to animated playback.
	for vid in ["v0", "v1", "v2", "v4"]:
		await screen.request_dispatch(vid)
	t.eq(screen.mode, UI.READY, "continuous-boarding setup reaches READY")
	screen.instant_animations = false
	screen.animation_speed_scale = 1.5
	screen.request_dispatch("v5")
	t.eq(str((screen._visual_vehicle_state.get("v5", {}) as Dictionary).get("location", "")), "transit", "auto-finish dispatch starts in transit")
	t.check(screen._departing_vehicles.is_empty(), "no departure starts before dispatched bus arrives")
	var saw_departure: bool = false
	var saw_boarding_while_departing: bool = false
	var saw_visible_departing_bus: bool = false
	var max_departing: int = 0
	var max_arrivals: int = 0
	var first_tokens_frame: int = -1
	var first_departure_frame: int = -1
	var overlap_lane: bool = false
	var frames: int = 0
	while frames < 2200 and screen.mode != UI.WON:
		var has_tokens: bool = false
		for tchild in screen.board_view.get_children():
			if tchild is TouristToken:
				has_tokens = true
				break
		if has_tokens and first_tokens_frame < 0:
			first_tokens_frame = frames
		if not screen._departing_vehicles.is_empty():
			if first_departure_frame < 0:
				first_departure_frame = frames
			saw_departure = true
			max_departing = max(max_departing, screen._departing_vehicles.size())
			for vid2 in screen._departing_vehicles.keys():
				var dv: Control = screen._vehicle_views.get(vid2)
				if dv != null and dv.visible:
					saw_visible_departing_bus = true
			for child in screen.board_view.get_children():
				if child is TouristToken:
					saw_boarding_while_departing = true
		if not screen._departing_vehicles.is_empty() and screen._arrivals_in_flight > 0:
			overlap_lane = true
		max_arrivals = max(max_arrivals, screen._arrivals_in_flight)
		await process_frame
		frames += 1
	t.check(saw_departure, "departure animation runs asynchronously")
	t.check(saw_visible_departing_bus, "departing bus stays visible while driving off")
	t.check(saw_boarding_while_departing, "tourist boarding continues while a full bus drives off")
	t.check(max_departing >= 1 and max_departing <= 1, "at most one bus reverses out on the lane at a time (max=%d)" % max_departing)
	t.check(max_arrivals >= 1 and max_arrivals <= 1, "at most one bus approaches on the lane at a time (max=%d)" % max_arrivals)
	t.check(not overlap_lane, "departures never start overlapping an approaching bus")
	t.check(first_tokens_frame >= 0, "boarding evaluation starts after arrival")
	t.check(first_departure_frame > first_tokens_frame, "boarding happens before full bus departure starts (boards frame=%d depart frame=%d)" % [first_tokens_frame, first_departure_frame])
	await _wait_ui_idle(screen, 1200)
	t.eq(screen.mode, UI.WON, "continuous boarding auto-finish reaches WON")
	t.check(screen.state.is_won(), "continuous boarding final state won")
	t.check(screen._departing_vehicles.is_empty(), "all departures cleared before win panel")
	_assert_visual_sync(screen, "continuous boarding final")
	await _free_screen(screen)


func _test_auto_resolution_steady_state() -> void:
	# Idle steady-state trigger: reaching an auto-finish candidate while visuals
	# are active does NOT lock input; auto-resolution starts only after all
	# arrival/boarding/departure jobs have settled.
	var screen = await _spawn_screen(Callable(), true)
	for vid in ["v0", "v1", "v2", "v4"]:
		await screen.request_dispatch(vid)
	screen.instant_animations = false
	screen.animation_speed_scale = 4.0
	screen.request_dispatch("v5")
	t.check(Core.can_auto_finish(screen.level, screen.state), "v5 reaches logical auto-finish candidate")
	t.eq(screen.mode, UI.RESOLVING, "auto-finish candidate does not immediately lock input")
	t.eq(screen._pending_terminal_outcome, -1, "no terminal outcome pending while animations play")
	t.eq(screen.auto_resolution_count, 0, "auto-resolution not started while jobs active")
	var frames: int = 0
	while frames < 1400 and screen.mode != UI.WON:
		await process_frame
		frames += 1
	t.eq(screen.mode, UI.WON, "idle state triggers auto-resolution to WON")
	t.eq(screen.auto_resolution_count, 1, "auto-resolution started exactly once when idle")
	t.check(screen.state.is_won(), "auto-resolution final state won")
	_assert_visual_sync(screen, "idle auto-resolution final")
	await _free_screen(screen)

	# Player faster than animations: tapping the remaining bus during active
	# visuals dispatches it manually; auto-resolution is never triggered.
	screen = await _spawn_screen(Callable(), true)
	for vid in ["v0", "v1", "v2", "v4"]:
		await screen.request_dispatch(vid)
	screen.instant_animations = false
	screen.animation_speed_scale = 4.0
	screen.request_dispatch("v5")
	t.check(Core.can_auto_finish(screen.level, screen.state), "manual-play setup reaches logical auto-finish candidate")
	t.eq(screen.auto_resolution_count, 0, "auto-resolution waits for steady state")
	screen.request_dispatch("v3")
	t.check(screen.state.is_won(), "manual dispatch of remaining bus wins logically during animations")
	t.eq(screen.auto_resolution_count, 0, "manual play prevents auto-resolution")
	t.eq(screen.state.action_count, 6, "all six dispatches recorded manually")
	var manual_frames: int = 0
	while manual_frames < 1400 and screen.mode != UI.WON:
		await process_frame
		manual_frames += 1
	t.eq(screen.mode, UI.WON, "manual win resolves after animations settle")
	t.eq(screen.auto_resolution_count, 0, "auto-resolution never triggered when player finished manually")
	_assert_visual_sync(screen, "manual dispatch win final")
	await _free_screen(screen)


func _test_demo_mode() -> void:
	var save_path: String = "user://operator_ui_m5_demo_%d.json" % OS.get_process_id()
	_cleanup_save_file(save_path)
	var app = await _spawn_app(save_path)
	var select_view = app.current_view
	t.eq(select_view.idle_timeout_seconds, 15.0, "idle auto-play delay starts at 15 seconds")
	t.check(bool(app.save_store.get_settings().get("autoPlay", false)), "auto play on idle defaults on")
	t.check(not select_view.has_method("_header_demo_center"), "no demo icon anywhere on level select")
	# Idle 15 seconds -> solver demo starts automatically.
	select_view._process(14.9)
	t.check(app.current_view == select_view and app.level_screen == null, "no auto play before 15 seconds idle")
	select_view._process(0.2)
	var screen = app.level_screen
	t.check(screen != null and screen.demo_mode, "idle timeout opens solver auto-play mode")
	t.check(screen.overlay_view.demo_mode, "demo overlay marked demo mode")
	t.eq(app.active_level_id, "", "demo does not set active campaign level")
	screen.instant_animations = true
	screen.demo_loop = false
	await process_frame
	t.check(not screen.run_timer.is_started(), "demo does not start hidden run timer")
	var frames: int = 0
	while frames < 200 and screen.mode != UI.WON:
		await process_frame
		frames += 1
	t.eq(screen.mode, UI.WON, "demo auto-plays witness to win")
	t.check(frames < 200, "demo playback completes promptly")
	t.check(not bool(app.save_store.get_level("level-0001").get("solved", false)), "demo writes no solved progress")
	t.check(not FileAccess.file_exists(save_path) or app.save_store.get_level("level-0001").get("bestScore") == null, "demo writes no score")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_vault_center()), "vault", "demo keeps Vault top-left")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_levels_center()), "levels", "demo keeps Levels active")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_restart_center()), "restart", "demo keeps Restart top-centre")
	t.eq(screen.overlay_view.button_at(screen.overlay_view._hud_settings_center()), "settings", "demo keeps Settings top-right")
	screen._notification(screen.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	t.check(app.active_level_id == "" and app.current_view != null and app.current_view != screen, "Android Back exits demo to level select")
	# Activity resets idle timer; changing setting to off disables auto-play.
	var select_again = app.current_view
	select_again._process(14.0)
	select_again._handle_pointer(Vector2(2.0, 2.0))
	select_again._process(14.0)
	t.check(app.current_view == select_again and app.level_screen == null, "tap resets idle auto-play timer")
	select_again._handle_pointer(select_again._header_settings_center())
	t.check(select_again.settings_open, "level select settings open for auto-play toggle test")
	t.eq(select_again.button_at(select_again.settings_overlay._settings_auto_play_center()), "settings_auto_play", "auto play on idle toggle hit")
	select_again._handle_pointer(select_again.settings_overlay._settings_auto_play_center())
	t.eq(bool(app.save_store.get_settings().get("autoPlay", true)), false, "auto play on idle toggled off on level select")
	select_again._handle_pointer(select_again.settings_overlay._settings_close_center())
	select_again._process(15.1)
	t.check(app.current_view == select_again and app.level_screen == null, "auto play disabled prevents idle demo")
	select_again._handle_pointer(select_again._header_settings_center())
	select_again._handle_pointer(select_again.settings_overlay._settings_auto_play_center())
	select_again._handle_pointer(select_again.settings_overlay._settings_close_center())
	t.eq(bool(app.save_store.get_settings().get("autoPlay", false)), true, "auto play on idle toggled back on")
	select_again._process(15.1)
	var demo2 = app.level_screen
	t.check(demo2 != null and demo2.demo_mode, "demo restarts after idle once re-enabled")
	demo2.instant_animations = true
	demo2.demo_loop = true
	var wait_active: int = 0
	while wait_active < 20 and not demo2._auto_play_active:
		await process_frame
		wait_active += 1
	t.check(demo2._auto_play_active, "auto-play active on demo screen")
	# Board tap stops auto-play and converts the demo into a normal playable level.
	demo2._handle_pointer(Vector2(200.0, 400.0))
	t.check(not demo2._auto_play_active, "board tap stops auto-play")
	t.check(not demo2.demo_mode and not demo2.overlay_view.demo_mode, "board tap converts demo to playable level")
	t.check(app.level_screen == demo2 and app.current_view == demo2, "converted level stays open")
	t.eq(demo2.mode, UI.READY, "converted demo is ready for play")
	t.check(not demo2.run_timer.is_started(), "converted level starts with an idle run timer")
	# Returning via Levels and idling starts a fresh demo for icon tap tests.
	demo2._handle_pointer(demo2.overlay_view._hud_levels_center())
	await process_frame
	t.check(app.level_screen == null and app.current_view != null and not app.current_view.vault_mode, "Levels exits converted level to level select")
	app.current_view._process(15.1)
	var demo3 = app.level_screen
	t.check(demo3 != null and demo3.demo_mode, "fresh demo starts from level select idle")
	demo3.instant_animations = true
	demo3.demo_loop = true
	var wait_demo3: int = 0
	while wait_demo3 < 20 and not demo3._auto_play_active:
		await process_frame
		wait_demo3 += 1
	t.check(demo3._auto_play_active, "demo auto-play active for icon tap test")
	# Tap also stops auto-play but still executes the tapped icon.
	demo3._handle_pointer(demo3.overlay_view._hud_settings_center())
	t.check(not demo3._auto_play_active, "icon tap also switches off auto-play")
	t.eq(demo3.mode, UI.SETTINGS, "icon tap still opens Settings")
	t.check(app.level_screen == demo3 and demo3.demo_mode, "icon tap keeps demo open behind Settings")
	# Toggling Auto Play off/on in demo Settings resumes on idle after close.
	demo3._handle_pointer(demo3.overlay_view._settings_auto_play_center())
	t.eq(bool(app.save_store.get_settings().get("autoPlay", true)), false, "demo Settings toggles auto-play off")
	demo3._handle_pointer(demo3.overlay_view._settings_auto_play_center())
	t.eq(bool(app.save_store.get_settings().get("autoPlay", false)), true, "demo Settings toggles auto-play on")
	demo3._handle_pointer(demo3.overlay_view._settings_close_center())
	t.eq(demo3.mode, UI.READY, "demo Settings closes back to READY")
	t.check(not demo3._auto_play_active, "auto-play waits for idle after settings close")
	demo3._process(15.1)
	t.check(demo3._auto_play_active, "auto-play starts on idle after off/on toggle")
	# Top-bar Levels icon stops auto-play and opens level selector.
	demo3.demo_loop = false
	demo3._handle_pointer(demo3.overlay_view._hud_levels_center())
	await process_frame
	t.check(app.level_screen == null and app.current_view != null and not app.current_view.vault_mode, "Levels button exits auto-play to level select")
	app.current_view._process(15.1)
	var demo4 = app.level_screen
	t.check(demo4 != null and demo4.demo_mode, "demo starts for Vault/Levels navigation test")
	demo4.instant_animations = true
	demo4.demo_loop = false
	await process_frame
	demo4._handle_pointer(demo4.overlay_view._hud_vault_center())
	await process_frame
	t.check(app.current_view != null and app.current_view.vault_mode, "demo Vault button opens vaulted levels")
	t.eq(app.current_view.button_at(app.current_view._header_levels_center()), "levels", "Vault screen Levels hit after demo")
	app.current_view._handle_pointer(app.current_view._header_levels_center())
	await process_frame
	t.eq(app.current_view.vault_mode, false, "Levels button returns from Vault to level select after demo")
	# Idle auto-play is global across views but blocked while a run timer is active.
	app._show_vault()
	await process_frame
	var vault_idle_view = app.current_view
	t.check(vault_idle_view.vault_mode, "Vault screen open for global idle test")
	vault_idle_view._process(15.1)
	var demo_vault = app.level_screen
	t.check(demo_vault != null and demo_vault.demo_mode, "idle auto-play starts from Vault screen")
	demo_vault.instant_animations = true
	demo_vault.demo_loop = false
	await process_frame
	demo_vault._handle_pointer(demo_vault.overlay_view._hud_levels_center())
	await process_frame
	app._open_level("level-0001")
	await _wait_level_screen(app)
	var fresh_level_screen = app.level_screen
	await process_frame
	fresh_level_screen._process(14.9)
	t.check(app.level_screen == fresh_level_screen and not fresh_level_screen.demo_mode, "fresh level screen waits 15s before idle demo")
	fresh_level_screen._process(0.2)
	var demo_from_level = app.level_screen
	t.check(demo_from_level != null and demo_from_level != fresh_level_screen and demo_from_level.demo_mode, "idle auto-play starts from fresh level screen")
	demo_from_level.instant_animations = true
	demo_from_level.demo_loop = false
	await process_frame
	demo_from_level._handle_pointer(demo_from_level.overlay_view._hud_levels_center())
	await process_frame
	# A running level timer blocks idle auto-play.
	app._open_level("level-0001")
	await _wait_level_screen(app)
	var active_screen = app.level_screen
	await process_frame
	var witness_start: Array = active_screen.level.solver_metadata.get("witness", [])
	active_screen.request_dispatch(str(witness_start[0]))
	t.check(active_screen.run_timer.is_running(), "active run timer running for idle-block test")
	active_screen._process(15.1)
	t.check(app.level_screen == active_screen and not active_screen.demo_mode, "active run timer blocks idle auto-play")
	active_screen.instant_animations = true
	await _wait_ui_idle(active_screen, 1200)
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
