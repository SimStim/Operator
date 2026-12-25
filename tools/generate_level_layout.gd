extends SceneTree
## Offline procedural layout CLI.
## Usage: godot --headless --path . --script res://tools/generate_level_layout.gd -- input.json output.json <seed> [max_attempts]
## Input is a schema v2 level template whose vehicles have pose.length/pose.width;
## generated x/y/angle and flat exitPaths are written to output.json. Other
## fields are preserved. Run update_level_proof.gd afterwards to write the hash
## and solver proof (or use the static API from a full generator).

const LayoutGenerator = preload("res://tools/layout_generator.gd")


func _initialize() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.size() < 3:
		printerr("usage: generate_level_layout.gd -- input.json output.json seed [max_attempts]")
		quit(1)
		return
	var in_path: String = str(args[0])
	if not in_path.begins_with("res://") and not in_path.begins_with("/"):
		in_path = "res://" + in_path
	var out_path: String = str(args[1])
	if not out_path.begins_with("res://") and not out_path.begins_with("/"):
		out_path = "res://" + out_path
	var seed: int = int(str(args[2]))
	var max_attempts: int = 300
	if args.size() >= 4:
		max_attempts = int(str(args[3]))
	if not FileAccess.file_exists(in_path):
		printerr("input not found: " + in_path)
		quit(1)
		return
	var parser := JSON.new()
	var err: int = parser.parse(FileAccess.get_file_as_string(in_path))
	if err != OK or typeof(parser.data) != TYPE_DICTIONARY:
		printerr("JSON parse error: " + in_path)
		quit(1)
		return
	var data: Dictionary = _normalise(parser.data)
	var result: Dictionary = LayoutGenerator.generate_for_level_data(data, seed, {
		"max_attempts": max_attempts,
		"require_some_blocked": true,
	})
	if not bool(result.get("ok", false)):
		printerr("layout generation failed: " + str(result.get("reason", "")))
		quit(1)
		return
	var out_text: String = JSON.stringify(result["data"], "  ", false) + "\n"
	var f := FileAccess.open(out_path, FileAccess.WRITE)
	if f == null:
		printerr("cannot write: " + out_path)
		quit(1)
		return
	f.store_string(out_text)
	f.close()
	print("Generated layout %s (seed=%d, attempts=%d)" % [out_path, seed, int(result.get("attempts", 0))])
	quit(0)


static func _is_integral(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return false
		return f == floor(f)
	return false


static func _normalise(value: Variant) -> Variant:
	if typeof(value) == TYPE_FLOAT and _is_integral(value):
		return int(value)
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = []
		for item in value:
			arr.append(_normalise(item))
		return arr
	if typeof(value) == TYPE_DICTIONARY:
		var out: Dictionary = {}
		for k in (value as Dictionary).keys():
			out[k] = _normalise(value[k])
		return out
	return value
