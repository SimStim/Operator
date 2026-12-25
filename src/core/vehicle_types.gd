extends RefCounted
## Loader/validator for data/vehicle_types.json (provisional capacity table).


static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["vehicle types file not found: " + path], "capacities": {}}
	var text: String = FileAccess.get_file_as_string(path)
	var parser := JSON.new()
	var err: int = parser.parse(text)
	if err != OK:
		return {
			"ok": false,
			"errors": ["vehicle types JSON parse error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]],
			"capacities": {},
		}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["vehicle types root must be an object"], "capacities": {}}
	return capacities_from_dict(parser.data)


static func capacities_from_dict(data: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var capacities: Dictionary = {}
	var schema_v: Variant = data.get("schemaVersion", null)
	if not _is_integral(schema_v) or int(schema_v) != 1:
		errors.append("vehicle types schemaVersion must be 1")
	if not data.has("types") or typeof(data["types"]) != TYPE_DICTIONARY:
		errors.append("vehicle types missing 'types' object")
		return {"ok": false, "errors": errors, "capacities": capacities}
	var types: Dictionary = data["types"]
	for raw_id in types.keys():
		if typeof(raw_id) != TYPE_STRING or str(raw_id) == "":
			errors.append("vehicle type id must be a non-empty string")
			continue
		var type_id: String = str(raw_id)
		var entry: Variant = types[raw_id]
		if typeof(entry) != TYPE_DICTIONARY:
			errors.append("vehicle type '%s' must be an object" % type_id)
			continue
		var edict: Dictionary = entry
		if not edict.has("capacity") or not _is_integral(edict["capacity"]):
			errors.append("vehicle type '%s' capacity must be an integer" % type_id)
			continue
		var capacity: int = int(edict["capacity"])
		if capacity <= 0:
			errors.append("vehicle type '%s' capacity must be positive" % type_id)
			continue
		capacities[type_id] = capacity
	if capacities.is_empty() and errors.is_empty():
		errors.append("vehicle types table must define at least one type")
	return {"ok": errors.is_empty(), "errors": errors, "capacities": capacities}


static func _is_integral(value: Variant) -> bool:
	if typeof(value) == TYPE_INT:
		return true
	if typeof(value) == TYPE_FLOAT:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return false
		return f == floor(f)
	return false
