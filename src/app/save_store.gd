extends RefCounted
## Local versioned save store (Milestone 3).
## Stores settings + per-level solved/vaulted flags and clean/hinted best
## scores. No mid-level state, no network/sync fields (paid online sync lives
## only in the isolated paid module). Writes atomically via .tmp and keeps a
## .bak backup; corrupt files fall back to the backup or a clean save.

const SAVE_VERSION: int = 1
const DEFAULT_PATH: String = "user://save.json"
const SETTING_KEYS: Array[String] = ["sound", "music", "autoPlay"]
const THEME_SETTING_KEY: String = "theme"
const THEME_VALUES: Array[String] = ["system", "light", "dark"]
const DEFAULT_THEME: String = "system"

var path: String = DEFAULT_PATH
var timestamp_provider: Callable = Callable()

var data: Dictionary = {}
var warnings: Array[String] = []
var loaded: bool = false
var last_save_ok: bool = true


func _init(save_path: String = DEFAULT_PATH, clock: Callable = Callable()) -> void:
	path = save_path
	if clock.is_valid():
		timestamp_provider = clock


func load_save() -> Dictionary:
	warnings.clear()
	var main_res: Dictionary = _read_file(path)
	var source: Dictionary = main_res
	if not bool(main_res.get("ok", false)):
		if FileAccess.file_exists(path):
			warnings.append("save file unreadable at %s: %s" % [path, str(main_res.get("error", "parse error"))])
		var backup_res: Dictionary = _read_file(path + ".bak")
		if bool(backup_res.get("ok", false)):
			source = backup_res
			warnings.append("loaded backup save " + path + ".bak")
		else:
			data = _clean_data()
			loaded = true
			warnings.append("starting with a clean save")
			return data.duplicate(true)
	data = _migrate(source["data"])
	loaded = true
	return data.duplicate(true)


func ensure_loaded() -> void:
	if not loaded:
		load_save()


func _clean_data() -> Dictionary:
	return {
		"saveVersion": SAVE_VERSION,
		"settings": {"sound": true, "music": true, "autoPlay": true, "theme": DEFAULT_THEME},
		"levels": {},
	}


func _default_level_record() -> Dictionary:
	return {
		"solved": false,
		"solvedClean": false,
		"vaulted": false,
		"bestScore": null,
		"bestCleanScore": null,
		"bestHintedScore": null,
		"rulesVersion": null,
		"scoreVersion": null,
		"updatedAt": "",
	}


func _migrate(raw: Dictionary) -> Dictionary:
	var out: Dictionary = _clean_data()
	var version_raw: Variant = raw.get("saveVersion", 0)
	var version: int = _to_int(version_raw, 0)
	if version > SAVE_VERSION:
		warnings.append("saveVersion %d is newer than supported %d; loading known fields" % [version, SAVE_VERSION])
	out["saveVersion"] = SAVE_VERSION

	var raw_settings: Variant = raw.get("settings", {})
	if typeof(raw_settings) == TYPE_DICTIONARY:
		var s: Dictionary = raw_settings
		for key in SETTING_KEYS:
			if s.has(key):
				out["settings"][key] = bool(s[key])
		var raw_theme: Variant = s.get(THEME_SETTING_KEY, DEFAULT_THEME)
		if typeof(raw_theme) == TYPE_STRING and THEME_VALUES.has(str(raw_theme)):
			out["settings"][THEME_SETTING_KEY] = str(raw_theme)
		else:
			out["settings"][THEME_SETTING_KEY] = DEFAULT_THEME

	var raw_levels: Variant = raw.get("levels", {})
	if typeof(raw_levels) == TYPE_DICTIONARY:
		var levels_in: Dictionary = raw_levels
		for raw_id in levels_in.keys():
			if typeof(raw_id) != TYPE_STRING or str(raw_id) == "":
				warnings.append("ignored invalid level id in save")
				continue
			var raw_rec: Variant = levels_in[raw_id]
			if typeof(raw_rec) != TYPE_DICTIONARY:
				warnings.append("ignored invalid record for level '%s'" % str(raw_id))
				continue
			out["levels"][str(raw_id)] = _normalise_record(raw_rec)
	return out


func _normalise_record(raw: Dictionary) -> Dictionary:
	var rec: Dictionary = _default_level_record()
	rec["solved"] = bool(raw.get("solved", false))
	rec["solvedClean"] = bool(raw.get("solvedClean", false))
	rec["vaulted"] = bool(raw.get("vaulted", false))
	for key in ["bestScore", "bestCleanScore", "bestHintedScore"]:
		var value: Variant = raw.get(key, null)
		if value == null:
			rec[key] = null
		elif _is_integral(value):
			rec[key] = int(value)
		else:
			rec[key] = null
		# best scores cannot be negative
		if rec[key] != null and int(rec[key]) < 0:
			rec[key] = 0
	for key2 in ["rulesVersion", "scoreVersion"]:
		var value2: Variant = raw.get(key2, null)
		if value2 != null and _is_integral(value2):
			rec[key2] = int(value2)
		else:
			rec[key2] = null
	var updated: Variant = raw.get("updatedAt", "")
	rec["updatedAt"] = str(updated) if typeof(updated) == TYPE_STRING else ""
	return rec


func _read_file(read_path: String) -> Dictionary:
	if not FileAccess.file_exists(read_path):
		return {"ok": false, "data": {}, "error": "file not found"}
	var text: String = FileAccess.get_file_as_string(read_path)
	if text == "":
		return {"ok": false, "data": {}, "error": "empty file"}
	var parser := JSON.new()
	var err: int = parser.parse(text)
	if err != OK:
		return {
			"ok": false,
			"data": {},
			"error": "JSON parse error at line %d: %s" % [parser.get_error_line(), parser.get_error_message()],
		}
	if typeof(parser.data) != TYPE_DICTIONARY:
		return {"ok": false, "data": {}, "error": "root must be an object"}
	return {"ok": true, "data": _normalise_json_value(parser.data), "error": ""}


