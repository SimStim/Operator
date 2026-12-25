extends SceneTree
## Offline tooling: recompute contentHash + solver proof and write them back to
## a level JSON file. Does not edit gameplay fields.
## Usage: godot --headless --path . --script res://tools/update_level_proof.gd -- level.json [...]

const LevelDef = preload("res://src/core/level_def.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Validator = preload("res://src/core/validator.gd")
const Rules = preload("res://src/core/rules.gd")
const Solver = preload("res://src/core/solver.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res["ok"]):
		printerr("vehicle type table error: " + str(types_res["errors"]))
		quit(1)
		return
	var capacities: Dictionary = types_res["capacities"]
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		printerr("usage: update_level_proof.gd -- <zone level.json>...")
		quit(1)
		return
	var failed: bool = false
	for raw_path in args:
		var path: String = str(raw_path)
		if not path.begins_with("res://") and not path.begins_with("/"):
			path = "res://" + path
		if not FileAccess.file_exists(path):
			printerr("not found: " + path)
			failed = true
			continue
		var parser := JSON.new()
		var parse_err: int = parser.parse(FileAccess.get_file_as_string(path))
		if parse_err != OK or typeof(parser.data) != TYPE_DICTIONARY:
			printerr("JSON parse failed: " + path)
			failed = true
			continue
		var data: Dictionary = _normalise_json_value(parser.data)
		var parsed: Dictionary = LevelDef.from_dict(data, capacities)
		if not bool(parsed["ok"]):
			printerr("level parse failed: " + path)
			for err in parsed["errors"]:
				printerr("  - " + str(err))
			failed = true
			continue
		var level = parsed["level"]
		var structural: Dictionary = Validator.validate_level(level, {
			"check_solver": false,
			"verify_hash": false,
			"require_hash": false,
			"require_solver": false,
		})
		if not bool(structural["ok"]):
			printerr("level invalid: " + path)
			for err in structural["errors"]:
				printerr("  - " + str(err))
			failed = true
			continue
		var initial = Rules.initial_state(level)
		var result = Solver.solve(level, initial, {"solution_cap": 1000000})
		level.content_hash_stored = level.content_hash()
		data["contentHash"] = level.content_hash()
		data["solver"] = result.to_solver_json(level)
		var out_text: String = JSON.stringify(data, "  ", false) + "\n"
		var out_file := FileAccess.open(path, FileAccess.WRITE)
		if out_file == null:
			printerr("cannot write: " + path)
			failed = true
			continue
		out_file.store_string(out_text)
		out_file.close()
		print("Updated %s: hash=%s winnable=%s count=%s reachable=%s" % [
			path,
			level.content_hash(),
			str(result.winnable),
			result.solution_count,
			str(result.metrics.get("reachableStates", -1)),
		])
	quit(1 if failed else 0)


static func _is_integral(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return false
		return f == floor(f)
	return false


static func _normalise_json_value(value: Variant) -> Variant:
	if typeof(value) == TYPE_FLOAT and _is_integral(value):
		return int(value)
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = []
		for item in value:
			arr.append(_normalise_json_value(item))
		return arr
	if typeof(value) == TYPE_DICTIONARY:
		var out: Dictionary = {}
		for k in (value as Dictionary).keys():
			out[k] = _normalise_json_value(value[k])
		return out
	return value
