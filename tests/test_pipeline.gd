extends RefCounted
## M4 pipeline/verification tests: generator budget/target rejection, proof
## writing, corrupt/missing witness or hash rejection, campaign spec coverage.

const LevelPipeline = preload("res://tools/level_pipeline.gd")
const Validator = preload("res://src/core/validator.gd")
const LevelPack = preload("res://src/app/level_pack.gd")
const ContentBounds = preload("res://src/core/content_bounds.gd")

const SPECS_PATH: String = "res://tools/campaign_specs.json"


static func _load_campaign_specs() -> Array:
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(SPECS_PATH)) != OK:
		return []
	return (parser.data as Dictionary).get("levels", [])


static func _cleanup(path: String) -> void:
	var abs_path: String = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(abs_path):
		DirAccess.remove_absolute(abs_path)


static func run(t) -> void:
	t.begin("pipeline")
	var caps: Dictionary = LevelPipeline.load_capacities()
	t.check(not caps.is_empty(), "pipeline loads frozen vehicle types")
	var specs: Array = _load_campaign_specs()
	t.check(specs.size() == 18, "campaign spec file has 18 generated + 2 existing levels")
	var spec_lookup: Dictionary = {}
	for raw_spec in specs:
		var spec: Dictionary = raw_spec
		spec_lookup[str(spec["id"])] = spec
		t.check(not spec.has("geometry"), "level spec uses individual placement (no grouped geometry): %s" % str(spec["id"]))
		var path: String = "res://data/levels/%s.json" % str(spec["id"])
		t.check(FileAccess.file_exists(path), "generated level exists: %s" % str(spec["id"]))
		# Every campaign level matches its spec tier/id and validates fully.
		var val: Dictionary = Validator.validate_file(path, caps, {})
		t.check(bool(val.get("ok", false)), "campaign level validates: %s %s" % [str(spec["id"]), str(val.get("errors", []))])
		if bool(val.get("ok", false)):
			t.eq(val["level"].tier, str(spec["tier"]), "level tier matches campaign spec: %s" % str(spec["id"]))
			var m: Dictionary = val["level"].solver_metadata.get("metrics", {})
			var reach: int = int(m.get("reachableStates", 0))
			t.check(reach <= ContentBounds.max_reachable_states(val["level"].tier), "level within tier solver budget: %s" % str(spec["id"]))
			if str(spec["tier"]) != "tutorial":
				t.check(int(m.get("losingStates", 0)) > 0, "non-tutorial level has losing states: %s" % str(spec["id"]))
			var lq: Dictionary = LevelPipeline.layout_quality(val["level"])
			var nveh: int = val["level"].vehicles.size()
			t.check(int(lq.get("distinctAngles", 0)) >= max(5, nveh - 2), "buses individually placed with arbitrary angles: %s (%d/%d)" % [str(spec["id"]), int(lq.get("distinctAngles", 0)), nveh])
			t.check(int(lq.get("initialUnblocked", 99)) <= 4, "level starts with most buses blocked: %s" % str(spec["id"]))
			var min_disp: int = int(lq.get("minDispatchesBeforeAllUnblocked", 0))
			var tier_name: String = str(spec["tier"])
			t.check(min_disp >= (4 if tier_name == "tutorial" else 5), "auto-finish cannot trigger after only 2-4 clicks: %s (min %d)" % [str(spec["id"]), min_disp])
			t.check(nveh >= (8 if tier_name == "tutorial" else (10 if tier_name == "easy" else 16)), "level has more buses: %s" % str(spec["id"]))
			var total_tourists: int = val["level"].feed_stream.size()
			t.check(total_tourists >= 24, "level has longer tourist feed: %s (%d)" % [str(spec["id"]), total_tourists])
			if tier_name == "medium" or tier_name == "hard":
				t.check(min_disp >= 8, "medium/hard auto-finish delayed: %s (min %d)" % [str(spec["id"]), min_disp])
				t.check(int(m.get("losingStates", 0)) >= 250, "medium/hard has many losing states: %s" % str(spec["id"]))
				t.check(int(m.get("trapStates", 0)) >= 80, "medium/hard has many trap states: %s (%d)" % [str(spec["id"]), int(m.get("trapStates", 0))])
				t.check(int(m.get("forcedStates", 0)) >= 35, "medium/hard has forced decisions: %s" % str(spec["id"]))
			if tier_name == "hard":
				t.check(int(m.get("losingStates", 0)) >= 800, "hard has high losing-state density: %s (%d)" % [str(spec["id"]), int(m.get("losingStates", 0))])
				t.check(int(m.get("trapStates", 0)) >= 300, "hard has high trap-state density: %s (%d)" % [str(spec["id"]), int(m.get("trapStates", 0))])
				t.check(int(m.get("forcedStates", 0)) >= 400, "hard has many forced decisions: %s (%d)" % [str(spec["id"]), int(m.get("forcedStates", 0))])

	# Over-budget candidate rejected before full solving.
	var first_spec: Dictionary = specs[0]
	var tiny_budget: Dictionary = LevelPipeline.generate_candidate(first_spec, {
		"capacities": caps,
		"max_seeds": 1,
		"max_reachable_states": 2,
	})
	t.check(not bool(tiny_budget.get("ok", true)), "over-budget candidate is rejected")
	var rej: Dictionary = tiny_budget.get("rejections", {})
	t.check(rej.has("over_budget"), "over-budget rejection recorded reason over_budget: " + str(rej))

	# Off-target candidate rejected (solution count filter).
	var off_target: Dictionary = LevelPipeline.generate_candidate(first_spec, {
		"capacities": caps,
		"max_seeds": 1,
		"target": {"maxSolutions": 0},
	})
	t.check(not bool(off_target.get("ok", true)), "off-target candidate is rejected")
	var rej2: Dictionary = off_target.get("rejections", {})
	var target_rejected: bool = false
	for key in rej2.keys():
		if str(key).find("target:") == 0:
			target_rejected = true
	t.check(target_rejected, "target rejection recorded: " + str(rej2))

	# Generate one candidate and write/verify a temporary proof file, then corrupt it.
	var cand: Dictionary = LevelPipeline.generate_candidate(first_spec, {"capacities": caps, "max_seeds": 2})
	t.check(bool(cand.get("ok", false)), "first campaign spec candidate generates")
	if bool(cand.get("ok", false)):
		var tmp_path: String = "user://test_pipeline_%d.json" % OS.get_process_id()
		_cleanup(tmp_path)
		t.check(LevelPipeline.write_level_file(cand, tmp_path), "pipeline writes proof file")
		var valid: Dictionary = Validator.validate_file(tmp_path, caps, {})
		t.check(bool(valid.get("ok", false)), "written level validates: " + str(valid.get("errors", [])))
		# Corrupt witness in file -> validator rejects.
		var raw: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(tmp_path))
		raw["contentHash"] = "deadbeef"
		var bad_hash: Dictionary = Validator.validate_dict(raw, caps, {"check_solver": false, "require_solver": false, "require_hash": true})
		t.check(not bool(bad_hash.get("ok", true)), "corrupt contentHash rejected")
		var raw2: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(tmp_path))
		raw2["solver"].erase("witness")
		var bad_witness: Dictionary = Validator.validate_dict(raw2, caps, {})
		t.check(not bool(bad_witness.get("ok", true)), "missing witness rejected")
		t.check("\n".join(bad_witness.get("errors", [])).find("witness") >= 0, "missing witness error message")
		var raw3: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(tmp_path))
		raw3["vehicles"][0]["pose"]["x"] = -999
		var bad_geom: Dictionary = Validator.validate_dict(raw3, caps, {"check_solver": false, "verify_hash": false, "require_hash": false, "require_solver": false})
		t.check(not bool(bad_geom.get("ok", true)), "out-of-bounds/corrupted level rejected")
		_cleanup(tmp_path)

	# Pack manifests cover every shipped level exactly once and paid supersets free.
	var packs_res: Dictionary = LevelPack.load_all()
	t.check(bool(packs_res.get("ok", false)), "pack manifests load")
	var free_pack: Dictionary = {}
	var paid_pack: Dictionary = {}
	for p in packs_res.get("packs", []):
		if str(p["id"]) == "free":
			free_pack = p
		elif str(p["id"]) == "paid":
			paid_pack = p
	t.check(not free_pack.is_empty() and (free_pack["levels"] as Array).size() == 18, "free manifest lists 18 levels")
	t.check(not paid_pack.is_empty() and (paid_pack["levels"] as Array).size() == 18, "paid manifest lists 18 levels")
	t.check(int(paid_pack.get("priority", 0)) > int(free_pack.get("priority", 0)), "paid manifest has higher active priority than free")
	if not free_pack.is_empty() and not paid_pack.is_empty():
		for lid in free_pack["levels"]:
			t.check((paid_pack["levels"] as Array).has(lid), "paid manifest superset includes %s" % str(lid))
