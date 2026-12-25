extends RefCounted
## Exit corridor derivation, geometry validation, peeling and blocked feedback.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Rules = preload("res://src/core/rules.gd")
const Validator = preload("res://src/core/validator.gd")
const Helpers = preload("res://tests/helpers.gd")

const STRUCTURAL_ONLY: Dictionary = {
	"check_solver": false,
	"verify_hash": false,
	"require_hash": false,
	"require_solver": false,
}


static func _multi_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 1,
		"rulesVersion": 1,
		"id": "corridor-test",
		"title": "Corridor Test",
		"tier": "tutorial",
		"colors": ["red"],
		"garage": {"width": 5, "height": 5},
		"feed": {"pattern": [0], "queues": [["red", "red", "red", "red", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 5,
		"vehicles": [
			{
				"id": "center",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 2, "y": 2, "width": 1, "height": 1, "exitDirections": ["left", "right", "up", "down"]},
			},
			{
				"id": "left_near",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 1, "y": 2, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "right_near",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 4, "y": 2, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "up_near",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 2, "y": 0, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "down_near",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 2, "y": 4, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
		],
	}
	var derived: Array = Helpers.derive_exit_paths_raw(data)
	var vehicles: Array = data["vehicles"]
	for i in range(vehicles.size()):
		vehicles[i]["exitPaths"] = derived[i]
	return data


static func _tie_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 1,
		"rulesVersion": 1,
		"id": "tie-test",
		"title": "Tie Test",
		"tier": "tutorial",
		"colors": ["red"],
		"garage": {"width": 3, "height": 3},
		"feed": {"pattern": [0], "queues": [["red", "red", "red"]]},
		"waitingSlots": 1,
		"parkingBays": 3,
		"vehicles": [
			{
				"id": "center",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 1, "y": 1, "width": 1, "height": 1, "exitDirections": ["left", "up"]},
			},
			{
				"id": "left_b",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 0, "y": 1, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "up_b",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 1, "y": 0, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
		],
	}
	var derived: Array = Helpers.derive_exit_paths_raw(data)
	var vehicles: Array = data["vehicles"]
	for i in range(vehicles.size()):
		vehicles[i]["exitPaths"] = derived[i]
	return data


static func _deadlock_data() -> Dictionary:
	var data: Dictionary = {
		"schemaVersion": 1,
		"rulesVersion": 1,
		"id": "deadlock-test",
		"title": "Deadlock Test",
		"tier": "tutorial",
		"colors": ["red", "blue"],
		"garage": {"width": 2, "height": 1},
		"feed": {"pattern": [0], "queues": [["red", "blue"]]},
		"waitingSlots": 1,
		"parkingBays": 2,
		"vehicles": [
			{
				"id": "a",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 0, "y": 0, "width": 1, "height": 1, "exitDirections": ["right"]},
			},
			{
				"id": "b",
				"type": "test",
				"color": "blue",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 1, "y": 0, "width": 1, "height": 1, "exitDirections": ["left"]},
			},
		],
	}
	var derived: Array = Helpers.derive_exit_paths_raw(data)
	var vehicles: Array = data["vehicles"]
	for i in range(vehicles.size()):
		vehicles[i]["exitPaths"] = derived[i]
	return data


