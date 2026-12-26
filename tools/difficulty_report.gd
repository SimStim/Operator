extends SceneTree
## Difficulty/content report generator (Milestone 4).
## Usage: godot --headless --path . --script res://tools/difficulty_report.gd
## Prints Markdown tables from verified level proofs + fresh solve timings.

const LevelCatalog = preload("res://src/app/level_catalog.gd")
const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")
const ContentBounds = preload("res://src/core/content_bounds.gd")
const LevelPipeline = preload("res://tools/level_pipeline.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"


func _initialize() -> void:
	var catalog = LevelCatalog.new()
	if not catalog.ok:
		printerr("catalog failed: " + str(catalog.errors))
		quit(1)
		return
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	var caps: Dictionary = types_res.get("capacities", {})
	var lines: Array[String] = []
	lines.append("# Milestone 5 — Level difficulty report")
	lines.append("")
	lines.append("Active pack: `%s` (priority-selected); levels verified by exact solver (rulesVersion 2)." % catalog.pack_id)
	lines.append("")
	lines.append("| # | id | tier | vehicles | colours | W | P | queues/pattern | angles | initial unblocked | depth | earliest all-unblocked | solutions | reachable | winning/losing first | forced | trap | losing | cold solve ms |")
	lines.append("| ---: | --- | --- | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: | ---: | ---: | --- | ---: | ---: | ---: | ---: |")
	var tier_stats: Dictionary = {}
	for i in range(catalog.count()):
		var entry: Dictionary = catalog.level_entry_at(i)
		var path: String = str(entry["path"])
		var parsed: Dictionary = LevelDef.from_file(path, caps)
		if not bool(parsed.get("ok", false)):
			printerr("parse failed: " + path)
			continue
		var level = parsed["level"]
		var initial = Rules.initial_state(level)
		var t0: int = Time.get_ticks_usec()
		var solve = Solver.solve(level, initial, {"solution_cap": 1000000})
		var cold_ms: float = float(Time.get_ticks_usec() - t0) / 1000.0
		var m: Dictionary = solve.metrics
		var pattern_text: String = "%d/%s" % [level.queues.size(), str(level.pattern)]
		var lq: Dictionary = LevelPipeline.layout_quality(level)
		lines.append("| %d | `%s` | %s | %d | %d | %d | %d | %s | %d | %d | %d | %d | %s | %d | %d/%d | %d | %d | %d | %.2f |" % [
			i + 1, level.id, level.tier, level.vehicles.size(), level.colors.size(),
			level.waiting_slots_count, level.parking_bays, pattern_text,
			int(lq.get("distinctAngles", 0)), int(lq.get("initialUnblocked", 0)),
			int(lq.get("maxBlockerDepth", 0)), int(lq.get("minDispatchesBeforeAllUnblocked", 0)),
			solve.solution_count, int(m.get("reachableStates", 0)),
			int(m.get("winningFirstMoves", 0)), int(m.get("losingFirstMoves", 0)),
			int(m.get("forcedStates", 0)), int(m.get("trapStates", 0)),
			int(m.get("losingStates", 0)), cold_ms,
		])
		var stats: Dictionary = tier_stats.get(level.tier, {
			"count": 0, "vehicles_sum": 0, "reach_sum": 0, "reach_max": 0,
			"solutions_sum": 0, "solutions_min": 999999999, "solutions_max": 0,
			"forced_sum": 0, "trap_sum": 0, "budget": ContentBounds.max_reachable_states(level.tier),
		})
		stats["count"] = int(stats["count"]) + 1
		stats["vehicles_sum"] = int(stats["vehicles_sum"]) + level.vehicles.size()
		stats["reach_sum"] = int(stats["reach_sum"]) + int(m.get("reachableStates", 0))
		stats["reach_max"] = max(int(stats["reach_max"]), int(m.get("reachableStates", 0)))
		stats["solutions_sum"] = int(stats["solutions_sum"]) + int(solve.solution_count)
		stats["solutions_min"] = min(int(stats["solutions_min"]), int(solve.solution_count))
		stats["solutions_max"] = max(int(stats["solutions_max"]), int(solve.solution_count))
		stats["forced_sum"] = int(stats["forced_sum"]) + int(m.get("forcedStates", 0))
		stats["trap_sum"] = int(stats["trap_sum"]) + int(m.get("trapStates", 0))
		tier_stats[level.tier] = stats
	lines.append("")
	lines.append("## Tier summary")
	lines.append("")
	lines.append("| tier | levels | avg vehicles | avg/max reachable | reachable budget | solution range | avg forced | avg trap |")
	lines.append("| --- | ---: | ---: | --- | ---: | --- | ---: | ---: |")
	for tier in ["common", "uncommon", "rare", "epic", "legendary"]:
		if not tier_stats.has(tier):
			continue
		var st: Dictionary = tier_stats[tier]
		var n: int = int(st["count"])
		lines.append("| %s | %d | %.1f | %.0f / %d | %d | %d–%d | %.1f | %.1f |" % [
			tier, n, float(st["vehicles_sum"]) / float(n),
			float(st["reach_sum"]) / float(n), int(st["reach_max"]), int(st["budget"]),
			int(st["solutions_min"]), int(st["solutions_max"]),
			float(st["forced_sum"]) / float(n), float(st["trap_sum"]) / float(n),
		])
	lines.append("")
	lines.append("_Note: solution counts can inflate on repeated colour/vehicle choices; use reachable states, forced/trap counts, winning/losing first moves, layout metrics and playtest readability together._")
	print("\n".join(lines))
	quit(0)
