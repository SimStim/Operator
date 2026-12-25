extends RefCounted
## Level validator: structural/geometry/corridor/peeling/initial-auto-finish
## checks plus optional content hash, witness replay and exact solver
## recomputation. Pure deterministic; returns structured errors/warnings.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Solver = preload("res://src/core/solver.gd")
const ContentBounds = preload("res://src/core/content_bounds.gd")


static func validate_file(path: String, vehicle_type_capacities: Dictionary = {}, options: Dictionary = {}) -> Dictionary:
	var parsed: Dictionary = LevelDef.from_file(path, vehicle_type_capacities)
	if not bool(parsed["ok"]):
		return {"ok": false, "errors": parsed["errors"], "warnings": [], "level": null}
	var result: Dictionary = validate_level(parsed["level"], options)
	result["path"] = path
	return result


static func validate_dict(data: Dictionary, vehicle_type_capacities: Dictionary = {}, options: Dictionary = {}) -> Dictionary:
	var parsed: Dictionary = LevelDef.from_dict(data, vehicle_type_capacities)
	if not bool(parsed["ok"]):
		return {"ok": false, "errors": parsed["errors"], "warnings": [], "level": null}
	return validate_level(parsed["level"], options)


static func validate_level(level: LevelDef, options: Dictionary = {}) -> Dictionary:
	var errors: Array[String] = []
	var warnings: Array[String] = []
	var check_solver: bool = bool(options.get("check_solver", true))
	var require_solver: bool = bool(options.get("require_solver", check_solver))
	var verify_hash: bool = bool(options.get("verify_hash", true))
	var require_hash: bool = bool(options.get("require_hash", verify_hash))
	var enforce_content_bounds: bool = bool(options.get("enforce_content_bounds", true))
	var solution_cap: int = int(options.get("solution_cap", 1000000))

	# --- Setup-count and colour checks ---
	var tourist_counts: Dictionary = {}
	for q in level.queues:
		if q.is_empty():
			errors.append("feed queues must be non-empty")
	var feed_counts: Dictionary = {}
	for color in level.feed_stream:
		feed_counts[color] = int(feed_counts.get(color, 0)) + 1
		tourist_counts[color] = int(tourist_counts.get(color, 0)) + 1

	# Verify every source queue was consumed exactly once.
	if level.feed_sources.size() != level.feed_stream.size():
		errors.append("feed stream source tracking length mismatch")
	var queue_lengths: Array[int] = []
	var total_from_queues: int = 0
	for q2 in level.queues:
		queue_lengths.append(q2.size())
		total_from_queues += q2.size()
	if total_from_queues != level.feed_stream.size():
		errors.append("feed stream length %d does not equal total tourists %d" % [level.feed_stream.size(), total_from_queues])
	var source_counts: Dictionary = {}
	for raw_src in level.feed_sources:
		var src: int = int(raw_src)
		source_counts[src] = int(source_counts.get(src, 0)) + 1
	for qi in range(queue_lengths.size()):
		if int(source_counts.get(qi, 0)) != queue_lengths[qi]:
			errors.append("feed stream did not consume every tourist of queue %d exactly once" % qi)

	var total_tourists: int = level.feed_stream.size()
	if level.waiting_slots_count > total_tourists:
		errors.append("waitingSlots %d exceeds total tourists %d" % [level.waiting_slots_count, total_tourists])
	if enforce_content_bounds:
		for bound_error in ContentBounds.validate_level(level):
			errors.append(bound_error)

	var seats_by_color: Dictionary = {}
	var total_seats: int = 0
	for v in level.vehicles:
		if v.capacity <= 0:
			errors.append("vehicle '%s' capacity must be a positive integer" % v.id)
		if not level.color_to_index.has(v.color):
			errors.append("vehicle '%s' color '%s' is not listed in level.colors" % [v.id, v.color])
		total_seats += v.capacity
		seats_by_color[v.color] = int(seats_by_color.get(v.color, 0)) + v.capacity
	if total_seats != total_tourists:
		errors.append("sum of vehicle capacities %d does not equal total tourists %d" % [total_seats, total_tourists])

	var used_colors: Dictionary = {}
	for color2 in level.colors:
		used_colors[color2] = true
		var tourist_count: int = int(feed_counts.get(color2, 0))
		var seat_count: int = int(seats_by_color.get(color2, 0))
		if tourist_count == 0 and seat_count == 0:
			errors.append("color '%s' is listed but used by neither tourists nor vehicles" % color2)
		elif tourist_count == 0:
			errors.append("color '%s' has vehicles but no tourists" % color2)
		elif seat_count == 0:
			errors.append("color '%s' has tourists but no vehicles" % color2)
		elif tourist_count != seat_count:
			errors.append("color '%s' vehicle capacity %d does not equal tourist count %d" % [color2, seat_count, tourist_count])
	for color3 in feed_counts.keys():
		if not level.color_to_index.has(color3):
			errors.append("tourist color '%s' is not listed in level.colors" % color3)
	for color4 in seats_by_color.keys():
		if not level.color_to_index.has(color4):
			errors.append("vehicle color '%s' is not listed in level.colors" % color4)

	# --- Geometry, exitPaths and peeling ---
	var geometry_errors: Array[String] = Geometry.validate_layout_and_corridors(level)
	for ge in geometry_errors:
		errors.append(ge)
	var peel_result: Dictionary = Geometry.peel(level)
	if not bool(peel_result["ok"]):
		var remaining_ids: Array[String] = []
		for ridx in peel_result["remaining_indices"]:
			remaining_ids.append(level.vehicles[ridx].id)
		errors.append("peeling invariant violated: remaining vehicles after peeling: " + ", ".join(remaining_ids))
	elif level.vehicles.is_empty():
		errors.append("level must contain at least one vehicle")

	# --- Initial state must not be auto-finish and must be valid ---
	var initial: GameState = Rules.initial_state(level)
	if Rules.can_auto_finish(level, initial):
		errors.append("initial state satisfies the auto-finish condition (levels must require at least one player decision)")

	# --- Hash and solver proof checks (only when structural setup is valid) ---
	if errors.is_empty():
		if verify_hash:
			var computed_hash: String = level.content_hash()
			if level.content_hash_stored == "":
				if require_hash:
					errors.append("missing contentHash (expected %s)" % computed_hash)
			elif level.content_hash_stored != computed_hash:
				errors.append("contentHash mismatch: stored %s, computed %s" % [level.content_hash_stored, computed_hash])
		if check_solver:
			if level.solver_metadata.is_empty():
				if require_solver:
					errors.append("missing solver metadata (offline proof required)")
			else:
				_validate_solver_metadata(level, initial, solution_cap, enforce_content_bounds, errors, warnings)

	return {
		"ok": errors.is_empty(),
		"errors": errors,
		"warnings": warnings,
		"level": level,
		"content_hash": level.content_hash(),
	}


