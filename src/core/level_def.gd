extends RefCounted
## Immutable parsed level definition plus derived feed stream and corridor masks.
## See docs/LEVEL_FORMAT.md. Parsing is pure and deterministic; geometry is
## re-derived independently by Geometry/Validator.

const Feed = preload("res://src/core/feed.gd")
const VehicleDef = preload("res://src/core/vehicle_def.gd")

const SUPPORTED_SCHEMA_VERSION: int = 1
const SUPPORTED_RULES_VERSION: int = 1
const MAX_VEHICLES_SUPPORTED: int = 62
const VALID_TIERS: Array[String] = ["tutorial", "easy", "medium", "hard", "expert"]
const VALID_DIRECTIONS: Array[String] = ["left", "right", "up", "down"]

var schema_version: int = 0
var rules_version: int = 0
var id: String = ""
var title: String = ""
var tier: String = ""
var colors: Array[String] = []

var pattern: Array[int] = []
var queues: Array = []  # Array of Array[String]
var feed_stream: Array[String] = []
var feed_sources: Array[int] = []

var waiting_slots_count: int = 0
var parking_bays: int = 0
var garage_width: int = 0
var garage_height: int = 0

var vehicles: Array = []  # Array of VehicleDef
var vehicle_index_by_id: Dictionary = {}
var color_to_index: Dictionary = {}
var all_vehicles_mask: int = 0

var content_hash_stored: String = ""
var solver_metadata: Dictionary = {}


func _init() -> void:
	pass


static func from_file(path: String, vehicle_type_capacities: Dictionary = {}) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "errors": ["level file not found: " + path], "level": null}
	var text: String = FileAccess.get_file_as_string(path)
	return from_json_text(text, vehicle_type_capacities)


