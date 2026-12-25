extends RefCounted
## Shared fixtures and independent brute-force oracles for tests.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Geometry = preload("res://src/core/geometry.gd")
const Trig = preload("res://src/core/trig_table.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const EXAMPLE_PATH: String = "res://tests/fixtures/example-level.json"


static func load_capacities() -> Dictionary:
	var res: Dictionary = VehicleTypes.load_file(TYPES_PATH)
	if not bool(res["ok"]):
		push_error("failed loading vehicle types: " + str(res["errors"]))
		return {}
	return res["capacities"]


static func load_example() -> LevelDef:
	var res: Dictionary = LevelDef.from_file(EXAMPLE_PATH, load_capacities())
	if not bool(res["ok"]):
		push_error("failed loading example: " + str(res["errors"]))
		return null
	return res["level"]


static func parse_level(data: Dictionary, capacities: Dictionary = {}) -> LevelDef:
	var res: Dictionary = LevelDef.from_dict(data, capacities)
	if not bool(res["ok"]):
		return null
	return res["level"]


static func simple_level(specs: Array, queues: Array, pattern: Array, waiting: int, parking: int) -> LevelDef:
	## All vehicles side-by-side facing up (270°) with clear forward corridors.
	var color_order: Array[String] = []
	var color_seen: Dictionary = {}
	for q in queues:
		for raw_c in q:
			var c: String = str(raw_c)
			if not color_seen.has(c):
				color_seen[c] = true
				color_order.append(c)
	for spec in specs:
		var c2: String = str(spec["color"])
		if not color_seen.has(c2):
			color_seen[c2] = true
			color_order.append(c2)
	var colors_json: Array = []
	for c3 in color_order:
		colors_json.append(c3)
	var vehicles_json: Array = []
	for i in range(specs.size()):
		var spec2: Dictionary = specs[i]
		vehicles_json.append({
			"id": str(spec2["id"]),
			"type": "test",
			"color": str(spec2["color"]),
			"capacity": int(spec2["capacity"]),
			"exitPaths": [],
			"pose": {
				"x": 50 + i * 55,
				"y": 100,
				"angle": 270,
				"length": 60,
				"width": 30,
			},
		})
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "test-level",
		"title": "Test Level",
		"tier": "tutorial",
		"colors": colors_json,
		"garage": {"width": 120 + specs.size() * 55, "height": 200},
		"feed": {"pattern": pattern, "queues": queues},
		"waitingSlots": waiting,
		"parkingBays": parking,
		"vehicles": vehicles_json,
	}
	return parse_level(data)


static func fill_exit_paths(data: Dictionary) -> Dictionary:
	## Mutates `data` to set each vehicle's flat exitPaths from pose geometry.
	var temp: Dictionary = data.duplicate(true)
	for v in temp.get("vehicles", []):
		v["exitPaths"] = []
	var parsed: Dictionary = LevelDef.from_dict(temp)
	if not bool(parsed.get("ok", false)):
		return data
	var level = parsed["level"]
	for i in range(level.vehicles.size()):
		data["vehicles"][i]["exitPaths"] = Geometry.forward_blocker_ids(level, i)
	return data


static func replay(level: LevelDef, actions: Array, options: Dictionary = {}) -> Dictionary:
	var state = Rules.initial_state(level)
	var all_events: Array = []
	var last_result = null
	for raw_id in actions:
		var res = Core.apply_action(level, state, str(raw_id), options)
		if not res.ok:
			return {"ok": false, "reason": res.reason, "state": state, "events": all_events, "last": res}
		state = res.state_after
		for ev in res.events:
			all_events.append(ev)
		last_result = res
	return {"ok": true, "reason": "", "state": state, "events": all_events, "last": last_result}


static func events_signature(events: Array) -> String:
	return JSON.stringify(events)


static func _float_corners(v: RefCounted) -> Array:
	var rad: float = deg_to_rad(float(v.pose_angle))
	var u := Vector2(cos(rad), sin(rad))
	var perp := Vector2(-u.y, u.x)
	var center := Vector2(float(v.pose_x), float(v.pose_y))
	var hl: float = float(v.length) * 0.5
	var hw: float = float(v.width) * 0.5
	return [
		center + u * hl + perp * hw,
		center + u * hl - perp * hw,
		center - u * hl - perp * hw,
		center - u * hl + perp * hw,
	]


static func _float_convex_hull(points: Array) -> Array:
	var pts: Array = points.duplicate()
	pts.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return a.x < b.x - 0.000001 or (abs(a.x - b.x) <= 0.000001 and a.y < b.y))
	var unique: Array = []
	for p in pts:
		if unique.is_empty() or unique[unique.size() - 1].distance_to(p) > 1e-7:
			unique.append(p)
	if unique.size() <= 2:
		return unique
	var cross := func(o: Vector2, a: Vector2, b: Vector2) -> float:
		return (a.x - o.x) * (b.y - o.y) - (a.y - o.y) * (b.x - o.x)
	var lower: Array = []
	for p2 in unique:
		while lower.size() >= 2 and cross.call(lower[lower.size() - 2], lower[lower.size() - 1], p2) <= 1e-9:
			lower.pop_back()
		lower.append(p2)
	var upper: Array = []
	for i in range(unique.size() - 1, -1, -1):
		var p3: Vector2 = unique[i]
		while upper.size() >= 2 and cross.call(upper[upper.size() - 2], upper[upper.size() - 1], p3) <= 1e-9:
			upper.pop_back()
		upper.append(p3)
	lower.pop_back()
	upper.pop_back()
	return lower + upper


