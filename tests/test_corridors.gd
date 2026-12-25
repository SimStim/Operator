extends RefCounted
## Oriented garage geometry tests (rulesVersion 2): arbitrary angles, rotated
## footprints, sweep blockers, peeling, validation and blocked feedback.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Trig = preload("res://src/core/trig_table.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Validator = preload("res://src/core/validator.gd")
const Helpers = preload("res://tests/helpers.gd")

const STRUCTURAL_ONLY: Dictionary = {
	"check_solver": false,
	"enforce_content_bounds": false,
	"verify_hash": false,
	"require_hash": false,
	"require_solver": false,
}


static func _base_vehicle(id: String, color: String, capacity: int, x: int, y: int, angle: int, length: int, width: int) -> Dictionary:
	return {
		"id": id,
		"type": "test",
		"color": color,
		"capacity": capacity,
		"exitPaths": [],
		"pose": {"x": x, "y": y, "angle": angle, "length": length, "width": width},
	}


static func _line137_data() -> Dictionary:
	# Four buses along angle 137°, spaced 200 design units apart (length 120, width 50).
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "oriented-line",
		"title": "Oriented Line",
		"tier": "tutorial",
		"colors": ["red"],
		"garage": {"width": 2000, "height": 2000},
		"feed": {"pattern": [0], "queues": [["red", "red", "red", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 1,
		"vehicles": [
			_base_vehicle("c0", "red", 1, 1000, 1000, 137, 120, 50),
			_base_vehicle("c1", "red", 1, 854, 1136, 137, 120, 50),
			_base_vehicle("c2", "red", 1, 708, 1272, 137, 120, 50),
			_base_vehicle("c3", "red", 1, 562, 1408, 137, 120, 50),
		],
	}
	return Helpers.fill_exit_paths(data)


static func _side_offset_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "side-offset",
		"title": "Side Offset",
		"tier": "tutorial",
		"colors": ["red"],
		"garage": {"width": 1000, "height": 1000},
		"feed": {"pattern": [0], "queues": [["red", "red", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 1,
		"vehicles": [
			_base_vehicle("c0", "red", 1, 300, 300, 0, 100, 40),
			_base_vehicle("c1", "red", 1, 600, 300, 0, 100, 40),
			_base_vehicle("c2", "red", 1, 600, 700, 0, 100, 40),
		],
	}
	return Helpers.fill_exit_paths(data)


static func _mutual_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "mutual-block",
		"title": "Mutual Block",
		"tier": "tutorial",
		"colors": ["red", "blue"],
		"garage": {"width": 1000, "height": 1000},
		"feed": {"pattern": [0], "queues": [["red", "blue"]]},
		"waitingSlots": 1,
		"parkingBays": 1,
		"vehicles": [
			_base_vehicle("a", "red", 1, 400, 500, 0, 100, 40),
			_base_vehicle("b", "blue", 1, 600, 500, 180, 100, 40),
		],
	}
	return Helpers.fill_exit_paths(data)


static func run(t) -> void:
	t.begin("corridors")

	# Trig table sanity and deterministic heading convention.
	t.check(Geometry.all_angles_valid(), "trig table has 360 entries")
	t.eq(Trig.COS.size(), 360, "cos table size")
	t.eq(Trig.SIN.size(), 360, "sin table size")
	t.eq(Trig.cos_fp(0), Geometry.TRIG_SCALE, "cos 0° = +1")
	t.eq(Trig.sin_fp(90), Geometry.TRIG_SCALE, "sin 90° = +1 (screen down/clockwise)")
	t.eq(Trig.cos_fp(180), -Geometry.TRIG_SCALE, "cos 180° = -1")
	t.eq(Trig.sin_fp(270), -Geometry.TRIG_SCALE, "sin 270° = -1 (screen up)")
	t.eq(Trig.cos_fp(-1), Trig.cos_fp(359), "trig wraps angles")

	# Example level: migrated oriented vertical chain keeps blocker graph.
	var example = Helpers.load_example()
	t.check(example != null, "example parses")
	if example != null:
		var expected_paths: Array = [[], ["v0"], ["v0", "v1"], ["v0", "v1", "v2"]]
		for i in range(4):
			t.arr_eq(example.vehicles[i].exit_paths, expected_paths[i], "sample %s exitPaths" % example.vehicles[i].id)
		for i in range(4):
			t.arr_eq(Geometry.forward_blocker_ids(example, i), expected_paths[i], "sample %s geometry derivation" % example.vehicles[i].id)
			t.arr_eq(Helpers.brute_forward_blocker_ids_float(example, i), expected_paths[i], "sample %s float oracle" % example.vehicles[i].id)
		var peel: Dictionary = Geometry.peel(example)
		t.check(bool(peel["ok"]), "sample peeling removes all vehicles")
		t.arr_eq(peel["removal_order"], [0, 1, 2, 3], "sample peeling deterministic order")
		t.check(Helpers.every_nonempty_subset_has_unblocked(example), "sample every non-empty subset peels")
		var initial = Rules.initial_state(example)
		t.check(Rules.is_unblocked(example, initial, "v0"), "sample v0 initially unblocked")
		t.check(not Rules.is_unblocked(example, initial, "v1"), "sample v1 initially blocked")
		t.arr_eq(Rules.legal_actions(example, initial), ["v0"], "sample only v0 initially legal")
		var cc0: Dictionary = Core.clear_corridor(example, initial, "v0")
		t.check(bool(cc0.get("ok", false)), "Core.clear_corridor v0 ok")
		t.eq(int(cc0.get("angle", -1)), 270, "Core.clear_corridor v0 angle")
		var cc1: Dictionary = Core.clear_corridor(example, initial, "v1")
		t.check(not bool(cc1.get("ok", true)), "Core.clear_corridor v1 blocked")
		var key_before: String = Rules.canonical_key(example, initial)
		var fb1: Dictionary = Rules.blocked_feedback(example, initial, "v1")
		t.check(bool(fb1.get("ok", false)) and bool(fb1.get("blocked", false)), "v1 blocked_feedback blocked")
		t.eq(str(fb1.get("blocker_id", "")), "v0", "v1 nearest blocker v0")
		t.eq(int(fb1.get("angle", -1)), 270, "v1 feedback angle")
		t.check(int(fb1.get("distance_fixed", 0)) > 0, "v1 contact distance positive")
		var fb3: Dictionary = Rules.blocked_feedback(example, initial, "v3")
		t.eq(str(fb3.get("blocker_id", "")), "v2", "v3 nearest blocker is v2")
		var fb0: Dictionary = Rules.blocked_feedback(example, initial, "v0")
		t.check(not bool(fb0.get("blocked", true)), "v0 reports not blocked")
		t.eq(Rules.canonical_key(example, initial), key_before, "blocked_feedback does not mutate state")

	# Arbitrary angle 137°, multiple blockers per corridor.
	var line_data: Dictionary = _line137_data()
	var line_val: Dictionary = Validator.validate_dict(line_data, {}, STRUCTURAL_ONLY)
	t.check(bool(line_val["ok"]), "oriented 137° line fixture passes structural validation: " + str(line_val["errors"]))
	var line = Helpers.parse_level(line_data)
	t.check(line != null, "oriented line parses")
	if line != null:
		t.arr_eq(line.vehicles[0].exit_paths, ["c1", "c2", "c3"], "center bus blocked by all three ahead")
		t.arr_eq(line.vehicles[1].exit_paths, ["c2", "c3"], "second bus blocked by two ahead")
		t.arr_eq(line.vehicles[2].exit_paths, ["c3"], "third bus blocked by front bus")
		t.arr_eq(line.vehicles[3].exit_paths, [], "front bus corridor clear")
		for i in range(4):
			t.arr_eq(Geometry.forward_blocker_ids(line, i), line.vehicles[i].exit_paths, "137° geometry matches stored blockers %d" % i)
			t.arr_eq(Helpers.brute_forward_blocker_ids_float(line, i), line.vehicles[i].exit_paths, "137° float oracle matches %d" % i)
		t.check(Helpers.every_nonempty_subset_has_unblocked(line), "137° line every subset peels")
		var peel_line: Dictionary = Geometry.peel(line)
		t.check(bool(peel_line["ok"]), "137° line peels")
		t.arr_eq(peel_line["removal_order"], [3, 2, 1, 0], "137° line deterministic peeling order")
		var line_initial = Rules.initial_state(line)
		t.arr_eq(Rules.legal_actions(line, line_initial), ["c3"], "only front bus unblocked in 137° line")
		var fb_line: Dictionary = Core.blocked_feedback(line, line_initial, "c0")
		t.eq(str(fb_line.get("blocker_id", "")), "c1", "nearest blocker in 137° line is c1")
		t.eq(int(fb_line.get("angle", -1)), 137, "137° feedback preserves angle")
		t.check(int(fb_line.get("distance_fixed", 0)) > 0, "137° contact distance positive")
		var d_expected: float = float(int(fb_line.get("distance_fixed", 0))) / float(Geometry.FIXED)
		t.check(abs(d_expected - 80.0) < 2.0, "137° contact gap ~80 design units (got %.2f)" % d_expected)
		var cc_line: Dictionary = Core.clear_corridor(line, line_initial, "c3")
		t.check(bool(cc_line.get("ok", false)), "c3 clear corridor ok")
		t.eq(int(cc_line.get("angle", -1)), 137, "c3 clear corridor angle 137")
		# Firing order c3,c2,c1,c0 is a winning full witness.
		var witness_res = Helpers.replay(line, ["c3", "c2", "c1", "c0"], {"auto_finish": false, "early_doom": false})
		t.check(bool(witness_res["ok"]) and witness_res["state"].is_won(), "137° line reversed dispatch order wins")

	# Off-axis vehicle does not block; direct ahead does.
	var side_data: Dictionary = _side_offset_data()
	var side_val: Dictionary = Validator.validate_dict(side_data, {}, STRUCTURAL_ONLY)
	t.check(bool(side_val["ok"]), "side/offset fixture passes structural validation: " + str(side_val["errors"]))
	var side = Helpers.parse_level(side_data)
	t.check(side != null, "side/offset parses")
	if side != null:
		t.arr_eq(side.vehicles[0].exit_paths, ["c1"], "bus directly ahead blocks; off-axis c2 does not")
		t.arr_eq(side.vehicles[1].exit_paths, [], "front bus clear")
		t.arr_eq(side.vehicles[2].exit_paths, [], "off-axis bus clear")
		for i in range(3):
			t.arr_eq(Helpers.brute_forward_blocker_ids_float(side, i), side.vehicles[i].exit_paths, "side fixture float oracle %d" % i)
		var side_init = Rules.initial_state(side)
		t.arr_eq(Rules.legal_actions(side, side_init), ["c1", "c2"], "side fixture legal actions")
		var fb_side: Dictionary = Core.blocked_feedback(side, side_init, "c0")
		t.eq(str(fb_side.get("blocker_id", "")), "c1", "side fixture nearest blocker c1")
		t.eq(int(fb_side.get("angle", -1)), 0, "side fixture angle 0")
		t.eq(int(fb_side.get("distance_fixed", 0)), 200 * Geometry.FIXED, "side fixture exact contact gap 200")

	# Mutual facing blockage fails peeling (single forward corridor graph cycle).
	var mutual_data: Dictionary = _mutual_data()
	var mutual = Helpers.parse_level(mutual_data)
	t.check(mutual != null, "mutual fixture parses")
	if mutual != null:
		t.arr_eq(mutual.vehicles[0].exit_paths, ["b"], "mutual a blocked by b")
		t.arr_eq(mutual.vehicles[1].exit_paths, ["a"], "mutual b blocked by a")
		var mpeel: Dictionary = Geometry.peel(mutual)
		t.check(not bool(mpeel["ok"]), "mutual blockage fails peeling")
		t.arr_eq(mpeel["remaining_indices"], [0, 1], "both mutual vehicles remain")
		t.check(not Helpers.every_nonempty_subset_has_unblocked(mutual), "mutual subset has no unblocked")
	var mutual_val: Dictionary = Validator.validate_dict(mutual_data, {}, STRUCTURAL_ONLY)
	t.check(not bool(mutual_val["ok"]), "validator rejects mutual blockage")
	t.check("\n".join(mutual_val["errors"]).find("peeling") >= 0, "mutual validator mentions peeling")

	# Invalid oriented format/geometry fixtures.
	var old_layout: Dictionary = _line137_data()
	old_layout["vehicles"][0].erase("pose")
	old_layout["vehicles"][0]["layout"] = {"x": 0, "y": 0, "width": 1, "height": 1, "exitDirections": ["up"]}
	t.check(not bool(Validator.validate_dict(old_layout, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects old v1 layout field")

	var bad_angle: Dictionary = _line137_data()
	bad_angle["vehicles"][0]["pose"]["angle"] = 360
	t.check(not bool(Validator.validate_dict(bad_angle, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects angle 360")

	var bad_length: Dictionary = _line137_data()
	bad_length["vehicles"][0]["pose"]["length"] = 0
	t.check(not bool(Validator.validate_dict(bad_length, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects non-positive length")

	var out_of_bounds: Dictionary = _line137_data()
	out_of_bounds["vehicles"][0]["pose"]["x"] = 20
	out_of_bounds["vehicles"][0]["pose"]["y"] = 20
	var oob_val: Dictionary = Validator.validate_dict(out_of_bounds, {}, STRUCTURAL_ONLY)
	t.check(not bool(oob_val["ok"]), "validator rejects rotated footprint outside garage")
	t.check("\n".join(oob_val["errors"]).find("outside") >= 0, "out-of-bounds message")

	var overlap: Dictionary = _line137_data()
	overlap["vehicles"][1]["pose"]["x"] = 1000
	overlap["vehicles"][1]["pose"]["y"] = 1000
	var overlap_val: Dictionary = Validator.validate_dict(overlap, {}, STRUCTURAL_ONLY)
	t.check(not bool(overlap_val["ok"]), "validator rejects overlapping footprints")
	t.check("\n".join(overlap_val["errors"]).find("overlap or touch") >= 0, "overlap message")

	var missing_blocker: Dictionary = _line137_data()
	missing_blocker["vehicles"][0]["exitPaths"] = []
	var mb_val: Dictionary = Validator.validate_dict(missing_blocker, {}, STRUCTURAL_ONLY)
	t.check(not bool(mb_val["ok"]), "validator rejects missing blocker")
	t.check("\n".join(mb_val["errors"]).find("missing intersecting blocker") >= 0, "missing blocker message")

	var extra_blocker: Dictionary = _side_offset_data()
	extra_blocker["vehicles"][0]["exitPaths"] = ["c1", "c2"]
	var eb_val: Dictionary = Validator.validate_dict(extra_blocker, {}, STRUCTURAL_ONLY)
	t.check(not bool(eb_val["ok"]), "validator rejects extra blocker")
	t.check("\n".join(eb_val["errors"]).find("does not intersect") >= 0, "extra blocker message")

	var duplicate_blocker: Dictionary = _line137_data()
	duplicate_blocker["vehicles"][0]["exitPaths"] = ["c1", "c1"]
	t.check(not bool(Validator.validate_dict(duplicate_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects duplicate blocker")

	var self_blocker: Dictionary = _line137_data()
	self_blocker["vehicles"][0]["exitPaths"] = ["c0"]
	t.check(not bool(Validator.validate_dict(self_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects self blocker")

	var unknown_blocker: Dictionary = _line137_data()
	unknown_blocker["vehicles"][0]["exitPaths"] = ["nope"]
	t.check(not bool(Validator.validate_dict(unknown_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects unknown blocker")

	var nested_paths: Dictionary = _line137_data()
	nested_paths["vehicles"][0]["exitPaths"] = [["c1"]]
	t.check(not bool(Validator.validate_dict(nested_paths, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects v1 nested exitPaths")

	var missing_garage: Dictionary = _line137_data()
	missing_garage.erase("garage")
	t.check(not bool(Validator.validate_dict(missing_garage, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects missing garage dimensions")
