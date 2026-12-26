extends RefCounted
## Offline level-generation pipeline (Milestone 4): builds schema v2 level
## candidates from compact specs, generates oriented layouts, derives/validates
## geometry, rejects over-budget search spaces before full solving, and returns
## a solved candidate with exact proof/metrics ready to write.

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const ContentBounds = preload("res://src/core/content_bounds.gd")
const Validator = preload("res://src/core/validator.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")
const LayoutGenerator = preload("res://tools/layout_generator.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"

const TYPE_FOOTPRINTS: Dictionary = {
	"car": Vector2i(170, 75),
	"minibus": Vector2i(210, 85),
	"coaster": Vector2i(250, 95),
	"long_bus": Vector2i(290, 100),
	"double_decker": Vector2i(330, 110),
}

const STRUCTURAL_OPTS: Dictionary = {
	"check_solver": false,
	"verify_hash": false,
	"require_hash": false,
	"require_solver": false,
}

const TIER_DEFAULTS: Dictionary = {
	"common": {"waitingSlots": [10, 14], "parkingBays": 4},
	"uncommon": {"waitingSlots": [12, 18], "parkingBays": 4},
	"rare": {"waitingSlots": [16, 22], "parkingBays": 5},
	"epic": {"waitingSlots": [20, 26], "parkingBays": 5},
	"legendary": {"waitingSlots": [24, 30], "parkingBays": 6},
}


static func load_capacities() -> Dictionary:
	var res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(res.get("ok", false)):
		return {}
	return res["capacities"]


static func _next(rng: Array) -> int:
	rng[0] = (int(rng[0]) * 48271) % 2147483647
	if int(rng[0]) == 0:
		rng[0] = 1
	return int(rng[0])


static func _resolve_waiting_slots(value: Variant, seed: int) -> int:
	## `value` is either an integer or an inclusive [min, max] range. Ranges are
	## sampled deterministically from the candidate seed so regeneration and
	## PHP seed attempts are reproducible.
	if typeof(value) == TYPE_ARRAY:
		var bounds: Array = value
		if bounds.is_empty():
			return 0
		var lo: int = int(bounds[0])
		var hi: int = int(bounds[1]) if bounds.size() > 1 else lo
		if hi < lo:
			var swap: int = lo
			lo = hi
			hi = swap
		if hi == lo:
			return lo
		var rng: Array = [seed % 2147483647]
		if int(rng[0]) <= 0:
			rng[0] = 1
		return lo + (_next(rng) % (hi - lo + 1))
	if typeof(value) == TYPE_DICTIONARY:
		var dict: Dictionary = value
		var lo2: int = int(dict.get("min", dict.get("minWaitingSlots", 0)))
		var hi2: int = int(dict.get("max", dict.get("maxWaitingSlots", lo2)))
		return _resolve_waiting_slots([lo2, hi2], seed)
	return int(value)


static func _tourist_sequence(color_counts: Dictionary, colors: Array, strategy: String, seed: int) -> Array[String]:
	var out: Array[String] = []
	var counts: Dictionary = color_counts.duplicate()
	if strategy == "blocks":
		var start: int = seed % max(1, colors.size())
		for k in range(colors.size()):
			var c: String = str(colors[(start + k) % colors.size()])
			var n: int = int(counts.get(c, 0))
			for i in range(n):
				out.append(c)
		return out
	if strategy == "round_robin":
		var start_idx: int = seed % max(1, colors.size())
		var remaining: bool = true
		while remaining:
			remaining = false
			for k2 in range(colors.size()):
				var c2: String = str(colors[(start_idx + k2) % colors.size()])
				var left: int = int(counts.get(c2, 0))
				if left > 0:
					out.append(c2)
					counts[c2] = left - 1
					remaining = true
		return out
	# Default: deterministic shuffled multiset.
	for c3 in colors:
		var n2: int = int(counts.get(str(c3), 0))
		for j in range(n2):
			out.append(str(c3))
	var rng: Array = [seed % 2147483647]
	if int(rng[0]) <= 0:
		rng[0] = 1
	for i in range(out.size() - 1, 0, -1):
		var j2: int = _next(rng) % (i + 1)
		var tmp: String = out[i]
		out[i] = out[j2]
		out[j2] = tmp
	return out


static func _split_queues(sequence: Array[String], queue_count: int, split_mode: String) -> Array:
	var q_count: int = max(1, min(queue_count, max(1, sequence.size())))
	var queues: Array = []
	for q in range(q_count):
		queues.append([])
	if split_mode == "interleave":
		for i in range(sequence.size()):
			(queues[i % q_count] as Array).append(sequence[i])
	else:
		var base: int = sequence.size() / q_count
		var extra: int = sequence.size() % q_count
		var pos: int = 0
		for q2 in range(q_count):
			var take: int = base + (1 if q2 < extra else 0)
			for j in range(take):
				(queues[q2] as Array).append(sequence[pos])
				pos += 1
	# Keep all queues non-empty as required by the level format.
	for q3 in range(q_count):
		if (queues[q3] as Array).is_empty():
			for other in range(q_count):
				if (queues[other] as Array).size() > 1:
					(queues[q3] as Array).append((queues[other] as Array).pop_back())
					break
	return queues


static func build_template_data(spec: Dictionary, caps: Dictionary, seed: int) -> Dictionary:
	var colors: Array = spec.get("colors", ["red", "blue"])
	var colors_json: Array = []
	for c in colors:
		colors_json.append(str(c))
	var vehicle_specs: Array = spec.get("vehicles", [])
	var vehicles_json: Array = []
	var color_counts: Dictionary = {}
	for i in range(vehicle_specs.size()):
		var vs: Dictionary = vehicle_specs[i]
		var type_id: String = str(vs.get("type", "car"))
		if not caps.has(type_id):
			return {"ok": false, "reason": "unknown_vehicle_type:" + type_id}
		var capacity: int = int(caps[type_id])
		var color: String = str(vs.get("color", colors_json[0] if not colors_json.is_empty() else "red"))
		var footprint: Vector2i = TYPE_FOOTPRINTS.get(type_id, Vector2i(170, 75))
		var length: int = int(vs.get("length", footprint.x))
		var width: int = int(vs.get("width", footprint.y))
		vehicles_json.append({
			"id": str(vs.get("id", "v%d" % i)),
			"type": type_id,
			"color": color,
			"capacity": capacity,
			"exitPaths": [],
			"pose": {"x": 0, "y": 0, "angle": 0, "length": length, "width": width},
		})
		color_counts[color] = int(color_counts.get(color, 0)) + capacity

	# Ensure every declared color is used on both sides before layout work.
	for c2 in colors_json:
		if int(color_counts.get(str(c2), 0)) <= 0:
			return {"ok": false, "reason": "unused_color:" + str(c2)}
	for c3 in color_counts.keys():
		if not colors_json.has(c3):
			return {"ok": false, "reason": "undeclared_color:" + str(c3)}

	var feed_cfg: Dictionary = spec.get("feed", {})
	var strategy: String = str(feed_cfg.get("strategy", "shuffled"))
	var queue_count: int = int(feed_cfg.get("queues", 2 if colors_json.size() > 1 else 1))
	var split_mode: String = str(feed_cfg.get("split", "chunks"))
	var sequence: Array[String] = _tourist_sequence(color_counts, colors_json, strategy, seed + int(feed_cfg.get("seed_offset", 0)))
	var queues: Array = _split_queues(sequence, queue_count, split_mode)
	var pattern: Array = []
	if feed_cfg.has("pattern"):
		for p in feed_cfg["pattern"]:
			pattern.append(int(p))
	else:
		for q in range(queues.size()):
			pattern.append(q)

	var tier: String = str(spec.get("tier", "uncommon"))
	var defaults: Dictionary = TIER_DEFAULTS.get(tier, {"waitingSlots": [10, 14], "parkingBays": 4})
	var waiting_slots: int = _resolve_waiting_slots(spec.get("waitingSlots", defaults["waitingSlots"]), seed)
	var parking_bays: int = int(spec.get("parkingBays", defaults["parkingBays"]))
	var garage_cfg: Dictionary = spec.get("garage", {})
	var gw: int = int(garage_cfg.get("width", 1000))
	var gh: int = int(garage_cfg.get("height", 700))
	return {
		"ok": true,
		"data": {
			"schemaVersion": 2,
			"rulesVersion": 2,
			"id": str(spec.get("id", "generated-level")),
			"title": str(spec.get("title", spec.get("id", "Generated Level"))),
			"tier": tier,
			"colors": colors_json,
			"garage": {"width": gw, "height": gh},
			"feed": {"pattern": pattern, "queues": queues},
			"waitingSlots": waiting_slots,
			"parkingBays": parking_bays,
			"vehicles": vehicles_json,
		},
	}


static func count_reachable_capped(level: LevelDef, initial: RefCounted, max_states: int) -> Dictionary:
	var seen: Dictionary = {}
	var queue: Array = [initial]
	seen[Rules.canonical_key(level, initial)] = true
	var head: int = 0
	while head < queue.size():
		var current = queue[head]
		head += 1
		for idx in Rules.legal_vehicle_indices_structural(level, current):
			var child = Rules.dispatch_fast(level, current, idx)
			if child == null:
				continue
			var key: String = Rules.canonical_key(level, child)
			if seen.has(key):
				continue
			seen[key] = true
			queue.append(child)
			if queue.size() > max_states:
				return {"ok": false, "reason": "over_budget", "reachable": queue.size(), "max": max_states}
	return {"ok": true, "reason": "", "reachable": queue.size(), "max": max_states}


static func evaluate_target(metrics: Dictionary, solution_count: String, stream: Dictionary, target: Dictionary) -> Dictionary:
	## Returns {ok, reason}. Supported target keys:
	## minReachableStates, maxReachableStates, minLosingStates, minTrapStates,
	## minForcedStates, minWinningFirstMoves, maxWinningFirstMoves,
	## minSolutions, maxSolutions, minWinningStates, maxAutoFinishStates.
	var errors: Array[String] = []
	var checks: Array = [
		["reachableStates", "minReachableStates", ">="],
		["reachableStates", "maxReachableStates", "<="],
		["losingStates", "minLosingStates", ">="],
		["losingStates", "maxLosingStates", "<="],
		["trapStates", "minTrapStates", ">="],
		["trapStates", "maxTrapStates", "<="],
		["forcedStates", "minForcedStates", ">="],
		["forcedStates", "maxForcedStates", "<="],
		["decisionStates", "minDecisionStates", ">="],
		["decisionStates", "maxDecisionStates", "<="],
		["winningFirstMoves", "minWinningFirstMoves", ">="],
		["winningFirstMoves", "maxWinningFirstMoves", "<="],
		["winningStates", "minWinningStates", ">="],
		["winningStates", "maxWinningStates", "<="],
		["autoFinishStates", "minAutoFinishStates", ">="],
		["autoFinishStates", "maxAutoFinishStates", "<="],
	]
	for check in checks:
		var metric_key: String = str(check[0])
		var target_key: String = str(check[1])
		if not target.has(target_key):
			continue
		var actual: int = int(metrics.get(metric_key, 0))
		var expected: int = int(target[target_key])
		if str(check[2]) == ">=" and actual < expected:
			errors.append("%s=%d < %s=%d" % [metric_key, actual, target_key, expected])
		elif str(check[2]) == "<=" and actual > expected:
			errors.append("%s=%d > %s=%d" % [metric_key, actual, target_key, expected])
	if stream.get("solutionCountCapped", false):
		if target.has("maxSolutions"):
			errors.append("solutionCount capped above maxSolutions")
	else:
		var count_int: int = int(solution_count)
		if target.has("minSolutions") and count_int < int(target["minSolutions"]):
			errors.append("solutionCount=%d < minSolutions=%d" % [count_int, int(target["minSolutions"])])
		if target.has("maxSolutions") and count_int > int(target["maxSolutions"]):
			errors.append("solutionCount=%d > maxSolutions=%d" % [count_int, int(target["maxSolutions"])])
	return {"ok": errors.is_empty(), "reason": "; ".join(errors)}


static func _max_independent_set(mask: int, adjacency: Array, memo: Dictionary) -> int:
	if mask == 0:
		return 0
	if memo.has(mask):
		return int(memo[mask])
	# Pick a low bit vertex (simple deterministic branching).
	var v: int = 0
	while v < adjacency.size() and (mask & (1 << v)) == 0:
		v += 1
	if v >= adjacency.size():
		memo[mask] = 0
		return 0
	var without_v: int = mask & ~(1 << v)
	var skip_branch: int = _max_independent_set(without_v, adjacency, memo)
	var take_branch: int = 1 + _max_independent_set(without_v & ~int(adjacency[v]), adjacency, memo)
	var result: int = max(skip_branch, take_branch)
	memo[mask] = result
	return result


static func layout_quality(level: LevelDef) -> Dictionary:
	## Geometry/readability/auto-finish-delay descriptors derived from poses
	## and blocker lists. `minDispatchesBeforeAllUnblocked` is N minus the
	## maximum independent set of the underlying blocker graph: a lower bound
	## on how many dispatches are needed before the garage can be all-unblocked
	## (and therefore before auto-finish could possibly trigger).
	var n: int = level.vehicles.size()
	var angle_set: Dictionary = {}
	var non_cardinal: int = 0
	var initial_unblocked: int = 0
	var max_blockers: int = 0
	var adjacency: Array = []
	adjacency.resize(n)
	for i in range(n):
		adjacency[i] = 0
	for i2 in range(n):
		var v = level.vehicles[i2]
		angle_set[v.pose_angle] = true
		if v.pose_angle % 90 != 0:
			non_cardinal += 1
		var blockers: Array = v.exit_paths
		max_blockers = max(max_blockers, blockers.size())
		if blockers.is_empty():
			initial_unblocked += 1
		for raw_bid in blockers:
			var bidx: int = level.vehicle_index(str(raw_bid))
			if bidx >= 0 and bidx < n:
				adjacency[i2] |= 1 << bidx
				adjacency[bidx] |= 1 << i2
	var memo: Dictionary = {}
	var mis_size: int = _max_independent_set((1 << n) - 1, adjacency, memo)
	var depth_memo: Dictionary = {}
	var max_depth: int = 0
	for i3 in range(n):
		max_depth = max(max_depth, _blocker_depth(level, i3, depth_memo))
	return {
		"distinctAngles": angle_set.size(),
		"nonCardinalAngles": non_cardinal,
		"initialUnblocked": initial_unblocked,
		"blockedVehicles": n - initial_unblocked,
		"maxBlockers": max_blockers,
		"maxBlockerDepth": max_depth,
		"minDispatchesBeforeAllUnblocked": n - mis_size,
	}


static func _blocker_depth(level: LevelDef, vehicle_index: int, memo: Dictionary) -> int:
	if memo.has(vehicle_index):
		return int(memo[vehicle_index])
	var v = level.vehicles[vehicle_index]
	if v.exit_paths.is_empty():
		memo[vehicle_index] = 0
		return 0
	var best: int = 0
	for raw_bid in v.exit_paths:
		var idx: int = level.vehicle_index(str(raw_bid))
		if idx >= 0:
			best = max(best, 1 + _blocker_depth(level, idx, memo))
	memo[vehicle_index] = best
	return best


static func evaluate_layout_target(quality: Dictionary, target: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var checks: Array = [
		["minDistinctAngles", "distinctAngles", ">="],
		["maxDistinctAngles", "distinctAngles", "<="],
		["minNonCardinalAngles", "nonCardinalAngles", ">="],
		["maxInitialUnblocked", "initialUnblocked", "<="],
		["minInitialUnblocked", "initialUnblocked", ">="],
		["minBlockedVehicles", "blockedVehicles", ">="],
		["minMaxBlockerDepth", "maxBlockerDepth", ">="],
		["minMaxBlockers", "maxBlockers", ">="],
		["minDispatchesBeforeAllUnblocked", "minDispatchesBeforeAllUnblocked", ">="],
	]
	for check in checks:
		var target_key: String = str(check[0])
		if not target.has(target_key):
			continue
		var actual: int = int(quality.get(str(check[1]), 0))
		var expected: int = int(target[target_key])
		if str(check[2]) == ">=" and actual < expected:
			errors.append("%s=%d < %s=%d" % [str(check[1]), actual, target_key, expected])
		elif str(check[2]) == "<=" and actual > expected:
			errors.append("%s=%d > %s=%d" % [str(check[1]), actual, target_key, expected])
	return {"ok": errors.is_empty(), "reason": "; ".join(errors)}

static func evaluate_candidate(data: Dictionary, caps: Dictionary, options: Dictionary = {}) -> Dictionary:
	var parsed: Dictionary = LevelDef.from_dict(data, caps)
	if not bool(parsed.get("ok", false)):
		return {"ok": false, "reason": "parse:" + str(parsed.get("errors", []))}
	var level: LevelDef = parsed["level"]
	var structural: Dictionary = Validator.validate_dict(data, caps, STRUCTURAL_OPTS)
	if not bool(structural.get("ok", false)):
		return {"ok": false, "reason": "structural:" + str(structural.get("errors", []))}
	var initial = Rules.initial_state(level)
	if Rules.can_auto_finish(level, initial):
		return {"ok": false, "reason": "initial_auto_finish"}
	var quality: Dictionary = layout_quality(level)
	var target: Dictionary = options.get("target", {})
	var layout_target_res: Dictionary = evaluate_layout_target(quality, target)
	if not bool(layout_target_res.get("ok", false)):
		return {"ok": false, "reason": "layout_target:" + str(layout_target_res.get("reason", "")), "layout_quality": quality}
	var tier_max: int = ContentBounds.max_reachable_states(level.tier)
	var budget: int = int(options.get("max_reachable_states", tier_max))
	var quick: Dictionary = count_reachable_capped(level, initial, budget)
	if not bool(quick.get("ok", false)):
		return {"ok": false, "reason": str(quick.get("reason", "over_budget")), "reachable": int(quick.get("reachable", -1))}
	var solver_cap: int = int(options.get("solution_cap", 1000000))
	var started: int = Time.get_ticks_usec()
	var result = Solver.solve(level, initial, {"solution_cap": solver_cap})
	var elapsed_usec: int = Time.get_ticks_usec() - started
	if not result.winnable:
		return {"ok": false, "reason": "unwinnable"}
	if bool(result.solution_count_capped) and options.has("max_solutions"):
		return {"ok": false, "reason": "solution_count_capped"}
	var target_res: Dictionary = evaluate_target(result.metrics, result.solution_count, result.to_solver_json(level), target)
	if not bool(target_res.get("ok", false)):
		return {"ok": false, "reason": "target:" + str(target_res.get("reason", ""))}
	return {
		"ok": true,
		"reason": "",
		"data": data,
		"level": level,
		"solver": result,
		"metrics": result.metrics,
		"layout_quality": quality,
		"reachable": int(result.metrics.get("reachableStates", quick.get("reachable", 0))),
		"elapsed_usec": elapsed_usec,
	}


static func generate_candidate(spec: Dictionary, options: Dictionary = {}) -> Dictionary:
	## Tries deterministic seeds for a spec until one passes structural checks,
	## tier budget, exact solving and difficulty target filters.
	var caps_raw: Variant = options.get("capacities", null)
	var caps: Dictionary = {}
	if caps_raw != null:
		caps = caps_raw
	else:
		caps = load_capacities()
	if caps.is_empty():
		return {"ok": false, "reason": "capacities_unavailable"}
	var seed_start: int = int(options.get("seed_start", spec.get("seed", 1)))
	var max_seeds: int = int(options.get("max_seeds", spec.get("max_seeds", 40)))
	var rejections: Dictionary = {}
	var layout_opts: Dictionary = spec.get("layout", {})
	if not layout_opts.has("max_attempts"):
		layout_opts = layout_opts.duplicate(true)
		layout_opts["max_attempts"] = int(options.get("layout_max_attempts", 80))
	if not layout_opts.has("placement_attempts"):
		layout_opts = layout_opts.duplicate(true)
		layout_opts["placement_attempts"] = int(options.get("layout_placement_attempts", 120))
	if not layout_opts.has("require_some_blocked"):
		layout_opts = layout_opts.duplicate(true)
		layout_opts["require_some_blocked"] = true
	for offset in range(max_seeds):
		var seed: int = seed_start + offset
		var template_res: Dictionary = build_template_data(spec, caps, seed)
		if not bool(template_res.get("ok", false)):
			return {"ok": false, "reason": "template:" + str(template_res.get("reason", ""))}
		var template: Dictionary = template_res["data"]
		var layout_res: Dictionary = LayoutGenerator.generate_for_level_data(template, seed, layout_opts)
		if not bool(layout_res.get("ok", false)):
			var lr: String = "layout:" + str(layout_res.get("reason", "failed"))
			rejections[lr] = int(rejections.get(lr, 0)) + 1
			continue
		var eval_opts: Dictionary = options.duplicate()
		var merged_target: Dictionary = {}
		if spec.has("target") and typeof(spec["target"]) == TYPE_DICTIONARY:
			for k in (spec["target"] as Dictionary).keys():
				merged_target[k] = spec["target"][k]
		if options.has("target") and typeof(options["target"]) == TYPE_DICTIONARY:
			for k2 in (options["target"] as Dictionary).keys():
				merged_target[k2] = options["target"][k2]
		eval_opts["target"] = merged_target
		var cand: Dictionary = evaluate_candidate(layout_res["data"], caps, eval_opts)
		if bool(cand.get("ok", false)):
			cand["seed"] = seed
			cand["rejections"] = rejections
			cand["layout_attempts"] = int(layout_res.get("attempts", 0))
			return cand
		var reason: String = str(cand.get("reason", "rejected"))
		var short_reason: String = reason.split(":")[0] if reason.find("target:") != 0 else reason
		rejections[short_reason] = int(rejections.get(short_reason, 0)) + 1
	return {"ok": false, "reason": "no_candidate", "rejections": rejections}


static func write_level_file(candidate: Dictionary, path: String) -> bool:
	var data: Dictionary = (candidate["data"] as Dictionary).duplicate(true)
	var level: LevelDef = candidate["level"]
	var solver = candidate["solver"]
	data["contentHash"] = level.content_hash()
	data["solver"] = solver.to_solver_json(level)
	var text: String = JSON.stringify(data, "  ", false) + "\n"
	var f: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(text)
	f.close()
	return true