static func _float_polygons_intersect(a: Array, b: Array) -> bool:
	# SAT with closed-boundary intersection, tiny tolerance for independent float oracle.
	for poly in [a, b]:
		for i in range(poly.size()):
			var p1: Vector2 = poly[i]
			var p2: Vector2 = poly[(i + 1) % poly.size()]
			var edge: Vector2 = p2 - p1
			if edge.length_squared() < 1e-12:
				continue
			var axis := Vector2(-edge.y, edge.x)
			var amin: float = INF
			var amax: float = -INF
			for q in a:
				var val: float = q.dot(axis)
				amin = min(amin, val)
				amax = max(amax, val)
			var bmin: float = INF
			var bmax: float = -INF
			for q2 in b:
				var val2: float = q2.dot(axis)
				bmin = min(bmin, val2)
				bmax = max(bmax, val2)
			if amax < bmin - 1e-5 or bmax < amin - 1e-5:
				return false
	return true


static func brute_forward_blocker_ids_float(level: LevelDef, vehicle_index: int) -> Array[String]:
	## Independent float implementation of forward swept-footprint blockers.
	var out: Array[String] = []
	var v = level.vehicles[vehicle_index]
	var rad: float = deg_to_rad(float(v.pose_angle))
	var u := Vector2(cos(rad), sin(rad))
	var corners: Array = _float_corners(v)
	var far_dist: float = float(level.garage_width + level.garage_height + v.length + v.width + 16)
	var moved: Array = []
	for p in corners:
		moved.append(p + u * far_dist)
	var all_pts: Array = []
	all_pts.append_array(corners)
	all_pts.append_array(moved)
	var sweep: Array = _float_convex_hull(all_pts)
	for j in range(level.vehicles.size()):
		if j == vehicle_index:
			continue
		if _float_polygons_intersect(sweep, _float_corners(level.vehicles[j])):
			out.append(level.vehicles[j].id)
	return out


static func every_nonempty_subset_has_unblocked(level: LevelDef) -> bool:
	var n: int = level.vehicles.size()
	if n > 12:
		return true
	var total_masks: int = 1 << n
	for mask in range(1, total_masks):
		var any_unblocked: bool = false
		for i in range(n):
			if (mask & (1 << i)) == 0:
				continue
			if Geometry.is_unblocked_in_mask(level, mask, i):
				any_unblocked = true
				break
		if not any_unblocked:
			return false
	return true


static func oracle_winnable(level: LevelDef, state: GameState) -> bool:
	if state.is_won():
		return true
	for idx in Rules.legal_vehicle_indices_structural(level, state):
		var child = Rules.dispatch_fast(level, state, idx)
		if child != null and oracle_winnable(level, child):
			return true
	return false


static func oracle_winning_action_ids(level: LevelDef, state: GameState) -> Array[String]:
	var out: Array[String] = []
	if state.is_won():
		return out
	for idx in Rules.legal_vehicle_indices_structural(level, state):
		var child = Rules.dispatch_fast(level, state, idx)
		if child != null and oracle_winnable(level, child):
			out.append(level.vehicles[idx].id)
	return out


static func oracle_count(level: LevelDef, state: GameState, cap: int = 1000000) -> Dictionary:
	if state.is_won():
		return {"count": "1", "capped": false}
	var total: int = 0
	var capped: bool = false
	for idx in Rules.legal_vehicle_indices_structural(level, state):
		var child = Rules.dispatch_fast(level, state, idx)
		if child == null:
			continue
		var cr: Dictionary = oracle_count(level, child, cap)
		if bool(cr["capped"]):
			capped = true
		total += int(str(cr["count"]))
		if cap > 0 and total >= cap:
			return {"count": str(cap), "capped": true}
	return {"count": str(total), "capped": capped}


static func early_doom_data() -> Dictionary:
	# A(red) and B(green) unblocked; C(blue) behind B is blocked by B.
	# Initial waiting blue; A first leaves legal B but no winning continuation.
	var data: Dictionary = {
		"schemaVersion": 2,
		"rulesVersion": 2,
		"id": "early-doom-test",
		"title": "Early Doom Test",
		"tier": "tutorial",
		"colors": ["red", "green", "blue"],
		"garage": {"width": 600, "height": 400},
		"feed": {"pattern": [0], "queues": [["blue", "red", "green"]]},
		"waitingSlots": 1,
		"parkingBays": 2,
		"vehicles": [
			{
				"id": "A", "type": "test", "color": "red", "capacity": 1,
				"exitPaths": [],
				"pose": {"x": 450, "y": 100, "angle": 270, "length": 80, "width": 40},
			},
			{
				"id": "B", "type": "test", "color": "green", "capacity": 1,
				"exitPaths": [],
				"pose": {"x": 150, "y": 100, "angle": 270, "length": 80, "width": 40},
			},
			{
				"id": "C", "type": "test", "color": "blue", "capacity": 1,
				"exitPaths": [],
				"pose": {"x": 150, "y": 260, "angle": 270, "length": 80, "width": 40},
			},
		],
	}
	return fill_exit_paths(data)
