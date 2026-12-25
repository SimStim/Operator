extends RefCounted
## Level pack manifest loader (data/packs/*.json). Free artifacts bundle only
## the free manifest; paid artifacts add their isolated manifests. Shared code
## discovers manifests dynamically and never references a paid path directly.

const PACKS_DIR: String = "res://data/packs"
const SUPPORTED_SCHEMA_VERSION: int = 1


static func list_manifest_paths(dir_path: String = PACKS_DIR) -> Array[String]:
	var out: Array[String] = []
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return out
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if not dir.current_is_dir() and fname.ends_with(".json"):
			out.append(dir_path.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()
	out.sort()
	return out


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["pack manifest not found: " + path], "pack": {}}
	var text: String = FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	var err: int = parser.parse(text)
	if err != OK:
		return {
			"ok": false,
			"errors": ["pack JSON parse error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]],
			"pack": {},
		}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["pack manifest root must be an object"], "pack": {}}
	return load_dict(parser.data)


static func load_dict(data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var schema_v: Variant = data.get("schemaVersion", null)
	if not _is_integral(schema_v) or int(schema_v) != SUPPORTED_SCHEMA_VERSION:
		errors.append("pack schemaVersion must be %d" % SUPPORTED_SCHEMA_VERSION)
	var pack_id: Variant = data.get("id", null)
	if typeof(pack_id) != TYPE_STRING or str(pack_id) == "":
		errors.append("pack id must be a non-empty string")
	var levels_raw: Variant = data.get("levels", null)
	var levels: Array[String] = []
	if typeof(levels_raw) != TYPE_ARRAY:
		errors.append("pack levels must be an array of level ids")
	else:
		var seen: Dictionary = {}
		for raw in levels_raw:
			if typeof(raw) != TYPE_STRING or str(raw) == "":
				errors.append("pack levels must contain non-empty strings")
				continue
			var lid: String = str(raw)
			if seen.has(lid):
				errors.append("duplicate level id '%s' in pack" % lid)
				continue
			seen[lid] = true
			levels.append(lid)
	var raw_priority: Variant = data.get("priority", 0)
	var priority: int = int(raw_priority) if _is_integral(raw_priority) else 0
	var pack: Dictionary = {
		"schemaVersion": SUPPORTED_SCHEMA_VERSION,
		"id": str(pack_id) if typeof(pack_id) == TYPE_STRING else "",
		"title": str(data.get("title", "")) if typeof(data.get("title", "")) == TYPE_STRING else "",
		"priority": priority,
		"paidOnly": bool(data.get("paidOnly", false)),
		"levels": levels,
	}
	return {"ok": errors.is_empty(), "errors": errors, "pack": pack}


static func load_all(dir_path: String = PACKS_DIR) -> Dictionary:
	var errors: Array[String] = []
	var packs: Array = []
	for path in list_manifest_paths(dir_path):
		var res: Dictionary = load_file(path)
		if not bool(res.get("ok", false)):
			for err in res["errors"]:
				errors.append("%s: %s" % [path, str(err)])
			continue
		var pack: Dictionary = res["pack"]
		pack["path"] = path
		packs.append(pack)
	return {"ok": errors.is_empty(), "errors": errors, "packs": packs}


static func _is_integral(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return false
		return f == floor(f)
	return false
