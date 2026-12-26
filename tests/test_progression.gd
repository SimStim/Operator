extends RefCounted
## M4 catalog/progression tests: pack manifests, derived unlocking, Vault
## hiding/skipping/removal, Next Level order and save persistence.

const SaveStore = preload("res://src/app/save_store.gd")
const LevelCatalog = preload("res://src/app/level_catalog.gd")
const Progression = preload("res://src/app/progression.gd")

const LEVEL_ORDER: Array[String] = [
	"level-0001", "level-0002", "level-0003", "level-0004", "level-0005",
	"level-0006", "level-0007", "level-0008", "level-0009", "level-0010",
	"level-0011", "level-0012", "level-0013", "level-0014", "level-0015",
	"level-0016", "level-0017", "level-0018", "level-0019", "level-0020",
	"level-0021", "level-0022", "level-0023", "level-0024", "level-0025",
]


static func _cleanup(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	for suffix in ["", ".tmp", ".bak"]:
		var p: String = abs_path + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func run(t) -> void:
	t.begin("progression")
	var catalog = LevelCatalog.new()
	t.check(catalog.ok, "active catalog loads: " + str(catalog.errors))
	t.eq(catalog.pack_id, "paid", "source tree selects highest-priority paid manifest")
	t.eq(catalog.count(), 25, "catalog has 25 campaign levels")
	for i in range(LEVEL_ORDER.size()):
		var entry: Dictionary = catalog.level_entry_at(i)
		t.eq(str(entry.get("id", "")), LEVEL_ORDER[i], "catalog order entry %d" % i)
		t.check(FileAccess.file_exists(str(entry.get("path", ""))), "catalog entry file exists: %s" % LEVEL_ORDER[i])
	var tier_counts: Dictionary = {}
	for i2 in range(catalog.count()):
		var e2: Dictionary = catalog.level_entry_at(i2)
		tier_counts[str(e2["tier"])] = int(tier_counts.get(str(e2["tier"]), 0)) + 1
	t.eq(int(tier_counts.get("common", 0)), 5, "catalog has 5 common levels")
	t.eq(int(tier_counts.get("uncommon", 0)), 5, "catalog has 5 uncommon levels")
	t.eq(int(tier_counts.get("rare", 0)), 5, "catalog has 5 rare levels")
	t.eq(int(tier_counts.get("epic", 0)), 5, "catalog has 5 epic levels")
	t.eq(int(tier_counts.get("legendary", 0)), 5, "catalog has 5 legendary levels")
	var free_cat = LevelCatalog.new("free")
	t.check(free_cat.ok, "free pack catalog loads")
	t.eq(free_cat.pack_id, "free", "free override selects free manifest")
	t.eq(free_cat.count(), 25, "free pack has all 25 levels")
	var bad_cat = LevelCatalog.new("does-not-exist")
	t.check(not bad_cat.ok, "unknown pack override fails cleanly")

	var base: String = "user://test_progression_%d" % OS.get_process_id()
	var path: String = base + ".json"
	_cleanup(path)
	var store = SaveStore.new(path)
	store.load_save()
	var prog = Progression.new(catalog, store)
	t.check(prog.is_unlocked("level-0001"), "first level initially unlocked")
	t.check(not prog.is_unlocked("level-0002"), "second level initially locked")
	t.check(prog.is_unlocked("level-0006"), "first Uncommon level always unlocked")
	t.check(prog.is_unlocked("level-0011"), "first Rare level always unlocked")
	t.check(prog.is_unlocked("level-0016"), "first Epic level always unlocked")
	t.check(prog.is_unlocked("level-0021"), "first Legendary level always unlocked")
	# Pre-campaign save compatibility: a solved level stays selectable even if
	# earlier newly-inserted levels are unsolved.
	store.record_win("level-0004", 500, 2, 1, false)
	t.check(prog.is_unlocked("level-0004"), "already-solved level remains selectable")
	t.check(not prog.is_unlocked("level-0005"), "levels after gaps stay locked")
	t.check(not prog.is_unlocked("level-0023"), "later Legendary levels initially locked")
	t.eq(prog.main_path_entries().size(), 25, "explorer initially lists all 25 levels")
	t.eq(prog.vault_count(), 0, "vault initially empty")
	t.eq(str(prog.next_after("level-0001").get("id", "")), "level-0002", "next after first is level-0002")
	t.eq(str(prog.first_available_entry().get("id", "")), "level-0001", "first available entry")

	# Win unlocks next level and records solved/best.
	store.record_win("level-0001", 1200, 2, 1, false)
	t.check(prog.is_solved("level-0001"), "win records solved")
	t.check(prog.is_unlocked("level-0002"), "winning unlocks next level")
	t.check(not prog.is_unlocked("level-0003"), "unlocking is sequential")
	t.eq(prog.best_score("level-0001"), 1200, "best score exposed to progression")

	# Vaulting an unsolved level keeps it visible in the explorer (marked and
	# non-selectable), skips it for progression, and leaves it unsolved.
	var vrec: Dictionary = prog.vault_level("level-0002")
	t.eq(bool(vrec.get("vaulted", false)), true, "vaulting sets vaulted flag")
	t.eq(bool(vrec.get("solved", true)), false, "vaulting does not mark solved")
	t.check(prog.is_vaulted("level-0002"), "progression reports vaulted")
	t.check(not prog.is_solved("level-0002"), "vaulted level not solved")
	t.check(prog.is_unlocked("level-0003"), "vaulting makes next level available")
	var main_ids: Array[String] = []
	for e3 in prog.main_path_entries():
		main_ids.append(str(e3["id"]))
	t.check(main_ids.has("level-0002"), "explorer keeps vaulted level visible")
	t.eq(main_ids.size(), 25, "explorer still lists all 25 levels")
	var vault_ids: Array[String] = []
	for e4 in prog.vault_entries():
		vault_ids.append(str(e4["id"]))
	t.eq(vault_ids, ["level-0002"], "vault screen lists only vaulted level")
	t.eq(prog.vault_count(), 1, "vault count/badge")
	t.eq(str(prog.next_after("level-0001").get("id", "")), "level-0003", "next_after skips vaulted level")
	t.eq(str(prog.next_after("level-0002").get("id", "")), "level-0003", "next after vaulted moves onward")
	var bad_vault: Dictionary = prog.vault_level("not-a-level")
	t.check(bad_vault.is_empty(), "vault unknown level rejected")

	# Solving from the Vault marks solved and removes it from the Vault.
	store.record_win("level-0002", 1000, 2, 1, false)
	t.check(not prog.is_vaulted("level-0002"), "winning from vault removes vault flag")
	t.check(prog.is_solved("level-0002"), "winning from vault solves level")
	t.eq(prog.vault_count(), 0, "vault empty after solving")
	t.check(prog.main_path_entries().size() == 25, "explorer still lists all 25 levels after solving")
	# Solved levels cannot be vaulted.
	var solved_vault: Dictionary = prog.vault_level("level-0002")
	t.eq(bool(solved_vault.get("vaulted", true)), false, "solved level cannot be vaulted")

	# Save/reload persistence of vaulted + solved state.
	store.set_vaulted("level-0003", true)
	store.set_setting("sound", false)
	var store2 = SaveStore.new(path)
	store2.load_save()
	var prog2 = Progression.new(catalog, store2)
	t.check(prog2.is_vaulted("level-0003"), "vaulted state persists across reload")
	t.check(prog2.is_solved("level-0001"), "solved state persists across reload")
	t.check(not bool(store2.get_settings()["sound"]), "settings persist across reload")
	t.eq(prog2.vault_count(), 1, "vault count persists")

	# All remaining unsolved levels vaulted: explorer still lists everything.
	for i3 in range(catalog.count()):
		var lid: String = str(catalog.level_entry_at(i3)["id"])
		if not prog2.is_solved(lid):
			store2.set_vaulted(lid, true)
	t.eq(prog2.vault_count(), 22, "all remaining unsolved levels vaulted")
	t.eq(prog2.main_path_entries().size(), 25, "explorer keeps all levels visible")
	t.check(prog2.next_after("level-0025").is_empty(), "no next level after last")
	t.check(catalog.has_level("level-0025"), "vault still has level entries")
	_cleanup(path)
