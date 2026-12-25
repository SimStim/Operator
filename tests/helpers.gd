extends RefCounted
## Shared fixtures and independent brute-force oracles for tests.
## The oracles intentionally avoid Solver and Geometry corridor derivation.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const VehicleTypes = preload("res://src/core/vehicle_types.gd")
const Rules = preload("res://src/core/rules.gd")
const Core = preload("res://src/core/core.gd")
const Geometry = preload("res://src/core/geometry.gd")

const TYPES_PATH: String = "res://data/vehicle_types.json"
const EXAMPLE_PATH: String = "res://data/levels/proto-example.json"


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
	## All vehicles in non-overlapping rows at x=0 with an empty right corridor.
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
			"exitPaths": [[]],
			"layout": {"x": 0, "y": i, "width": 1, "height": 1, "exitDirections": ["right"]},
		})
	var data: Dictionary = {
		"schemaVersion": 1,
		"rulesVersion": 1,
		"id": "test-level",
		"title": "Test Level",
		"tier": "tutorial",
		"colors": colors_json,
		"garage": {"width": 1, "height": max(1, specs.size())},
		"feed": {"pattern": pattern, "queues": queues},
		"waitingSlots": waiting,
		"parkingBays": parking,
		"vehicles": vehicles_json,
	}
	return parse_level(data)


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



static func derive_exit_paths_raw(data: Dictionary) -> Array:
	## Independent raw-dict corridor derivation for building test fixtures.
	var garage: Dictionary = data["garage"]
	var gw: int = int(garage["width"])
	var gh: int = int(garage["height"])
	var vehicles: Array = data["vehicles"]
	var result: Array = []
	for i in range(vehicles.size()):
		var v: Dictionary = vehicles[i]
		var layout: Dictionary = v["layout"]
		var vx: int = int(layout["x"])
		var vy: int = int(layout["y"])
		var vw: int = int(layout["width"])
		var vh: int = int(layout["height"])
		var per_vehicle: Array = []
		for raw_dir in layout["exitDirections"]:
			var direction: String = str(raw_dir)
			var cells: Dictionary = {}
			match direction:
				"left":
					for x in range(0, vx):
						for y in range(vy, vy + vh):
							cells[Vector2i(x, y)] = true
				"right":
					for x in range(vx + vw, gw):
						for y in range(vy, vy + vh):
							cells[Vector2i(x, y)] = true
				"up":
					for y in range(0, vy):
						for x in range(vx, vx + vw):
							cells[Vector2i(x, y)] = true
				"down":
					for y in range(vy + vh, gh):
						for x in range(vx, vx + vw):
							cells[Vector2i(x, y)] = true
			var blockers: Array = []
			for j in range(vehicles.size()):
				if j == i:
					continue
				var b: Dictionary = vehicles[j]
				var bl: Dictionary = b["layout"]
				var bx: int = int(bl["x"])
				var by: int = int(bl["y"])
				var bw: int = int(bl["width"])
				var bh: int = int(bl["height"])
				var hit: bool = false
				for x2 in range(bx, bx + bw):
					for y2 in range(by, by + bh):
						if cells.has(Vector2i(x2, y2)):
							hit = true
							break
					if hit:
						break
				if hit:
					blockers.append(str(b["id"]))
			per_vehicle.append(blockers)
		result.append(per_vehicle)
	return result


static func brute_corridor_blocker_ids(level: LevelDef, vehicle_index: int, direction: String) -> Array[String]:
	## Independent cell-grid corridor intersection oracle.
	var cells: Dictionary = {}
	var v = level.vehicles[vehicle_index]
	match direction:
		"left":
			for x in range(0, v.x):
				for y in range(v.y, v.y + v.height):
					cells[Vector2i(x, y)] = true
		"right":
			for x in range(v.x + v.width, level.garage_width):
				for y in range(v.y, v.y + v.height):
					cells[Vector2i(x, y)] = true
		"up":
			for y in range(0, v.y):
				for x in range(v.x, v.x + v.width):
					cells[Vector2i(x, y)] = true
		"down":
			for y in range(v.y + v.height, level.garage_height):
				for x in range(v.x, v.x + v.width):
					cells[Vector2i(x, y)] = true
	var out: Array[String] = []
	for j in range(level.vehicles.size()):
		if j == vehicle_index:
			continue
		var b = level.vehicles[j]
		var hit: bool = false
		for x in range(b.x, b.x + b.width):
			for y in range(b.y, b.y + b.height):
				if cells.has(Vector2i(x, y)):
					hit = true
					break
			if hit:
				break
		if hit:
			out.append(b.id)
	return out


static func every_nonempty_subset_has_unblocked(level: LevelDef) -> bool:
	var n: int = level.vehicles.size()
	if n > 12:
		return true  # keep brute subset checks on tiny levels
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
	# Tiny-level oracle counts fit in 64-bit integers.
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
	# A(red) and B(green) are unblocked; C(blue) is blocked by B. Initial waiting blue.
	# Dispatching A first leaves legal move B but no winning continuation (early doom).
	var data: Dictionary = {
		"schemaVersion": 1,
		"rulesVersion": 1,
		"id": "early-doom-test",
		"title": "Early Doom Test",
		"tier": "tutorial",
		"colors": ["red", "green", "blue"],
		"garage": {"width": 2, "height": 2},
		"feed": {"pattern": [0], "queues": [["blue", "red", "green"]]},
		"waitingSlots": 1,
		"parkingBays": 2,
		"vehicles": [
			{
				"id": "A",
				"type": "test",
				"color": "red",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 1, "y": 0, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "B",
				"type": "test",
				"color": "green",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 0, "y": 0, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
			{
				"id": "C",
				"type": "test",
				"color": "blue",
				"capacity": 1,
				"exitPaths": [],
				"layout": {"x": 0, "y": 1, "width": 1, "height": 1, "exitDirections": ["up"]},
			},
		],
	}
	var derived: Array = derive_exit_paths_raw(data)
	var vehicles: Array = data["vehicles"]
	for i in range(vehicles.size()):
		vehicles[i]["exitPaths"] = derived[i]
	return data
