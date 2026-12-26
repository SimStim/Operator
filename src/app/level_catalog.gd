extends RefCounted
## Active level catalog from data/packs manifests (Milestone 4).
## The artifact/edition chooses which manifests exist; the highest-priority
## present manifest is active (free-only artifacts have only the free pack,
## paid artifacts also ship the paid pack). No paid path is referenced here.

const LevelPack = preload("res://src/app/level_pack.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const LevelDef = preload("res://src/core/level_def.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const LEVELS_DIR: String = "res://data/levels"

var ok: bool = false
var errors: Array[String] = []
var pack_id: String = ""
var pack_title: String = ""
var levels: Array = []  # ordered [{id,title,tier,path,index,colors,vehicleCount}]
var _by_id: Dictionary = {}


func _init(pack_id_override: String = "", packs_dir: String = "res://data/packs", levels_dir: String = LEVELS_DIR) -> void:
	load_catalog(pack_id_override, packs_dir, levels_dir)


func load_catalog(pack_id_override: String, packs_dir: String, levels_dir: String) -> void:
	ok = false
	errors.clear()
	levels.clear()
	_by_id.clear()
	var all_res: Dictionary = LevelPack.load_all(packs_dir)
	if not bool(all_res.get("ok", false)):
		for err in all_res.get("errors", []):
			errors.append(str(err))
		return
	var packs: Array = all_res.get("packs", [])
	if packs.is_empty():
		errors.append("no level pack manifests found in " + packs_dir)
		return
	var chosen: Dictionary = {}
	if pack_id_override != "":
		for p in packs:
			if str(p.get("id", "")) == pack_id_override:
				chosen = p
				break
		if chosen.is_empty():
			errors.append("requested pack '%s' not found" % pack_id_override)
			return
	else:
		var best_priority: int = -999999
		for p2 in packs:
			var prio: int = int(p2.get("priority", 0))
			if chosen.is_empty() or prio > best_priority:
				chosen = p2
				best_priority = prio
	pack_id = str(chosen.get("id", ""))
	pack_title = str(chosen.get("title", ""))

	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	var capacities: Dictionary = types_res.get("capacities", {}) if bool(types_res.get("ok", false)) else {}
	var seen_ids: Dictionary = {}
	var ordered_ids: Array = chosen.get("levels", [])
	for i in range(ordered_ids.size()):
		var lid: String = str(ordered_ids[i])
		if seen_ids.has(lid):
			errors.append("duplicate level id '%s' in pack '%s'" % [lid, pack_id])
			continue
		seen_ids[lid] = true
		var path: String = levels_dir.path_join(lid + ".json")
		if not FileAccess.file_exists(path):
			errors.append("pack '%s' references missing level file: %s" % [pack_id, path])
			continue
		var parsed: Dictionary = LevelDef.from_file(path, capacities)
		if not bool(parsed.get("ok", false)):
			errors.append("pack '%s' level '%s' parse failed: %s" % [pack_id, lid, str(parsed.get("errors", []))])
			continue
		var lv = parsed["level"]
		if lv.id != lid:
			errors.append("pack '%s' level id mismatch: manifest '%s' vs file '%s'" % [pack_id, lid, lv.id])
			continue
		var entry: Dictionary = {
			"id": lv.id,
			"title": lv.title,
			"tier": lv.tier,
			"path": path,
			"index": levels.size(),
			"colors": lv.colors.duplicate(),
			"vehicleCount": lv.vehicles.size(),
			"touristCount": lv.feed_stream.size(),
		}
		levels.append(entry)
		_by_id[lv.id] = entry
	ok = errors.is_empty() and not levels.is_empty()
	if levels.is_empty() and errors.is_empty():
		errors.append("active pack has no levels")


func count() -> int:
	return levels.size()


func has_level(level_id: String) -> bool:
	return _by_id.has(level_id)


func level_index(level_id: String) -> int:
	if not _by_id.has(level_id):
		return -1
	return int((_by_id[level_id] as Dictionary)["index"])


func level_entry(level_id: String) -> Dictionary:
	if not _by_id.has(level_id):
		return {}
	return (_by_id[level_id] as Dictionary).duplicate(true)


func level_entry_at(index: int) -> Dictionary:
	if index < 0 or index >= levels.size():
		return {}
	return (levels[index] as Dictionary).duplicate(true)


func level_path(level_id: String) -> String:
	if not _by_id.has(level_id):
		return ""
	return str((_by_id[level_id] as Dictionary)["path"])
