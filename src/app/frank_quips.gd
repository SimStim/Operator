extends RefCounted
## Call Frank localized quip table (the only planned in-game prose).
## JSON data: {"quips": [{"key": "...", "en": "...", "<locale>": "..."}]}
## English is the fallback; additional locale fields can be added without code
## changes. Plain JSON (not Godot CSV translation) keeps the raw table packaged
## in exports and readable by headless tests.

const DEFAULT_PATH: String = "res://data/i18n/frank_quips.json"

var _rows: Array = []  # [{key, text}]
var _next_index: int = 0


func _init(path: String = DEFAULT_PATH, locale: String = "") -> void:
	load_file(path, locale)


func load_file(path: String, locale: String = "") -> bool:
	_rows.clear()
	_next_index = 0
	if not FileAccess.file_exists(path):
		return false
	var text: String = FileAccess.get_file_as_string(path)
	if text == "":
		return false
	var parser := JSON.new()
	if parser.parse(text) != OK or typeof(parser.data) != TYPE_DICTIONARY:
		return false
	var data: Dictionary = parser.data
	var quips_raw: Variant = data.get("quips", [])
	if typeof(quips_raw) != TYPE_ARRAY:
		return false
	var lang: String = locale
	if lang == "":
		lang = TranslationServer.get_locale()
	var short_lang: String = lang.split("_")[0].split("-")[0]
	for raw_row in quips_raw:
		if typeof(raw_row) != TYPE_DICTIONARY:
			continue
		var row: Dictionary = raw_row
		var key: String = str(row.get("key", "")).strip_edges()
		if key == "":
			continue
		var localized: String = str(row.get(short_lang, ""))
		if localized == "":
			localized = str(row.get(lang, ""))
		if localized == "":
			localized = str(row.get("en", ""))
		if localized == "":
			continue
		_rows.append({"key": key, "text": localized})
	return not _rows.is_empty()


func count() -> int:
	return _rows.size()


func quip_at(index: int) -> String:
	if _rows.is_empty():
		return ""
	var safe_idx: int = posmod(index, _rows.size())
	return str((_rows[safe_idx] as Dictionary).get("text", ""))


func key_at(index: int) -> String:
	if _rows.is_empty():
		return ""
	var safe_idx: int = posmod(index, _rows.size())
	return str((_rows[safe_idx] as Dictionary).get("key", ""))


func next_quip() -> String:
	var text: String = quip_at(_next_index)
	if not _rows.is_empty():
		_next_index = (_next_index + 1) % _rows.size()
	return text


func reset_rotation() -> void:
	_next_index = 0
