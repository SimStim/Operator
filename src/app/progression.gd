extends RefCounted
## Progression/unlocking/vault rules over the active catalog + SaveStore.
## Unlocked state is derived (solved OR vaulted clears the path past a level).
## Pure app-layer logic; no core gameplay rules or solver changes.

var catalog: RefCounted = null
var save_store: RefCounted = null


func _init(p_catalog: RefCounted, p_save_store: RefCounted) -> void:
	catalog = p_catalog
	save_store = p_save_store


func record_for(level_id: String) -> Dictionary:
	if save_store == null:
		return {}
	return save_store.get_level(level_id)


func is_solved(level_id: String) -> bool:
	return bool(record_for(level_id).get("solved", false))


func is_vaulted(level_id: String) -> bool:
	var rec: Dictionary = record_for(level_id)
	return bool(rec.get("vaulted", false)) and not bool(rec.get("solved", false))


func solved_clean(level_id: String) -> bool:
	return bool(record_for(level_id).get("solvedClean", false))


func best_score(level_id: String) -> int:
	var rec: Dictionary = record_for(level_id)
	var raw: Variant = rec.get("bestScore", null)
	return int(raw) if raw != null else 0


func is_unlocked(level_id: String) -> bool:
	if catalog == null:
		return false
	var idx: int = catalog.level_index(level_id)
	if idx < 0:
		return false
	# A level that is already solved/vaulted is always selectable (also keeps
	# pre-campaign saves usable when new levels are inserted before old ones).
	if is_solved(level_id) or bool(record_for(level_id).get("vaulted", false)):
		return true
	var entry: Dictionary = catalog.level_entry_at(idx)
	var tier: String = str(entry.get("tier", ""))
	# Each difficulty tier is its own path: its first level is always playable,
	# and later levels unlock sequentially within the same tier.
	for i in range(idx):
		var earlier: Dictionary = catalog.level_entry_at(i)
		if str(earlier.get("tier", "")) != tier:
			continue
		var rec: Dictionary = record_for(str(earlier["id"]))
		if not (bool(rec.get("solved", false)) or bool(rec.get("vaulted", false))):
			return false
	return true


func is_unlocked_index(index: int) -> bool:
	if catalog == null or index < 0 or index >= catalog.count():
		return false
	if index == 0:
		return true
	var entry: Dictionary = catalog.level_entry_at(index)
	return is_unlocked(str(entry["id"]))


func main_path_entries() -> Array:
	## Main level list hides vaulted levels (unsolved vaulted); solved levels
	## remain visible with their solved/best state.
	var out: Array = []
	if catalog == null:
		return out
	for i in range(catalog.count()):
		var entry: Dictionary = catalog.level_entry_at(i)
		var lid: String = str(entry["id"])
		if is_vaulted(lid):
			continue
		out.append(entry)
	return out


func vault_entries() -> Array:
	var out: Array = []
	if catalog == null:
		return out
	for i in range(catalog.count()):
		var entry: Dictionary = catalog.level_entry_at(i)
		var lid: String = str(entry["id"])
		if is_vaulted(lid):
			out.append(entry)
	return out


func vault_count() -> int:
	return vault_entries().size()


func next_after(level_id: String) -> Dictionary:
	## Next non-vaulted level in pack order after level_id (for Next Level).
	## Vaulted levels are never offered automatically.
	if catalog == null:
		return {}
	var idx: int = catalog.level_index(level_id)
	if idx < 0:
		return {}
	for i in range(idx + 1, catalog.count()):
		var entry: Dictionary = catalog.level_entry_at(i)
		if not is_vaulted(str(entry["id"])):
			return entry
	return {}


func first_available_entry() -> Dictionary:
	if catalog == null:
		return {}
	for i in range(catalog.count()):
		var entry: Dictionary = catalog.level_entry_at(i)
		var lid: String = str(entry["id"])
		if not is_vaulted(lid) and is_unlocked(lid):
			return entry
	return {}


func vault_level(level_id: String) -> Dictionary:
	if catalog == null or save_store == null or not catalog.has_level(level_id):
		return {}
	if is_solved(level_id):
		return record_for(level_id)
	return save_store.set_vaulted(level_id, true)