func save() -> bool:
	ensure_loaded()
	var target: String = path
	var tmp: String = path + ".tmp"
	var bak: String = path + ".bak"
	var abs_target: String = ProjectSettings.globalize_path(target)
	var abs_dir: String = abs_target.get_base_dir()
	if not DirAccess.dir_exists_absolute(abs_dir):
		var mk_err: int = DirAccess.make_dir_recursive_absolute(abs_dir)
		if mk_err != OK:
			last_save_ok = false
			return false

	if FileAccess.file_exists(target):
		var old_text: String = FileAccess.get_file_as_string(target)
		if old_text != "":
			var bf: FileAccess = FileAccess.open(bak, FileAccess.WRITE)
			if bf != null:
				bf.store_string(old_text)
				bf.flush()
				bf.close()

	var f: FileAccess = FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		last_save_ok = false
		return false
	f.store_string(JSON.stringify(data, "\t", false) + "\n")
	f.flush()
	f.close()

	var abs_tmp: String = ProjectSettings.globalize_path(tmp)
	var err: int = DirAccess.rename_absolute(abs_tmp, abs_target)
	if err != OK:
		if FileAccess.file_exists(target):
			DirAccess.remove_absolute(abs_target)
		err = DirAccess.rename_absolute(abs_tmp, abs_target)
		if err != OK:
			last_save_ok = false
			return false
	last_save_ok = true
	return true


func get_settings() -> Dictionary:
	ensure_loaded()
	return (data["settings"] as Dictionary).duplicate(true)


func set_setting(key: String, value: Variant) -> bool:
	ensure_loaded()
	var s: Dictionary = data["settings"]
	if key == THEME_SETTING_KEY:
		var theme_value: String = str(value)
		if not THEME_VALUES.has(theme_value):
			return false
		if str(s.get(THEME_SETTING_KEY, DEFAULT_THEME)) == theme_value:
			return true
		s[THEME_SETTING_KEY] = theme_value
		return save()
	if not SETTING_KEYS.has(key):
		return false
	var bool_value: bool = bool(value)
	if bool(s.get(key, true)) == bool_value:
		return true
	s[key] = bool_value
	return save()


func get_level(level_id: String) -> Dictionary:
	ensure_loaded()
	var levels: Dictionary = data["levels"]
	if not levels.has(level_id):
		return _default_level_record()
	return (levels[level_id] as Dictionary).duplicate(true)


func has_level_record(level_id: String) -> bool:
	ensure_loaded()
	return (data["levels"] as Dictionary).has(level_id)


func record_win(level_id: String, score: int, rules_version: int, score_version: int, assisted: bool = false) -> Dictionary:
	ensure_loaded()
	var levels: Dictionary = data["levels"]
	var rec: Dictionary = _default_level_record()
	if levels.has(level_id):
		rec = _normalise_record(levels[level_id])

	# Score bests are only comparable within the same rules/score version.
	var old_rules: Variant = rec.get("rulesVersion", null)
	var old_score: Variant = rec.get("scoreVersion", null)
	if (old_rules != null and int(old_rules) != rules_version) or (old_score != null and int(old_score) != score_version):
		rec["bestScore"] = null
		rec["bestCleanScore"] = null
		rec["bestHintedScore"] = null

	var safe_score: int = max(0, score)
	rec["solved"] = true
	if not assisted:
		rec["solvedClean"] = true
	rec["vaulted"] = false
	if assisted:
		rec["bestHintedScore"] = _max_score(rec.get("bestHintedScore", null), safe_score)
	else:
		rec["bestCleanScore"] = _max_score(rec.get("bestCleanScore", null), safe_score)
	# Clean scores always rank above hinted scores. Keep the separate clean and
	# hinted bests, and let the headline best prefer any clean best.
	var clean_best: Variant = rec.get("bestCleanScore", null)
	var hinted_best: Variant = rec.get("bestHintedScore", null)
	if clean_best != null:
		rec["bestScore"] = int(clean_best)
	elif hinted_best != null:
		rec["bestScore"] = int(hinted_best)
	else:
		rec["bestScore"] = safe_score
	rec["rulesVersion"] = rules_version
	rec["scoreVersion"] = score_version
	rec["updatedAt"] = _now_iso()
	levels[level_id] = rec
	save()
	return rec.duplicate(true)


func set_vaulted(level_id: String, vaulted: bool) -> Dictionary:
	ensure_loaded()
	var levels: Dictionary = data["levels"]
	var rec: Dictionary = _default_level_record()
	if levels.has(level_id):
		rec = _normalise_record(levels[level_id])
	if vaulted and bool(rec.get("solved", false)):
		# Vaulting is only for unsolved levels; solved levels remain solved.
		return rec.duplicate(true)
	rec["vaulted"] = vaulted
	rec["updatedAt"] = _now_iso()
	levels[level_id] = rec
	save()
	return rec.duplicate(true)


func _max_score(existing: Variant, candidate: int) -> int:
	if existing == null or not _is_integral(existing):
		return candidate
	return max(int(existing), candidate)


func _now_iso() -> String:
	if timestamp_provider.is_valid():
		return str(timestamp_provider.call())
	return Time.get_datetime_string_from_system(true) + "Z"


static func _to_int(value: Variant, fallback: int) -> int:
	if _is_integral(value):
		return int(value)
	return fallback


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