static func from_json_text(text: String, vehicle_type_capacities: Dictionary = {}) -> Dictionary:
	var parser := JSON.new()
	var err: int = parser.parse(text)
	if err != OK:
		return {
			"ok": false,
			"errors": ["JSON parse error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()]],
			"level": null,
		}
	var data: Variant = parser.data
	if typeof(data) != TYPE_DICTIONARY:
		return {"ok": false, "errors": ["level JSON root must be an object"], "level": null}
	return from_dict(data, vehicle_type_capacities)


static func from_dict(data: Dictionary, vehicle_type_capacities: Dictionary = {}) -> Dictionary:
	var errors: Array[String] = []
	var level = new()

	level.schema_version = _read_int(data, "schemaVersion", errors, "level")
	if level.schema_version != SUPPORTED_SCHEMA_VERSION:
		errors.append("unsupported schemaVersion %d (expected %d)" % [level.schema_version, SUPPORTED_SCHEMA_VERSION])
	level.rules_version = _read_int(data, "rulesVersion", errors, "level")
	if level.rules_version != SUPPORTED_RULES_VERSION:
		errors.append("unsupported rulesVersion %d (expected %d)" % [level.rules_version, SUPPORTED_RULES_VERSION])

	level.id = _read_string(data, "id", errors, "level")
	if not _is_kebab_case(level.id):
		errors.append("level id must be non-empty lowercase kebab-case: '%s'" % level.id)
	level.title = _read_string(data, "title", errors, "level")
	if level.title == "":
		errors.append("level.title must not be empty")
	level.tier = _read_string(data, "tier", errors, "level")
	if not VALID_TIERS.has(level.tier):
		errors.append("unknown tier '%s'" % level.tier)

	# colors
	if not data.has("colors") or typeof(data["colors"]) != TYPE_ARRAY:
		errors.append("level.colors must be an array of strings")
	else:
		var seen_colors: Dictionary = {}
		for raw_color in data["colors"]:
			if typeof(raw_color) != TYPE_STRING:
				errors.append("level.colors must contain only strings")
				continue
			var color: String = str(raw_color)
			if seen_colors.has(color):
				errors.append("duplicate color '%s' in level.colors" % color)
			seen_colors[color] = true
			level.colors.append(color)
			level.color_to_index[color] = level.colors.size() - 1
		if level.colors.is_empty():
			errors.append("level.colors must not be empty")

	# garage grid dimensions
	if not data.has("garage") or typeof(data["garage"]) != TYPE_DICTIONARY:
		errors.append("level.garage must be an object with width and height")
	else:
		var garage: Dictionary = data["garage"]
		level.garage_width = _read_int(garage, "width", errors, "garage")
		level.garage_height = _read_int(garage, "height", errors, "garage")
		if level.garage_width <= 0:
			errors.append("garage.width must be a positive integer")
		if level.garage_height <= 0:
			errors.append("garage.height must be a positive integer")

	# feed
	if not data.has("feed") or typeof(data["feed"]) != TYPE_DICTIONARY:
		errors.append("level.feed must be an object with pattern and queues")
	else:
		var feed: Dictionary = data["feed"]
		if not feed.has("pattern") or typeof(feed["pattern"]) != TYPE_ARRAY:
			errors.append("feed.pattern must be a non-empty array of integers")
		else:
			for raw_idx in feed["pattern"]:
				if not _is_integral(raw_idx):
					errors.append("feed.pattern must contain only integers")
					continue
				level.pattern.append(int(raw_idx))
			if level.pattern.is_empty():
				errors.append("feed.pattern must not be empty")
		if not feed.has("queues") or typeof(feed["queues"]) != TYPE_ARRAY:
			errors.append("feed.queues must be an array of tourist-colour arrays")
		else:
			if feed["queues"].is_empty():
				errors.append("feed.queues must contain at least one queue")
			for raw_queue in feed["queues"]:
				if typeof(raw_queue) != TYPE_ARRAY:
					errors.append("each feed queue must be an array of colour strings")
					continue
				var queue: Array[String] = []
				for raw_tourist in raw_queue:
					if typeof(raw_tourist) != TYPE_STRING:
						errors.append("feed queues must contain only colour strings")
						continue
					queue.append(str(raw_tourist))
				level.queues.append(queue)
		if not level.pattern.is_empty() and not level.queues.is_empty():
			for idx in level.pattern:
				if idx < 0 or idx >= level.queues.size():
					errors.append("feed.pattern index %d out of range for %d queues" % [idx, level.queues.size()])

	level.waiting_slots_count = _read_int(data, "waitingSlots", errors, "level")
	if level.waiting_slots_count < 1:
		errors.append("waitingSlots must be >= 1")
	level.parking_bays = _read_int(data, "parkingBays", errors, "level")
	if level.parking_bays < 1:
		errors.append("parkingBays must be >= 1")

	# vehicles
	if not data.has("vehicles") or typeof(data["vehicles"]) != TYPE_ARRAY:
		errors.append("level.vehicles must be an array")
	elif data["vehicles"].is_empty():
		errors.append("level.vehicles must not be empty")
	else:
		var seen_ids: Dictionary = {}
		var raw_vehicles: Array = data["vehicles"]
		for vehicle_pos in range(raw_vehicles.size()):
			var raw_v: Variant = raw_vehicles[vehicle_pos]
			var ctx: String = "vehicles[%d]" % vehicle_pos
			if typeof(raw_v) != TYPE_DICTIONARY:
				errors.append(ctx + " must be an object")
				continue
			var vdata: Dictionary = raw_v
			var v = VehicleDef.new()
			v.id = _read_string(vdata, "id", errors, ctx)
			if v.id == "":
				errors.append(ctx + ".id must be a non-empty string")
			if seen_ids.has(v.id):
				errors.append("duplicate vehicle id '%s'" % v.id)
			seen_ids[v.id] = true
			v.type = _read_string(vdata, "type", errors, ctx)
			v.color = _read_string(vdata, "color", errors, ctx)
			v.capacity = _read_int(vdata, "capacity", errors, ctx)
			if v.capacity <= 0:
				errors.append(ctx + ".capacity must be a positive integer")
			if not vehicle_type_capacities.is_empty():
				if not vehicle_type_capacities.has(v.type):
					errors.append("%s.type '%s' not found in vehicle type table" % [ctx, v.type])
				else:
					var expected_cap: int = int(vehicle_type_capacities[v.type])
					if v.capacity != expected_cap:
						errors.append("%s.capacity %d does not match type '%s' capacity %d" % [ctx, v.capacity, v.type, expected_cap])

			# layout
			if not vdata.has("layout") or typeof(vdata["layout"]) != TYPE_DICTIONARY:
				errors.append(ctx + ".layout must be an object")
			else:
				var layout: Dictionary = vdata["layout"]
				v.x = _read_int(layout, "x", errors, ctx + ".layout")
				v.y = _read_int(layout, "y", errors, ctx + ".layout")
				v.width = _read_int(layout, "width", errors, ctx + ".layout")
				v.height = _read_int(layout, "height", errors, ctx + ".layout")
				if v.width <= 0 or v.height <= 0:
					errors.append(ctx + ".layout width and height must be positive")
				if not layout.has("exitDirections") or typeof(layout["exitDirections"]) != TYPE_ARRAY:
					errors.append(ctx + ".layout.exitDirections must be a non-empty array")
				else:
					var seen_dirs: Dictionary = {}
					for raw_dir in layout["exitDirections"]:
						if typeof(raw_dir) != TYPE_STRING:
							errors.append(ctx + ".layout.exitDirections must contain only strings")
							continue
						var dir: String = str(raw_dir)
						if not VALID_DIRECTIONS.has(dir):
							errors.append("%s.layout.exitDirections has invalid direction '%s'" % [ctx, dir])
							continue
						if seen_dirs.has(dir):
							errors.append("%s.layout.exitDirections contains duplicate direction '%s'" % [ctx, dir])
						seen_dirs[dir] = true
						v.exit_directions.append(dir)
					if v.exit_directions.is_empty():
						errors.append(ctx + ".layout.exitDirections must not be empty")

			# exitPaths
			if not vdata.has("exitPaths") or typeof(vdata["exitPaths"]) != TYPE_ARRAY:
				errors.append(ctx + ".exitPaths must be an array of blocker-ID arrays")
			else:
				for raw_corridor in vdata["exitPaths"]:
					if typeof(raw_corridor) != TYPE_ARRAY:
						errors.append(ctx + ".exitPaths entries must be arrays of vehicle IDs")
						continue
					var corridor: Array[String] = []
					for raw_blocker in raw_corridor:
						if typeof(raw_blocker) != TYPE_STRING:
							errors.append(ctx + ".exitPaths must contain only vehicle ID strings")
							continue
						corridor.append(str(raw_blocker))
					v.exit_paths.append(corridor)
				if v.exit_paths.size() != v.exit_directions.size():
					errors.append("%s.exitPaths has %d corridors but exitDirections has %d" % [ctx, v.exit_paths.size(), v.exit_directions.size()])

			level.vehicles.append(v)
		if level.vehicles.size() > MAX_VEHICLES_SUPPORTED:
			errors.append("level has %d vehicles; at most %d supported by the bitmask state encoding" % [level.vehicles.size(), MAX_VEHICLES_SUPPORTED])
		level.all_vehicles_mask = 0
		for i in range(level.vehicles.size()):
			level.vehicle_index_by_id[level.vehicles[i].id] = i
			level.all_vehicles_mask |= 1 << i

		# Validate exitPaths references and derive corridor blocker masks.
		for i in range(level.vehicles.size()):
			var v = level.vehicles[i]
			for c in range(v.exit_paths.size()):
				var blocker_ids: Array = v.exit_paths[c]
				var seen_blockers: Dictionary = {}
				var indices: Array[int] = []
				var mask: int = 0
				var refs_ok: bool = true
				for raw_bid in blocker_ids:
					var bid: String = str(raw_bid)
					if bid == v.id:
						errors.append("%s.exitPaths[%d] must not reference itself" % [v.id, c])
						refs_ok = false
						continue
					if seen_blockers.has(bid):
						errors.append("%s.exitPaths[%d] contains duplicate blocker '%s'" % [v.id, c, bid])
						refs_ok = false
						continue
					seen_blockers[bid] = true
					if not level.vehicle_index_by_id.has(bid):
						errors.append("%s.exitPaths[%d] references unknown vehicle '%s'" % [v.id, c, bid])
						refs_ok = false
						continue
					var bidx: int = int(level.vehicle_index_by_id[bid])
					indices.append(bidx)
					mask |= 1 << bidx
				if refs_ok:
					v.corridor_blocker_indices.append(indices)
					v.corridor_blocker_masks.append(mask)
				else:
					v.corridor_blocker_indices.append([])
					v.corridor_blocker_masks.append(0)

	# derived feed stream
	var feed_result: Dictionary = Feed.build_feed(level.queues, level.pattern)
	level.feed_stream.assign(feed_result["stream"])
	level.feed_sources.assign(feed_result["sources"])

	# optional build artefacts
	if data.has("contentHash"):
		if typeof(data["contentHash"]) != TYPE_STRING:
			errors.append("contentHash must be a string")
		else:
			level.content_hash_stored = str(data["contentHash"])
	if data.has("solver"):
		if typeof(data["solver"]) != TYPE_DICTIONARY:
			errors.append("solver must be an object")
		else:
			level.solver_metadata = _normalise_json_value(data["solver"])

	if not errors.is_empty():
		return {"ok": false, "errors": errors, "level": null}
	return {"ok": true, "errors": errors, "level": level}


func vehicle_index(vehicle_id: String) -> int:
	return int(vehicle_index_by_id.get(vehicle_id, -1))


func vehicle_id_list() -> Array[String]:
	var out: Array[String] = []
	for v in vehicles:
		out.append(v.id)
	return out


func canonical_gameplay_json() -> String:
	## Canonical JSON over gameplay-relevant data plus rulesVersion.
	## Excludes id, title, tier, contentHash and solver artefacts.
	var colors_json: Array[String] = []
	for c in colors:
		colors_json.append(_json_string(c))
	var pattern_json: Array[String] = []
	for p in pattern:
		pattern_json.append(str(p))
	var queues_json: Array[String] = []
	for q in queues:
		var q_items: Array[String] = []
		for item in q:
			q_items.append(_json_string(str(item)))
		queues_json.append("[" + ",".join(q_items) + "]")
	var vehicles_json: Array[String] = []
	for v in vehicles:
		var corridors_json: Array[String] = []
		for c in range(v.exit_paths.size()):
			var blockers: Array[String] = []
			for bid in v.exit_paths[c]:
				blockers.append(_json_string(str(bid)))
			corridors_json.append("[" + ",".join(blockers) + "]")
		var dirs_json: Array[String] = []
		for d in v.exit_directions:
			dirs_json.append(_json_string(d))
		var one_vehicle: String = (
			"{" +
			"\"id\":" + _json_string(v.id) + "," +
			"\"type\":" + _json_string(v.type) + "," +
			"\"color\":" + _json_string(v.color) + "," +
			"\"capacity\":" + str(v.capacity) + "," +
			"\"exitPaths\":[" + ",".join(corridors_json) + "]," +
			"\"layout\":{" +
			"\"x\":" + str(v.x) + "," +
			"\"y\":" + str(v.y) + "," +
			"\"width\":" + str(v.width) + "," +
			"\"height\":" + str(v.height) + "," +
			"\"exitDirections\":[" + ",".join(dirs_json) + "]" +
			"}" +
			"}"
		)
		vehicles_json.append(one_vehicle)
	var result: String = (
		"{" +
		"\"rulesVersion\":" + str(rules_version) + "," +
		"\"colors\":[" + ",".join(colors_json) + "]," +
		"\"garage\":{\"width\":" + str(garage_width) + ",\"height\":" + str(garage_height) + "}," +
		"\"feed\":{\"pattern\":[" + ",".join(pattern_json) + "],\"queues\":[" + ",".join(queues_json) + "]}," +
		"\"waitingSlots\":" + str(waiting_slots_count) + "," +
		"\"parkingBays\":" + str(parking_bays) + "," +
		"\"vehicles\":[" + ",".join(vehicles_json) + "]" +
		"}"
	)
	return result


func content_hash() -> String:
	return canonical_gameplay_json().sha256_text()


static func _json_string(value: String) -> String:
	return JSON.stringify(value)


static func _is_kebab_case(value: String) -> bool:
	if value.is_empty():
		return false
	var previous_dash: bool = true
	for i in range(value.length()):
		var code: int = value.unicode_at(i)
		var is_lower: bool = code >= 97 and code <= 122
		var is_digit: bool = code >= 48 and code <= 57
		if is_lower or is_digit:
			previous_dash = false
		elif code == 45:  # '-'
			if previous_dash:
				return false
			previous_dash = true
		else:
			return false
	return not previous_dash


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
	# JSON numbers parse as floats in Godot; normalise integral values to ints
	# at the parsing boundary so all rules/solver data stays integer-typed.
	if typeof(value) == TYPE_FLOAT:
		if _is_integral(value):
			return int(value)
		return value
	if typeof(value) == TYPE_ARRAY:
		var arr: Array = []
		for item in value:
			arr.append(_normalise_json_value(item))
		return arr
	if typeof(value) == TYPE_DICTIONARY:
		var out: Dictionary = {}
		for k in value.keys():
			out[k] = _normalise_json_value(value[k])
		return out
	return value


static func _read_int(dict: Dictionary, key: String, errors: Array[String], ctx: String) -> int:
	if not dict.has(key):
		errors.append("%s missing '%s'" % [ctx, key])
		return 0
	var value: Variant = dict[key]
	if not _is_integral(value):
		errors.append("%s.%s must be an integer" % [ctx, key])
		return 0
	return int(value)


static func _read_string(dict: Dictionary, key: String, errors: Array[String], ctx: String) -> String:
	if not dict.has(key):
		errors.append("%s missing '%s'" % [ctx, key])
		return ""
	var value: Variant = dict[key]
	if typeof(value) != TYPE_STRING:
		errors.append("%s.%s must be a string" % [ctx, key])
		return ""
	return str(value)
