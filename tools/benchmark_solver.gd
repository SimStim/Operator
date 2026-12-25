extends SceneTree
## Headless solver / early-doom latency benchmark (Milestone 3).
## Usage: godot --headless --path . --script res://tools/benchmark_solver.gd [-- level.json ...]

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Core = preload("res://src/core/core.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const DEFAULT_LEVELS: Array[String] = [
	"res://data/levels/proto-example.json",
	"res://data/levels/prototype-01.json",
]


func _load_level(path: String, caps: Dictionary) -> RefCounted:
	var parsed: Dictionary = LevelDef.from_file(path, caps)
	if not bool(parsed.get("ok", false)):
		printerr("parse failed: " + path + " " + str(parsed.get("errors", [])))
		return null
	return parsed["level"]


func _time_solve(level: RefCounted, cache: Dictionary) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var res = Solver.solve(level, null, {"cache": cache, "solution_cap": 1000000})
	var usec: int = Time.get_ticks_usec() - t0
	return {"usec": usec, "result": res}


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res.get("ok", false)):
		printerr("vehicle types error: " + str(types_res.get("errors", [])))
		quit(1)
		return
	var caps: Dictionary = types_res["capacities"]
	var paths: Array[String] = []
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		for p in DEFAULT_LEVELS:
			paths.append(p)
	else:
		for raw in args:
			var p2: String = str(raw)
			if not p2.begins_with("res://") and not p2.begins_with("/"):
				p2 = "res://" + p2
			paths.append(p2)

	var report: Dictionary = {"levels": [], "measuredAt": Time.get_datetime_string_from_system(true) + "Z"}
	for path in paths:
		var level = _load_level(path, caps)
		if level == null:
			continue
		var initial = Rules.initial_state(level)
		var cold_cache: Dictionary = Solver.new_cache()
		var cold: Dictionary = _time_solve(level, cold_cache)
		var warm: Dictionary = _time_solve(level, cold_cache)
		var cold_is_winnable: Dictionary = _measure_is_winnable(level, initial)
		var action_cold: Dictionary = {}
		var action_shared: Dictionary = {}
		var shared_cache: Dictionary = Solver.new_cache()
		for vid in Core.legal_actions(level, initial):
			var fresh: Dictionary = Solver.new_cache()
			var t0: int = Time.get_ticks_usec()
			Core.apply_action(level, initial, vid, {"solver_cache": fresh})
			var fresh_usec: int = Time.get_ticks_usec() - t0
			var t1: int = Time.get_ticks_usec()
			Core.apply_action(level, initial, vid, {"solver_cache": shared_cache})
			var shared_usec: int = Time.get_ticks_usec() - t1
			action_cold[vid] = fresh_usec
			action_shared[vid] = shared_usec
		var warm_next: Dictionary = _measure_next_action(level, initial, cold_cache)
		var cold_next: Dictionary = _measure_next_action(level, initial)
		report["levels"].append({
			"id": level.id,
			"rulesVersion": level.rules_version,
			"vehicles": level.vehicles.size(),
			"reachableStates": int(cold["result"].metrics.get("reachableStates", 0)),
			"coldSolveMs": snappedf(float(cold["usec"]) / 1000.0, 0.001),
			"warmSolveMs": snappedf(float(warm["usec"]) / 1000.0, 0.001),
			"coldIsWinnableMs": snappedf(float(cold_is_winnable["usec"]) / 1000.0, 0.001),
			"earlyDoomActionColdMs": _ms_map(action_cold),
			"earlyDoomActionSharedCacheMs": _ms_map(action_shared),
			"nextActionColdMs": snappedf(float(cold_next["usec"]) / 1000.0, 0.001),
			"nextActionWarmMs": snappedf(float(warm_next["usec"]) / 1000.0, 0.001),
			"nextActionVehicleId": str(warm_next["vehicle_id"]),
			"cacheEntries": {
				"winnable": (cold_cache["winnable"] as Dictionary).size(),
				"winningAction": (cold_cache["winning_action"] as Dictionary).size(),
			},
		})
	print(JSON.stringify(report, "  ", false))
	quit(0)


func _measure_is_winnable(level: RefCounted, state: RefCounted) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var w: bool = Solver.is_winnable(level, state, Solver.new_cache())
	return {"usec": Time.get_ticks_usec() - t0, "winnable": w}


func _measure_next_action(level: RefCounted, state: RefCounted, cache: Variant = null) -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var res: Dictionary = Solver.next_winning_action(level, state, cache)
	return {"usec": Time.get_ticks_usec() - t0, "vehicle_id": str(res.get("vehicle_id", ""))}


func _ms_map(raw: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for k in raw.keys():
		out[str(k)] = snappedf(float(int(raw[k])) / 1000.0, 0.001)
	return out