static func run(t) -> void:
	t.begin("corridors")

	# Sample level: exact derivation and single-corridor prerequisite chain.
	var level = Helpers.load_example()
	t.check(level != null, "example parses")
	if level != null:
		t.arr_eq(level.vehicles[0].exit_paths[0], [], "v0 up corridor clear")
		t.arr_eq(level.vehicles[1].exit_paths[0], ["v0"], "v1 blocked by v0")
		t.arr_eq(level.vehicles[2].exit_paths[0], ["v0", "v1"], "v2 blocked by v0,v1")
		t.arr_eq(level.vehicles[3].exit_paths[0], ["v0", "v1", "v2"], "v3 blocked by v0,v1,v2")
		var peel: Dictionary = Geometry.peel(level)
		t.check(bool(peel["ok"]), "sample peeling removes all vehicles")
		t.arr_eq(peel["removal_order"], [0, 1, 2, 3], "sample peeling deterministic order")
		t.check(Helpers.every_nonempty_subset_has_unblocked(level), "sample: every non-empty subset has unblocked vehicle")
		var initial = Rules.initial_state(level)
		t.check(Rules.is_unblocked(level, initial, "v0"), "sample v0 initially unblocked")
		t.check(not Rules.is_unblocked(level, initial, "v1"), "sample v1 initially blocked")
		t.arr_eq(Rules.legal_actions(level, initial), ["v0"], "sample only v0 initially legal")
		# Remove v0 from garage: v1 becomes the only unblocked/legal vehicle.
		var after_v0 = Rules.initial_state(level)
		after_v0.garage_mask &= ~(1 << 0)
		t.check(Rules.is_unblocked(level, after_v0, "v1"), "v1 unblocked after v0 removed")
		t.check(not Rules.is_unblocked(level, after_v0, "v2"), "v2 still blocked after v0 removed")
		# Blocked feedback nearest blockers and no mutation.
		var key_before: String = Rules.canonical_key(level, initial)
		var fb1: Dictionary = Rules.blocked_feedback(level, initial, "v1")
		t.check(bool(fb1.get("ok", false)), "v1 blocked_feedback ok")
		t.eq(str(fb1.get("blocker_id", "")), "v0", "v1 nearest blocker v0")
		t.eq(int(fb1.get("corridor_index", -1)), 0, "v1 corridor index 0")
		t.eq(str(fb1.get("direction", "")), "up", "v1 direction up")
		var fb3: Dictionary = Rules.blocked_feedback(level, initial, "v3")
		t.eq(str(fb3.get("blocker_id", "")), "v2", "v3 nearest blocker is v2")
		var fb0: Dictionary = Rules.blocked_feedback(level, initial, "v0")
		t.check(bool(fb0.get("ok", false)), "v0 blocked_feedback ok")
		t.check(not bool(fb0.get("blocked", true)), "v0 reports not blocked")
		t.eq(Rules.canonical_key(level, initial), key_before, "blocked_feedback does not mutate state")

	# Independent cell-grid derivation agrees for every vehicle/corridor.
	var multi_data: Dictionary = _multi_data()
	var multi = Helpers.parse_level(multi_data)
	t.check(multi != null, "multi-corridor fixture parses")
	if multi != null:
		for i in range(multi.vehicles.size()):
			var v = multi.vehicles[i]
			for c in range(v.exit_directions.size()):
				var brute: Array[String] = Helpers.brute_corridor_blocker_ids(multi, i, v.exit_directions[c])
				var geom: Array[String] = Geometry.corridor_blockers_ids(multi, i, v.exit_directions[c])
				t.arr_eq(geom, brute, "geometry derivation matches cell oracle for %s/%s" % [v.id, v.exit_directions[c]])
				t.arr_eq(v.exit_paths[c], brute, "exitPaths matches cell oracle for %s/%s" % [v.id, v.exit_directions[c]])
		t.eq(str(multi.vehicles[0].exit_paths[0][0]), "left_near", "center left corridor blocked by left_near")
		t.eq(str(multi.vehicles[0].exit_paths[1][0]), "right_near", "center right corridor blocked by right_near")
		t.eq(str(multi.vehicles[0].exit_paths[2][0]), "up_near", "center up corridor blocked by up_near")
		t.eq(str(multi.vehicles[0].exit_paths[3][0]), "down_near", "center down corridor blocked by down_near")
		var full_mask: int = multi.all_vehicles_mask
		t.check(not Geometry.is_unblocked_in_mask(multi, full_mask, 0), "center blocked when every corridor has blocker")
		for remove_idx in range(1, 5):
			var partial_mask: int = full_mask & ~(1 << remove_idx)
			t.check(
				Geometry.is_unblocked_in_mask(multi, partial_mask, 0),
				"center unblocked when one allowed corridor's blocker is removed (idx %d)" % remove_idx
			)
		var multi_peel: Dictionary = Geometry.peel(multi)
		t.check(bool(multi_peel["ok"]), "multi-corridor peeling succeeds")
		t.check(Helpers.every_nonempty_subset_has_unblocked(multi), "multi: every non-empty subset has unblocked vehicle")
		# Nearest feedback picks left_near (distance 0) over other blocked corridors.
		var multi_initial = Rules.initial_state(multi)
		var center_fb: Dictionary = Rules.blocked_feedback(multi, multi_initial, "center")
		t.eq(str(center_fb.get("blocker_id", "")), "left_near", "center nearest blocker left_near (distance 0)")
		t.eq(int(center_fb.get("corridor_index", -1)), 0, "center picks corridor 0")
		t.eq(int(center_fb.get("distance", -1)), 0, "center left blocker adjacent distance 0")
		var key_m: String = Rules.canonical_key(multi, multi_initial)
		Rules.blocked_feedback(multi, multi_initial, "center")
		t.eq(Rules.canonical_key(multi, multi_initial), key_m, "multi blocked_feedback no mutation")

	# Equal-distance tie chooses lowest corridor index deterministically.
	var tie = Helpers.parse_level(_tie_data())
	t.check(tie != null, "tie fixture parses")
	if tie != null:
		var tie_initial = Rules.initial_state(tie)
		var tie_fb: Dictionary = Rules.blocked_feedback(tie, tie_initial, "center")
		t.eq(int(tie_fb.get("corridor_index", -1)), 0, "equal nearest distances tie-break to corridor 0")
		t.eq(str(tie_fb.get("direction", "")), "left", "tie corridor 0 is left")
		t.eq(str(tie_fb.get("blocker_id", "")), "left_b", "tie blocker left_b")

	# Deadlocked remaining subset: mutual full blockage fails peeling and validation.
	var dead_data: Dictionary = _deadlock_data()
	var dead = Helpers.parse_level(dead_data)
	t.check(dead != null, "deadlock fixture parses")
	if dead != null:
		var dead_peel: Dictionary = Geometry.peel(dead)
		t.check(not bool(dead_peel["ok"]), "mutual blockage fails peeling")
		t.arr_eq(dead_peel["remaining_indices"], [0, 1], "both mutually blocked vehicles remain")
		t.arr_eq(dead.vehicles[0].exit_paths[0], ["b"], "deadlock a blocked by b")
		t.arr_eq(dead.vehicles[1].exit_paths[0], ["a"], "deadlock b blocked by a")
		t.check(not Helpers.every_nonempty_subset_has_unblocked(dead), "deadlock subset has no unblocked vehicle")
	var dead_val: Dictionary = Validator.validate_dict(dead_data, {}, STRUCTURAL_ONLY)
	t.check(not bool(dead_val["ok"]), "validator rejects mutual deadlock layout")
	var dead_err_text: String = "\n".join(dead_val["errors"])
	t.check(dead_err_text.find("peeling") >= 0, "deadlock validator error mentions peeling")

	# Invalid geometry / corridor fixtures.
	var empty_dirs: Dictionary = _multi_data()
	empty_dirs["vehicles"][0]["layout"]["exitDirections"] = []
	empty_dirs["vehicles"][0]["exitPaths"] = []
	t.check(not bool(Validator.validate_dict(empty_dirs, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects empty exitDirections")

	var out_of_bounds: Dictionary = _multi_data()
	out_of_bounds["vehicles"][1]["layout"]["x"] = 5
	t.check(not bool(Validator.validate_dict(out_of_bounds, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects out-of-bounds footprint")

	var negative_pos: Dictionary = _multi_data()
	negative_pos["vehicles"][1]["layout"]["x"] = -1
	t.check(not bool(Validator.validate_dict(negative_pos, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects negative footprint origin")

	var overlap: Dictionary = _multi_data()
	overlap["vehicles"][1]["layout"]["x"] = 2
	overlap["vehicles"][1]["layout"]["y"] = 2
	t.check(not bool(Validator.validate_dict(overlap, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects overlapping footprints")

	var missing_blocker: Dictionary = _multi_data()
	missing_blocker["vehicles"][0]["exitPaths"][0] = []
	var mb_val: Dictionary = Validator.validate_dict(missing_blocker, {}, STRUCTURAL_ONLY)
	t.check(not bool(mb_val["ok"]), "validator rejects missing exitPaths blocker")
	t.check("\n".join(mb_val["errors"]).find("missing intersecting blocker") >= 0, "mismatch error explains missing blocker")

	var extra_blocker: Dictionary = _multi_data()
	extra_blocker["vehicles"][0]["exitPaths"][0] = ["left_near", "up_near"]
	var eb_val: Dictionary = Validator.validate_dict(extra_blocker, {}, STRUCTURAL_ONLY)
	t.check(not bool(eb_val["ok"]), "validator rejects extra exitPaths blocker")
	t.check("\n".join(eb_val["errors"]).find("does not intersect") >= 0, "mismatch error explains extra blocker")

	var duplicate_blocker: Dictionary = _multi_data()
	duplicate_blocker["vehicles"][0]["exitPaths"][0] = ["left_near", "left_near"]
	t.check(not bool(Validator.validate_dict(duplicate_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects duplicate exitPaths blocker")

	var self_blocker: Dictionary = _multi_data()
	self_blocker["vehicles"][0]["exitPaths"][0] = ["center"]
	t.check(not bool(Validator.validate_dict(self_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects self-blocker reference")

	var unknown_blocker: Dictionary = _multi_data()
	unknown_blocker["vehicles"][0]["exitPaths"][0] = ["nope"]
	t.check(not bool(Validator.validate_dict(unknown_blocker, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects unknown blocker reference")

	var count_mismatch: Dictionary = _multi_data()
	count_mismatch["vehicles"][0]["exitPaths"].pop_back()
	t.check(not bool(Validator.validate_dict(count_mismatch, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects exitPaths/exitDirections count mismatch")

	var swapped_paths: Dictionary = _multi_data()
	var tmp: Array = swapped_paths["vehicles"][0]["exitPaths"][0]
	swapped_paths["vehicles"][0]["exitPaths"][0] = swapped_paths["vehicles"][0]["exitPaths"][1]
	swapped_paths["vehicles"][0]["exitPaths"][1] = tmp
	t.check(not bool(Validator.validate_dict(swapped_paths, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects exitPaths aligned to wrong directions")

	var missing_garage: Dictionary = _multi_data()
	missing_garage.erase("garage")
	t.check(not bool(Validator.validate_dict(missing_garage, {}, STRUCTURAL_ONLY)["ok"]), "validator rejects missing garage grid dimensions")

	# Valid multi-corridor level passes structural validation (including initial checks).
	var multi_val: Dictionary = Validator.validate_dict(multi_data, {}, STRUCTURAL_ONLY)
	t.check(bool(multi_val["ok"]), "valid multi-corridor fixture passes structural validation: " + str(multi_val["errors"]))
