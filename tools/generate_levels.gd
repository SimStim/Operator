extends SceneTree
## Offline campaign level generator/verifier (Milestone 4).
## Usage:
##   godot --headless --path . --script res://tools/generate_levels.gd -- [--specs tools/campaign_specs.json] [--write] [--only id] [--max-seeds N]
##
## Reads compact specs, generates oriented poses + feed + vehicles, rejects
## structural/over-budget/unwinnable/off-target candidates, solves exact proof
## and optionally writes validated level JSON files. Existing shipped level
## files are immutable; use a new id to replace content.

const LevelPipeline = preload("res://tools/level_pipeline.gd")

const DEFAULT_SPECS: String = "res://tools/campaign_specs.json"
const OUT_DIR: String = "res://data/levels"


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var specs_path: String = DEFAULT_SPECS
	var out_dir: String = OUT_DIR
	var write_files: bool = false
	var only_id: String = ""
	var max_seeds_override: int = -1
	var i: int = 0
	while i < args.size():
		var arg: String = str(args[i])
		if arg == "--specs" and i + 1 < args.size():
			specs_path = str(args[i + 1]); i += 2; continue
		if arg == "--out-dir" and i + 1 < args.size():
			out_dir = str(args[i + 1]); i += 2; continue
		if arg == "--only" and i + 1 < args.size():
			only_id = str(args[i + 1]); i += 2; continue
		if arg == "--max-seeds" and i + 1 < args.size():
			max_seeds_override = int(args[i + 1]); i += 2; continue
		if arg == "--write":
			write_files = true; i += 1; continue
		i += 1

	if not FileAccess.file_exists(specs_path):
		printerr("specs file not found: " + specs_path)
		quit(1)
		return
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(specs_path)) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		printerr("failed to parse specs: " + specs_path)
		quit(1)
		return
	var specs: Array = (parser.data as Dictionary).get("levels", [])
	var caps: Dictionary = LevelPipeline.load_capacities()
	if caps.is_empty():
		printerr("vehicle type table failed to load")
		quit(1)
		return

	var failures: int = 0
	var written: int = 0
	var report: Array = []
	for raw_spec in specs:
		var spec: Dictionary = raw_spec
		if only_id != "" and str(spec.get("id", "")) != only_id:
			continue
		var opts: Dictionary = {"capacities": caps}
		if max_seeds_override > 0:
			opts["max_seeds"] = max_seeds_override
		var t0: int = Time.get_ticks_msec()
		var res: Dictionary = LevelPipeline.generate_candidate(spec, opts)
		var dt: int = Time.get_ticks_msec() - t0
		if not bool(res.get("ok", false)):
			failures += 1
			print("FAIL %-14s %5d ms  reason=%s rejections=%s" % [
				str(spec.get("id", "?")), dt, str(res.get("reason", "")), str(res.get("rejections", {})),
			])
			continue
		var m: Dictionary = res["metrics"]
		var solver = res["solver"]
		var lq: Dictionary = res.get("layout_quality", {})
		var summary: Dictionary = {
			"id": str(spec["id"]),
			"angles": int(lq.get("distinctAngles", 0)),
			"initialUnblocked": int(lq.get("initialUnblocked", 0)),
			"maxBlockerDepth": int(lq.get("maxBlockerDepth", 0)),
			"minDispatchesBeforeAllUnblocked": int(lq.get("minDispatchesBeforeAllUnblocked", 0)),
			"tier": str(spec.get("tier", "")),
			"seed": int(res["seed"]),
			"vehicles": int(res["level"].vehicles.size()),
			"reachableStates": int(m.get("reachableStates", 0)),
			"winningStates": int(m.get("winningStates", 0)),
			"losingStates": int(m.get("losingStates", 0)),
			"decisionStates": int(m.get("decisionStates", 0)),
			"forcedStates": int(m.get("forcedStates", 0)),
			"trapStates": int(m.get("trapStates", 0)),
			"legalFirstMoves": int(m.get("legalFirstMoves", 0)),
			"winningFirstMoves": int(m.get("winningFirstMoves", 0)),
			"losingFirstMoves": int(m.get("losingFirstMoves", 0)),
			"autoFinishStates": int(m.get("autoFinishStates", 0)),
			"solutionCount": str(solver.solution_count),
			"solutionCountCapped": bool(solver.solution_count_capped),
			"solveMs": snappedf(float(res["elapsed_usec"]) / 1000.0, 0.001),
			"totalMs": dt,
		}
		report.append(summary)
		print("OK   %-14s seed=%-3d reach=%-5d sol=%-7s win1=%-2d lose=%-3d forced=%-3d trap=%-3d angles=%-2d depth=%-2d dispAF=%-2d unblock=%-2d solve=%.1fms rej=%s" % [
			str(spec["id"]), int(res["seed"]), int(m.get("reachableStates", -1)),
			str(solver.solution_count), int(m.get("winningFirstMoves", -1)),
			int(m.get("losingStates", -1)), int(m.get("forcedStates", -1)),
			int(m.get("trapStates", -1)), int(lq.get("distinctAngles", 0)),
			int(lq.get("maxBlockerDepth", 0)), int(lq.get("minDispatchesBeforeAllUnblocked", 0)),
			int(lq.get("initialUnblocked", 0)),
			float(res["elapsed_usec"]) / 1000.0, str(res.get("rejections", {})),
		])
		if write_files:
			var out_path: String = out_dir.path_join(str(spec["id"]) + ".json")
			if LevelPipeline.write_level_file(res, out_path):
				written += 1
				print("     wrote " + out_path)
			else:
				failures += 1
				printerr("     failed to write " + out_path)
	print("Generated %d candidate(s), wrote %d, failures %d" % [report.size(), written, failures])
	quit(0 if failures == 0 else 1)
