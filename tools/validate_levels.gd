extends SceneTree
## Headless level validator CLI.
## Usage: godot --headless --path . --script res://tools/validate_levels.gd [-- path ...]

const LevelValidator = preload("res://src/core/validator.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const LEVELS_DIR: String = "res://data/levels"


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res["ok"]):
		printerr("vehicle type table error:")
		for err in types_res["errors"]:
			printerr("  - " + str(err))
		quit(1)
		return
	var capacities: Dictionary = types_res["capacities"]

	var paths: Array[String] = []
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		var dir := DirAccess.open(LEVELS_DIR)
		if dir == null:
			printerr("cannot open " + LEVELS_DIR)
			quit(1)
			return
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while fname != "":
			if not dir.current_is_dir() and fname.ends_with(".json"):
				paths.append(LEVELS_DIR.path_join(fname))
			fname = dir.get_next()
		dir.list_dir_end()
	else:
		for raw in args:
			var p: String = str(raw)
			if not p.begins_with("res://") and not p.begins_with("/"):
				p = "res://" + p
			paths.append(p)
	paths.sort()

	if paths.is_empty():
		printerr("no level files found")
		quit(1)
		return

	var failures: int = 0
	for path in paths:
		var result: Dictionary = LevelValidator.validate_file(path, capacities, {})
		if bool(result["ok"]):
			var warning_suffix: String = ""
			if not (result["warnings"] as Array).is_empty():
				warning_suffix = " warnings=" + str(result["warnings"])
			print("OK   %s  hash=%s%s" % [path, str(result.get("content_hash", "")), warning_suffix])
		else:
			failures += 1
			print("FAIL %s" % path)
			for err in result["errors"]:
				print("  - " + str(err))
	print("Validated %d level(s): %d ok, %d failed" % [paths.size(), paths.size() - failures, failures])
	quit(0 if failures == 0 else 1)
