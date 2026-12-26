extends RefCounted
## Validator tests: valid proof, structural/counts/feed/geometry/hash/solver
## rejection paths and content hash stability.

const LevelDef = preload("res://src/core/level_def.gd")
const Validator = preload("res://src/core/validator.gd")
const Helpers = preload("res://tests/helpers.gd")


static func _raw_example() -> Dictionary:
	var text: String = FileAccess.get_file_as_string(Helpers.EXAMPLE_PATH)
	var parsed: Variant = JSON.parse_string(text)
	return (parsed as Dictionary).duplicate(true)


static func _proof_free_options() -> Dictionary:
	return {
		"check_solver": false,
		"enforce_content_bounds": false,
		"verify_hash": false,
		"require_hash": false,
		"require_solver": false,
	}


static func _single_clear_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "single-clear",
		"title": "Single Clear",
		"tier": "common",
		"colors": ["red"],
		"garage": {"width": 600, "height": 600},
		"feed": {"pattern": [0], "queues": [["red", "red", "red", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 1,
		"vehicles": [
			{
				"id": "v0",
				"type": "car",
				"color": "red",
				"capacity": 4,
				"exitPaths": [],
				"pose": {"x": 300, "y": 300, "angle": 270, "length": 100, "width": 50},
			},
		],
	}
	return Helpers.fill_exit_paths(data)

static func _unwinnable_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "unwinnable-test",
		"title": "Unwinnable Test",
		"tier": "common",
		"colors": ["red", "blue"],
		"garage": {"width": 600, "height": 400},
		"feed": {"pattern": [0], "queues": [["red", "blue", "blue", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 1,
		"vehicles": [
			{
				"id": "r0",
				"type": "t",
				"color": "red",
				"capacity": 2,
				"exitPaths": [],
				"pose": {"x": 150, "y": 100, "angle": 270, "length": 100, "width": 50},
			},
			{
				"id": "b0",
				"type": "t",
				"color": "blue",
				"capacity": 2,
				"exitPaths": [],
				"pose": {"x": 400, "y": 100, "angle": 270, "length": 100, "width": 50},
			},
		],
		"solver": {
			"solvedWithRulesVersion": 2,
			"winnable": true,
			"witness": ["r0", "b0"],
			"solutionCount": "1",
			"solutionCountCapped": false,
			"metrics": {},
		},
	}
	return Helpers.fill_exit_paths(data)

static func run(t) -> void:
	t.begin("validator")
	var caps: Dictionary = Helpers.load_capacities()
	var raw: Dictionary = _raw_example()
	var structural_opts: Dictionary = _proof_free_options()

	# Valid shipped example passes full validation.
	var good: Dictionary = Validator.validate_dict(raw, caps, {})
	t.check(bool(good["ok"]), "valid example passes full validation: " + str(good["errors"]))
	t.eq(good["warnings"], [], "valid example has no warnings")

	# Hash stability: title/id/tier are not gameplay fields.
	var title_changed: Dictionary = raw.duplicate(true)
	title_changed["title"] = "Different Title"
	title_changed["id"] = "other-id"
	title_changed["tier"] = "uncommon"
	var parsed_title: Dictionary = LevelDef.from_dict(title_changed, caps)
	t.check(bool(parsed_title["ok"]), "title/id changed level parses")
	if bool(parsed_title["ok"]):
		t.eq(parsed_title["level"].content_hash(), str(raw["contentHash"]), "contentHash ignores title/id/tier")

	# Gameplay change changes hash.
	var gameplay_changed: Dictionary = raw.duplicate(true)
	gameplay_changed["parkingBays"] = 5
	var parsed_gc: Dictionary = LevelDef.from_dict(gameplay_changed, caps)
	t.check(bool(parsed_gc["ok"]), "gameplay-changed level parses")
	if bool(parsed_gc["ok"]):
		t.check(parsed_gc["level"].content_hash() != str(raw["contentHash"]), "contentHash changes with gameplay data")

	# --- Structural/count/feed rejection paths ---
	var duplicate_color: Dictionary = raw.duplicate(true)
	duplicate_color["colors"].append("red")
	t.check(not bool(Validator.validate_dict(duplicate_color, caps, structural_opts)["ok"]), "rejects duplicate color")

	var bad_type_capacity: Dictionary = raw.duplicate(true)
	bad_type_capacity["vehicles"][0]["capacity"] = 5
	t.check(not bool(Validator.validate_dict(bad_type_capacity, caps, structural_opts)["ok"]), "rejects capacity not matching type table")

	var bad_sum: Dictionary = raw.duplicate(true)
	bad_sum["vehicles"][0]["capacity"] = 5
	var bad_sum_val: Dictionary = Validator.validate_dict(bad_sum, {}, structural_opts)
	t.check(not bool(bad_sum_val["ok"]), "rejects capacity sum mismatch")
	t.check("\n".join(bad_sum_val["errors"]).find("sum of vehicle capacities") >= 0, "capacity sum error message")

	var per_color_mismatch: Dictionary = raw.duplicate(true)
	per_color_mismatch["vehicles"][1]["color"] = "red"
	var pcm_val: Dictionary = Validator.validate_dict(per_color_mismatch, caps, structural_opts)
	t.check(not bool(pcm_val["ok"]), "rejects per-colour capacity/tourist mismatch")
	t.check("\n".join(pcm_val["errors"]).find("does not equal tourist count") >= 0, "per-colour mismatch error")

	var missing_color_listed: Dictionary = raw.duplicate(true)
	missing_color_listed["colors"] = ["red", "green"]
	t.check(not bool(Validator.validate_dict(missing_color_listed, caps, structural_opts)["ok"]), "rejects vehicle/tourist colour missing from colors")

	var unused_color: Dictionary = raw.duplicate(true)
	unused_color["colors"].append("purple")
	t.check(not bool(Validator.validate_dict(unused_color, caps, structural_opts)["ok"]), "rejects listed colour unused")

	var bad_pattern_index: Dictionary = raw.duplicate(true)
	bad_pattern_index["feed"]["pattern"] = [0, 2]
	t.check(not bool(Validator.validate_dict(bad_pattern_index, caps, structural_opts)["ok"]), "rejects out-of-range feed pattern index")

	var empty_pattern: Dictionary = raw.duplicate(true)
	empty_pattern["feed"]["pattern"] = []
	t.check(not bool(Validator.validate_dict(empty_pattern, caps, structural_opts)["ok"]), "rejects empty feed pattern")

	var empty_queue: Dictionary = raw.duplicate(true)
	empty_queue["feed"]["queues"][0] = []
	t.check(not bool(Validator.validate_dict(empty_queue, caps, structural_opts)["ok"]), "rejects empty queue")

	var w_too_large: Dictionary = raw.duplicate(true)
	w_too_large["waitingSlots"] = 100
	t.check(not bool(Validator.validate_dict(w_too_large, caps, structural_opts)["ok"]), "rejects waitingSlots above total tourists")

	var p_zero: Dictionary = raw.duplicate(true)
	p_zero["parkingBays"] = 0
	t.check(not bool(Validator.validate_dict(p_zero, caps, structural_opts)["ok"]), "rejects parkingBays < 1")

	# Frozen content bounds enforced by default for shipped-level validation.
	var bounds_opts: Dictionary = {
		"check_solver": false,
		"verify_hash": false,
		"require_hash": false,
		"require_solver": false,
	}
	var p_low: Dictionary = raw.duplicate(true)
	p_low["parkingBays"] = 3
	var p_low_val: Dictionary = Validator.validate_dict(p_low, caps, bounds_opts)
	t.check(not bool(p_low_val["ok"]), "rejects parkingBays below frozen band")
	t.check("\n".join(p_low_val["errors"]).find("parkingBays 3 is outside") >= 0, "parkingBays lower bound error message")
	var p_high: Dictionary = raw.duplicate(true)
	p_high["parkingBays"] = 8
	var p_high_val: Dictionary = Validator.validate_dict(p_high, caps, bounds_opts)
	t.check(not bool(p_high_val["ok"]), "rejects parkingBays above frozen band")
	t.check("\n".join(p_high_val["errors"]).find("parkingBays 8 is outside") >= 0, "parkingBays upper bound error message")
	var w_low: Dictionary = raw.duplicate(true)
	w_low["waitingSlots"] = 1
	var w_low_val: Dictionary = Validator.validate_dict(w_low, caps, bounds_opts)
	t.check(not bool(w_low_val["ok"]), "rejects waitingSlots below frozen band")
	t.check("\n".join(w_low_val["errors"]).find("waitingSlots 1 is outside") >= 0, "waitingSlots lower bound error message")
	var w_high: Dictionary = raw.duplicate(true)
	w_high["waitingSlots"] = 31
	var w_high_val: Dictionary = Validator.validate_dict(w_high, caps, bounds_opts)
	t.check(not bool(w_high_val["ok"]), "rejects waitingSlots above content band")
	t.check("\n".join(w_high_val["errors"]).find("waitingSlots 31 is outside") >= 0, "waitingSlots upper bound error message")

	var duplicate_vehicle_id: Dictionary = raw.duplicate(true)
	duplicate_vehicle_id["vehicles"][1]["id"] = "v0"
	t.check(not bool(Validator.validate_dict(duplicate_vehicle_id, caps, structural_opts)["ok"]), "rejects duplicate vehicle id")

	var unsupported_rules: Dictionary = raw.duplicate(true)
	unsupported_rules["rulesVersion"] = 3
	t.check(not bool(Validator.validate_dict(unsupported_rules, caps, structural_opts)["ok"]), "rejects unsupported rulesVersion")

	# Initial auto-finish rejection on a structurally valid tiny level.
	var auto_data: Dictionary = _single_clear_data()
	var auto_val: Dictionary = Validator.validate_dict(auto_data, caps, structural_opts)
	t.check(not bool(auto_val["ok"]), "rejects level whose initial state is already auto-finish")
	t.check("\n".join(auto_val["errors"]).find("auto-finish") >= 0, "initial auto-finish error message")

	# --- Hash/proof rejection paths ---
	var stale_hash: Dictionary = raw.duplicate(true)
	stale_hash["contentHash"] = "deadbeef"
	var sh_val: Dictionary = Validator.validate_dict(stale_hash, caps, {})
	t.check(not bool(sh_val["ok"]), "rejects stale contentHash")
	t.check("\n".join(sh_val["errors"]).find("contentHash mismatch") >= 0, "stale hash error message")

	var missing_hash: Dictionary = raw.duplicate(true)
	missing_hash.erase("contentHash")
	var mh_val: Dictionary = Validator.validate_dict(missing_hash, caps, {})
	t.check(not bool(mh_val["ok"]), "rejects missing contentHash")
	t.check("\n".join(mh_val["errors"]).find("missing contentHash") >= 0, "missing hash error message")

	var missing_solver: Dictionary = raw.duplicate(true)
	missing_solver.erase("solver")
	var ms_val: Dictionary = Validator.validate_dict(missing_solver, caps, {})
	t.check(not bool(ms_val["ok"]), "rejects missing solver proof")
	t.check("\n".join(ms_val["errors"]).find("missing solver metadata") >= 0, "missing solver error message")

	var wrong_solver_rules: Dictionary = raw.duplicate(true)
	wrong_solver_rules["solver"]["solvedWithRulesVersion"] = 3
	t.check(not bool(Validator.validate_dict(wrong_solver_rules, caps, {})["ok"]), "rejects wrong solvedWithRulesVersion")

	var false_winnable: Dictionary = raw.duplicate(true)
	false_winnable["solver"]["winnable"] = false
	t.check(not bool(Validator.validate_dict(false_winnable, caps, {})["ok"]), "rejects solver.winnable false")

	var stale_count: Dictionary = raw.duplicate(true)
	stale_count["solver"]["solutionCount"] = "2"
	var sc_val: Dictionary = Validator.validate_dict(stale_count, caps, {})
	t.check(not bool(sc_val["ok"]), "rejects stale solutionCount")
	t.check("\n".join(sc_val["errors"]).find("solutionCount stored") >= 0, "stale count error message")

	var stale_capped: Dictionary = raw.duplicate(true)
	stale_capped["solver"]["solutionCountCapped"] = true
	t.check(not bool(Validator.validate_dict(stale_capped, caps, {})["ok"]), "rejects stale solutionCountCapped")

	var stale_metric: Dictionary = raw.duplicate(true)
	stale_metric["solver"]["metrics"]["reachableStates"] = 999
	var sm_val: Dictionary = Validator.validate_dict(stale_metric, caps, {})
	t.check(not bool(sm_val["ok"]), "rejects stale metric value")
	t.check("\n".join(sm_val["errors"]).find("metrics.reachableStates") >= 0, "stale metric error message")

	var missing_metric: Dictionary = raw.duplicate(true)
	missing_metric["solver"]["metrics"].erase("autoFinishStates")
	var mm_val: Dictionary = Validator.validate_dict(missing_metric, caps, {})
	t.check(not bool(mm_val["ok"]), "rejects missing metric key")
	t.check("\n".join(mm_val["errors"]).find("metrics missing 'autoFinishStates'") >= 0, "missing metric error message")

	var bad_witness: Dictionary = raw.duplicate(true)
	bad_witness["solver"]["witness"] = ["v0", "v2", "v1", "v3"]
	var bw_val: Dictionary = Validator.validate_dict(bad_witness, caps, {})
	t.check(not bool(bw_val["ok"]), "rejects illegal witness order")
	t.check("\n".join(bw_val["errors"]).find("witness rejected") >= 0, "illegal witness error message")

	var short_witness: Dictionary = raw.duplicate(true)
	short_witness["solver"]["witness"] = ["v0", "v1"]
	var sw_val: Dictionary = Validator.validate_dict(short_witness, caps, {})
	t.check(not bool(sw_val["ok"]), "rejects incomplete witness")
	t.check("\n".join(sw_val["errors"]).find("did not end in WIN") >= 0, "incomplete witness error message")

	# Unwinnable structurally-valid level with fabricated proof is rejected.
	var unwinnable: Dictionary = _unwinnable_data()
	var uw_val: Dictionary = Validator.validate_dict(unwinnable, {}, {
		"check_solver": true,
		"require_solver": true,
		"verify_hash": false,
		"require_hash": false,
		"enforce_content_bounds": false,
	})
	t.check(not bool(uw_val["ok"]), "rejects unwinnable level")
	t.check("\n".join(uw_val["errors"]).find("not winnable") >= 0, "unwinnable error message")

	# Nonexistent path rejected cleanly by validate_file.
	var missing_file: Dictionary = Validator.validate_file("res://data/levels/does-not-exist.json", caps, {})
	t.check(not bool(missing_file["ok"]), "validate_file rejects missing file")
