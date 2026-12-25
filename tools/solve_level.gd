extends SceneTree
## Headless exact solver / example runner.
## Usage: godot --headless --path . --script res://tools/solve_level.gd [-- level.json]

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const DEFAULT_LEVEL: String = "res://data/levels/proto-example.json"


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res["ok"]):
		printerr("vehicle type table error: " + str(types_res["errors"]))
		quit(1)
		return
	var capacities: Dictionary = types_res["capacities"]
	var level_path: String = DEFAULT_LEVEL
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() > 0:
		level_path = str(args[0])
		if not level_path.begins_with("res://") and not level_path.begins_with("/"):
			level_path = "res://" + level_path
	var parsed: Dictionary = LevelDef.from_file(level_path, capacities)
	if not bool(parsed["ok"]):
		printerr("level parse failed:")
		for err in parsed["errors"]:
			printerr("  - " + str(err))
		quit(1)
		return
	var level = parsed["level"]
	var initial = Rules.initial_state(level)
	var cache: Dictionary = Solver.new_cache()
	var started: int = Time.get_ticks_usec()
	var result = Solver.solve(level, initial, {"cache": cache, "solution_cap": 1000000})
	var elapsed_usec: int = Time.get_ticks_usec() - started
	var output: Dictionary = {
		"id": level.id,
		"rulesVersion": level.rules_version,
		"contentHash": level.content_hash(),
		"solver": result.to_solver_json(level),
		"nextWinningAction": result.next_winning_action,
		"elapsedMilliseconds": float(elapsed_usec) / 1000.0,
		"cacheEntries": {
			"winnable": (cache["winnable"] as Dictionary).size(),
			"winningAction": (cache["winning_action"] as Dictionary).size(),
		},
	}
	print(JSON.stringify(output, "  ", false))
	print("Solved %s: winnable=%s witness=%s solutionCount=%s capped=%s reachable=%s depth=%s time=%.3fms" % [
		level.id,
		str(result.winnable),
		str(result.witness),
		result.solution_count,
		str(result.solution_count_capped),
		str(result.metrics.get("reachableStates", -1)),
		str(result.metrics.get("maxSolutionDepth", -1)),
		float(elapsed_usec) / 1000.0,
	])
	quit(0 if result.winnable else 2)
