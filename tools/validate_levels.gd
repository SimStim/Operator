extends SceneTree
## Headless level validator CLI (Milestone 4).
## Usage: godot --headless --path . --script res://tools/validate_levels.gd [-- path ...]
##
## With no path arguments, recursively validates every data/levels/**/*.json
## plus all pack manifests (references, coverage, free/paid superset). With
## paths, validates just those files (still checks level structural/geometry/
## peeling/content bounds/hash/proof/witness/solver budgets).

const LevelValidator = preload("res://src/core/validator.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const LevelPack = preload("res://src/app/level_pack.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const LEVELS_DIR: String = "res://data/levels"
const PACKS_DIR: String = "res://data/packs"


static func collect_level_files(dir_path: String, out: Array[String]) -> void:
	var dir := DirAccess.open(dir_path)
	if dir == null:
		return
	dir.list_dir_begin()
	var fname: String = dir.get_next()
	while fname != "":
		if dir.current_is_dir():
			if not fname.begins_with("."):
				collect_level_files(dir_path.path_join(fname), out)
		elif fname.ends_with(".json"):
			out.append(dir_path.path_join(fname))
		fname = dir.get_next()
	dir.list_dir_end()


func _initialize() -> void:
	var types_res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(types_res["ok"]):
		printerr("vehicle type table error:")
		for err in types_res["errors"]:
			printerr("  - " + str(err))
		quit(1)
		return
	var capacities: Dictionary = types_res["capacities"]

	var paths: Array[String] = []
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.is_empty():
		collect_level_files(LEVELS_DIR, paths)
	else:
		for raw in args:
			var p: String = str(raw)
			if not p.begins_with("res://") and not p.begins_with("/"):
				p = "res://" + p
			paths.append(p)
	paths.sort()

	if paths.is_empty():
		printerr("no level files found")
		quit(1)
		return

	var failures: int = 0
	var level_failures: int = 0
	var validated_ids: Dictionary = {}
	for path in paths:
		var result: Dictionary = LevelValidator.validate_file(path, capacities, {})
		if bool(result["ok"]):
			var warning_suffix: String = ""
			if not (result["warnings"] as Array).is_empty():
				warning_suffix = " warnings=" + str(result["warnings"])
			print("OK   %s  hash=%s%s" % [path, str(result.get("content_hash", "")), warning_suffix])
			if result.get("level", null) != null:
				validated_ids[str(result["level"].id)] = path
		else:
			failures += 1
			level_failures += 1
			print("FAIL %s" % path)
			for err in result["errors"]:
				print("  - " + str(err))

	# Always validate pack manifests (references, coverage, free/paid superset).
	var pack_res: Dictionary = LevelPack.load_all(PACKS_DIR)
	var packs_ok: bool = bool(pack_res.get("ok", false))
	if not packs_ok:
		failures += 1
		print("FAIL pack manifests")
		for err2 in pack_res.get("errors", []):
			print("  - " + str(err2))
	else:
		var packs: Array = pack_res["packs"]
		var pack_by_id: Dictionary = {}
		var covered_ids: Dictionary = {}
		for raw_pack in packs:
			var pack: Dictionary = raw_pack
			var pid: String = str(pack["id"])
			pack_by_id[pid] = pack
			for lid in pack["levels"]:
				covered_ids[str(lid)] = true
				var lpath: String = LEVELS_DIR.path_join(str(lid) + ".json")
				if not FileAccess.file_exists(lpath):
					failures += 1
					print("FAIL pack '%s' references missing level '%s'" % [pid, str(lid)])
		for lid2 in validated_ids.keys():
			if not covered_ids.has(lid2):
				failures += 1
				print("FAIL level '%s' is not referenced by any pack manifest" % str(lid2))
		if pack_by_id.has("free") and pack_by_id.has("paid"):
			var free_levels: Array = pack_by_id["free"]["levels"]
			var paid_levels: Array = pack_by_id["paid"]["levels"]
			for flid in free_levels:
				if not paid_levels.has(flid):
					failures += 1
					print("FAIL paid manifest does not include free level '%s'" % str(flid))
		for raw_pack2 in packs:
			var pack2: Dictionary = raw_pack2
			print("OK   pack %-6s levels=%d  priority=%d" % [
				str(pack2["id"]), (pack2["levels"] as Array).size(), int(pack2.get("priority", 0)),
			])

	print("Validated %d level(s): %d ok, %d failed (pack failures %d)" % [
		paths.size(), paths.size() - level_failures, level_failures, failures - level_failures,
	])
	quit(0 if failures == 0 else 1)
