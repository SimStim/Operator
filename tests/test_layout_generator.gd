extends RefCounted
## Procedural oriented-layout generator tests (arbitrary angles, blockers,
## peeling, determinism, validation compatibility).

const LevelDef = preload("res://src/core/level_def.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Validator = preload("res://src/core/validator.gd")
const LayoutGenerator = preload("res://tools/layout_generator.gd")
const Helpers = preload("res://tests/helpers.gd")

const STRUCTURAL_ONLY: Dictionary = {
	"check_solver": false,
	"enforce_content_bounds": false,
	"verify_hash": false,
	"require_hash": false,
	"require_solver": false,
}


static func _template_data(n: int) -> Dictionary:
	var vehicles: Array = []
	var colors: Array = ["red", "blue"]
	for i in range(n):
		vehicles.append({
			"id": "v%d" % i,
			"type": "test",
			"color": "red" if i % 2 == 0 else "blue",
			"capacity": 1,
			"exitPaths": [],
			"pose": {
				"x": 0, "y": 0, "angle": 0,
				"length": 70 + 10 * (i % 2),
				"width": 34,
			},
		})
	var red: int = 0
	var blue: int = 0
	for i2 in range(n):
		if i2 % 2 == 0:
			red += 1
		else:
			blue += 1
	var tourists: Array = []
	while red > 0 or blue > 0:
		if red > 0:
			tourists.append("red")
			red -= 1
		if blue > 0:
			tourists.append("blue")
			blue -= 1
	return {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "generated-test",
		"title": "Generated Test",
		"tier": "uncommon",
		"colors": colors,
		"garage": {"width": 900, "height": 600},
		"feed": {"pattern": [0], "queues": [tourists]},
		"waitingSlots": 2,
		"parkingBays": max(1, min(4, n - 1)),
		"vehicles": vehicles,
	}


static func run(t) -> void:
	t.begin("layout-generator")
	var non_cardinal_seen: bool = false
	for seed in range(1, 7):
		var n: int = 4 + (seed % 3)  # 4..6 vehicles
		var template: Dictionary = _template_data(n)
		var generated: Dictionary = LayoutGenerator.generate_for_level_data(template, seed, {
			"max_attempts": 200,
			"placement_attempts": 60,
			"require_some_blocked": true,
		})
		t.check(bool(generated.get("ok", false)), "seed %d generated layout (%s)" % [seed, str(generated.get("reason", ""))])
		if not bool(generated.get("ok", false)):
			continue
		var data: Dictionary = generated["data"]
		var parsed: Dictionary = LevelDef.from_dict(data)
		t.check(bool(parsed.get("ok", false)), "seed %d generated data parses: %s" % [seed, str(parsed.get("errors", []))])
		if not bool(parsed.get("ok", false)):
			continue
		var level = parsed["level"]
		var structural: Dictionary = Validator.validate_dict(data, {}, STRUCTURAL_ONLY)
		t.check(bool(structural.get("ok", false)), "seed %d generated data validates: %s" % [seed, str(structural.get("errors", []))])
		t.check(Geometry.peel(level)["ok"], "seed %d generated layout peels" % seed)
		t.check(Helpers.every_nonempty_subset_has_unblocked(level), "seed %d generated layout every subset peels" % seed)
		var any_blocked: bool = false
		for i in range(level.vehicles.size()):
			var v = level.vehicles[i]
			if not v.exit_paths.is_empty():
				any_blocked = true
			t.arr_eq(Geometry.forward_blocker_ids(level, i), v.exit_paths, "seed %d vehicle %d blockers match stored" % [seed, i])
			t.arr_eq(Helpers.brute_forward_blocker_ids_float(level, i), v.exit_paths, "seed %d vehicle %d blockers match float oracle" % [seed, i])
			if v.pose_angle % 90 != 0:
				non_cardinal_seen = true
		t.check(any_blocked, "seed %d layout has at least one blocked vehicle" % seed)
		# Determinism: same seed/specs -> identical poses and exit paths.
		var repeat: Dictionary = LayoutGenerator.generate_for_level_data(template, seed, {
			"max_attempts": 200,
			"placement_attempts": 60,
			"require_some_blocked": true,
		})
		t.check(bool(repeat.get("ok", false)), "seed %d repeat generation succeeds" % seed)
		if bool(repeat.get("ok", false)):
			t.eq(JSON.stringify(repeat["data"]["vehicles"]), JSON.stringify(data["vehicles"]), "seed %d generation is deterministic" % seed)
	t.check(non_cardinal_seen, "generator produced non-cardinal arbitrary angles")

	var bad: Dictionary = LayoutGenerator.generate_poses([
		{"id": "a", "length": 100, "width": 50},
	], 10, 10, 1, {"max_attempts": 5, "placement_attempts": 5})
	t.check(not bool(bad.get("ok", true)), "generator fails cleanly when no placement fits")
	var bad2: Dictionary = LayoutGenerator.generate_poses([], 100, 100, 1)
	t.check(not bool(bad2.get("ok", true)), "generator rejects empty specs")