static func _validate_solver_metadata(level: LevelDef, initial: GameState, solution_cap: int, enforce_budget: bool, errors: Array[String], warnings: Array[String]) -> void:
	var meta: Dictionary = level.solver_metadata
	if not meta.has("solvedWithRulesVersion") or typeof(meta["solvedWithRulesVersion"]) != TYPE_INT:
		errors.append("solver.solvedWithRulesVersion must be an integer")
	elif int(meta["solvedWithRulesVersion"]) != level.rules_version:
		errors.append(
			"solver.solvedWithRulesVersion %d does not match rulesVersion %d"
			% [int(meta["solvedWithRulesVersion"]), level.rules_version]
		)

	# Witness replay through the runtime rules, with auto-finish disabled.
	if not meta.has("witness") or typeof(meta["witness"]) != TYPE_ARRAY:
		errors.append("solver.witness must be an array of vehicle IDs")
	else:
		var replay_state: GameState = initial
		var witness_ok: bool = true
		var raw_witness: Array = meta["witness"]
		for step in range(raw_witness.size()):
			var raw_id: Variant = raw_witness[step]
			if typeof(raw_id) != TYPE_STRING:
				errors.append("solver.witness[%d] must be a string" % step)
				witness_ok = false
				break
			var action_id: String = str(raw_id)
			var res = Core.apply_action(level, replay_state, action_id, {"auto_finish": false, "early_doom": false})
			if not res.ok:
				errors.append("solver.witness rejected at step %d ('%s'): %s" % [step, action_id, res.reason])
				witness_ok = false
				break
			replay_state = res.state_after
		if witness_ok:
			if not replay_state.is_won() or replay_state.outcome != GameState.OUTCOME_WIN:
				errors.append(
					"solver.witness did not end in WIN (outcome %s, garage_mask %d, parked %d)"
					% [GameState.outcome_name(replay_state.outcome), replay_state.garage_mask, replay_state.parked.size()]
				)
			elif raw_witness.size() != level.vehicles.size():
				errors.append("solver.witness length %d does not equal vehicle count %d" % [raw_witness.size(), level.vehicles.size()])

	if not meta.has("winnable") or typeof(meta["winnable"]) != TYPE_BOOL:
		errors.append("solver.winnable must be a boolean")
	elif not bool(meta["winnable"]):
		errors.append("solver.winnable must be true for a shipped level")

	var fresh = Solver.solve(level, initial, {"solution_cap": solution_cap})
	if not fresh.winnable:
		errors.append("level is not winnable under rulesVersion %d" % level.rules_version)
	if enforce_budget:
		var reachable: int = int(fresh.metrics.get("reachableStates", 0))
		var max_reachable: int = ContentBounds.max_reachable_states(level.tier)
		if reachable > max_reachable:
			errors.append(
				"reachableStates %d exceeds %s-tier solver budget %d (over-budget level rejected)"
				% [reachable, level.tier, max_reachable]
			)

	if meta.has("winnable") and bool(meta["winnable"]) != fresh.winnable:
		errors.append("solver.winnable stored %s differs from solver result %s" % [str(meta["winnable"]), str(fresh.winnable)])

	if not meta.has("solutionCount") or typeof(meta["solutionCount"]) != TYPE_STRING:
		errors.append("solver.solutionCount must be a decimal string")
	elif str(meta["solutionCount"]) != fresh.solution_count:
		errors.append("solver.solutionCount stored %s differs from recomputed %s" % [str(meta["solutionCount"]), fresh.solution_count])
	if not meta.has("solutionCountCapped") or typeof(meta["solutionCountCapped"]) != TYPE_BOOL:
		errors.append("solver.solutionCountCapped must be a boolean")
	elif bool(meta["solutionCountCapped"]) != fresh.solution_count_capped:
		errors.append(
			"solver.solutionCountCapped stored %s differs from recomputed %s"
			% [str(meta["solutionCountCapped"]), str(fresh.solution_count_capped)]
		)

	if not meta.has("metrics") or typeof(meta["metrics"]) != TYPE_DICTIONARY:
		errors.append("solver.metrics must be an object")
	else:
		var stored_metrics: Dictionary = meta["metrics"]
		for metric_key in fresh.metrics.keys():
			if not stored_metrics.has(metric_key):
				errors.append("solver.metrics missing '%s' (recomputed %s)" % [metric_key, str(fresh.metrics[metric_key])])
				continue
			var stored_value: Variant = stored_metrics[metric_key]
			var fresh_value: Variant = fresh.metrics[metric_key]
			if typeof(stored_value) != typeof(fresh_value) or stored_value != fresh_value:
				errors.append(
					"solver.metrics.%s stored %s differs from recomputed %s"
					% [metric_key, str(stored_value), str(fresh_value)]
				)
		if level.tier != "tutorial":
			var losing_states: int = int(stored_metrics.get("losingStates", 0))
			if losing_states <= 0:
				warnings.append("non-tutorial level has losingStates == 0")
