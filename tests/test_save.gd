extends RefCounted
## SaveStore tests: defaults/migration, atomic roundtrip, backup fallback,
## clean/hinted bests, vault flags and settings persistence.

const SaveStore = preload("res://src/app/save_store.gd")


static func _remove(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	for suffix in ["", ".tmp", ".bak"]:
		var p: String = abs_path + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


static func _fixed_clock() -> Callable:
	return func() -> String: return "2026-12-25T10:00:00Z"


static func run(t) -> void:
	t.begin("save")
	var base: String = "user://test_save_%d" % OS.get_process_id()
	var path: String = base + ".json"
	_remove(path)

	var store = SaveStore.new(path, _fixed_clock())
	var loaded: Dictionary = store.load_save()
	t.eq(int(loaded["saveVersion"]), SaveStore.SAVE_VERSION, "fresh load saveVersion")
	t.eq(bool(loaded["settings"]["sound"]), true, "default sound setting true")
	t.eq(bool(loaded["settings"]["music"]), true, "default music setting true")
	t.eq(bool(loaded["settings"]["autoPlay"]), true, "default auto play on idle setting true")
	t.eq(str(loaded["settings"]["theme"]), "system", "default theme setting system")
	t.eq((loaded["levels"] as Dictionary).size(), 0, "fresh load has no level records")
	t.check(store.warnings.size() >= 1, "fresh load records a warning")

	var rec: Dictionary = store.record_win("test-level-a", 1200, 2, 1, false)
	t.eq(bool(rec["solved"]), true, "clean win marks solved")
	t.eq(bool(rec["solvedClean"]), true, "clean win marks solvedClean")
	t.eq(bool(rec["vaulted"]), false, "clean win clears vaulted")
	t.eq(int(rec["bestScore"]), 1200, "clean win stores bestScore")
	t.eq(int(rec["bestCleanScore"]), 1200, "clean win stores bestCleanScore")
	t.eq(rec["bestHintedScore"], null, "clean win leaves hinted best empty")
	t.eq(str(rec["updatedAt"]), "2026-12-25T10:00:00Z", "record timestamp provider")
	t.eq(int(rec["rulesVersion"]), 2, "record stores rulesVersion")
	t.eq(int(rec["scoreVersion"]), 1, "record stores scoreVersion")
	t.check(not FileAccess.file_exists(path + ".tmp"), "atomic save leaves no tmp file")

	# Lower clean score does not overwrite best; hinted score is stored separately.
	var lower: Dictionary = store.record_win("test-level-a", 900, 2, 1, false)
	t.eq(int(lower["bestScore"]), 1200, "lower clean score keeps best")
	t.eq(int(lower["bestCleanScore"]), 1200, "lower clean score keeps clean best")
	var hinted: Dictionary = store.record_win("test-level-a", 950, 2, 1, true)
	t.eq(int(hinted["bestScore"]), 1200, "lower hinted score keeps overall best")
	t.eq(int(hinted["bestCleanScore"]), 1200, "hinted win keeps clean best")
	t.eq(int(hinted["bestHintedScore"]), 950, "hinted win stores hinted best")
	t.eq(bool(hinted["solvedClean"]), true, "hinted win preserves prior solvedClean")
	var hinted_only: Dictionary = store.record_win("test-level-b", 600, 2, 1, true)
	t.eq(bool(hinted_only["solved"]), true, "hinted win marks solved")
	t.eq(bool(hinted_only["solvedClean"]), false, "hinted-only win not solvedClean")
	t.eq(int(hinted_only["bestHintedScore"]), 600, "hinted-only win stores hinted best")
	t.eq(hinted_only["bestCleanScore"], null, "hinted-only win leaves clean best empty")

	# Settings are saved atomically and survive reload.
	t.check(store.set_setting("music", false), "music setting toggle saves")
	t.eq(store.set_setting("voice", true), false, "unknown setting rejected")
	t.check(store.set_setting("sound", false), "sound setting toggle saves")
	t.check(store.set_setting("autoPlay", false), "auto play setting toggle saves")
	t.check(store.set_setting("theme", "dark"), "theme setting saves")
	t.eq(store.set_setting("theme", "sepia"), false, "invalid theme rejected")
	var reloaded = SaveStore.new(path, _fixed_clock())
	var data2: Dictionary = reloaded.load_save()
	t.eq(bool(data2["settings"]["music"]), false, "music setting persisted")
	t.eq(bool(data2["settings"]["sound"]), false, "sound setting persisted")
	t.eq(bool(data2["settings"]["autoPlay"]), false, "auto play setting persisted")
	t.eq(str(data2["settings"]["theme"]), "dark", "theme setting persisted")
	var rec2: Dictionary = reloaded.get_level("test-level-a")
	t.eq(bool(rec2["solved"]), true, "solved status persisted")
	t.eq(int(rec2["bestScore"]), 1200, "best score persisted")
	t.eq(int(rec2["bestCleanScore"]), 1200, "clean best persisted")
	t.eq(int(rec2["bestHintedScore"]), 950, "hinted best persisted")
	t.eq(reloaded.get_level("missing-level")["bestScore"], null, "missing level returns defaults")
	t.check(FileAccess.file_exists(path + ".bak"), "backup file kept for recovery")

	# Vault flag: only unsolved levels; winning from vault clears it.
	var vault_store = SaveStore.new(base + "_vault.json", _fixed_clock())
	_remove(base + "_vault.json")
	vault_store.load_save()
	var vr: Dictionary = vault_store.set_vaulted("test-level-a", true)
	t.eq(bool(vr["vaulted"]), true, "vaulted flag set")
	t.eq(bool(vr["solved"]), false, "vaulting does not solve")
	t.eq(vr["bestScore"], null, "vaulting yields no score")
	var vr_win: Dictionary = vault_store.record_win("test-level-a", 1000, 2, 1, false)
	t.eq(bool(vr_win["vaulted"]), false, "winning from vault removes vault flag")
	t.eq(bool(vr_win["solved"]), true, "winning from vault solves")
	var vr_solved_vault: Dictionary = vault_store.set_vaulted("test-level-a", true)
	t.eq(bool(vr_solved_vault["vaulted"]), false, "solved level cannot be vaulted")
	_remove(base + "_vault.json")

	# Corrupt main save falls back to backup written on the previous save.
	var bak_path: String = base + "_bak.json"
	_remove(bak_path)
	var bstore = SaveStore.new(bak_path, _fixed_clock())
	bstore.load_save()
	bstore.record_win("test-level-a", 1000, 2, 1, false)
	bstore.record_win("test-level-a", 1400, 2, 1, false)
	var f: FileAccess = FileAccess.open(bak_path, FileAccess.WRITE)
	f.store_string("{corrupt json")
	f.close()
	var recovered = SaveStore.new(bak_path, _fixed_clock())
	var rdata: Dictionary = recovered.load_save()
	t.check(recovered.warnings.size() >= 1, "corrupt main records warning")
	t.eq(int(rdata["levels"]["test-level-a"]["bestScore"]), 1000, "corrupt main recovers previous backup")
	# Corrupt backup too -> clean save, never crash.
	var bf: FileAccess = FileAccess.open(bak_path + ".bak", FileAccess.WRITE)
	bf.store_string("not json")
	bf.close()
	var clean_recover = SaveStore.new(bak_path, _fixed_clock())
	var cdata: Dictionary = clean_recover.load_save()
	t.eq((cdata["levels"] as Dictionary).size(), 0, "both corrupt starts clean without crash")
	_remove(bak_path)

	# Migration fills defaults and ignores unknown legacy fields.
	var mig_path: String = base + "_mig.json"
	_remove(mig_path)
	var legacy: Dictionary = {
		"saveVersion": 0,
		"settings": {"sound": false},
		"levels": {
			"test-level-b": {
				"solved": true,
				"vaulted": false,
				"bestScore": 1500,
				"legacyExtra": "ignored",
			},
		},
		"legacyTopLevel": true,
	}
	var mf: FileAccess = FileAccess.open(mig_path, FileAccess.WRITE)
	mf.store_string(JSON.stringify(legacy))
	mf.close()
	var mstore = SaveStore.new(mig_path, _fixed_clock())
	var mdata: Dictionary = mstore.load_save()
	t.eq(int(mdata["saveVersion"]), SaveStore.SAVE_VERSION, "migration updates saveVersion")
	t.eq(bool(mdata["settings"]["sound"]), false, "migration preserves set setting")
	t.eq(bool(mdata["settings"]["music"]), true, "migration fills missing setting default")
	t.eq(bool(mdata["settings"]["autoPlay"]), true, "migration defaults auto play on idle to on")
	t.eq(str(mdata["settings"]["theme"]), "system", "migration defaults theme to system")
	var mrec: Dictionary = mdata["levels"]["test-level-b"]
	t.eq(int(mrec["bestScore"]), 1500, "migration preserves best score")
	t.eq(mrec["bestHintedScore"], null, "migration fills missing hinted best")
	t.check(not mrec.has("legacyExtra"), "migration drops unknown fields")
	t.check(not mdata.has("legacyTopLevel"), "migration drops unknown top-level fields")
	_remove(mig_path)

	# Rules/score version change resets incomparable bests.
	var ver_path: String = base + "_ver.json"
	_remove(ver_path)
	var vstore = SaveStore.new(ver_path, _fixed_clock())
	vstore.load_save()
	vstore.record_win("test-level-a", 2000, 2, 1, false)
	var vnew: Dictionary = vstore.record_win("test-level-a", 500, 3, 1, false)
	t.eq(int(vnew["bestScore"]), 500, "rules version change resets bestScore")
	t.eq(int(vnew["bestCleanScore"]), 500, "rules version change resets clean best")
	t.eq(vnew["bestHintedScore"], null, "rules version change clears old hinted best")
	_remove(ver_path)
