extends RefCounted
## Deterministic procedural oriented-garage layout generator (offline tooling).
## Given vehicle footprint specs, places non-overlapping rotated buses at random
## integer angles 0..359 inside the garage, derives forward blockers, and keeps
## only layouts satisfying the peeling invariant. Not used by the runtime rules.

const Geometry = preload("res://src/core/geometry.gd")
const LevelDef = preload("res://src/core/level_def.gd")
const VehicleDef = preload("res://src/core/vehicle_def.gd")


static func _next(rng: Array) -> int:
	rng[0] = (int(rng[0]) * 48271) % 2147483647
	if int(rng[0]) == 0:
		rng[0] = 1
	return int(rng[0])


static func _placed_corners(pose: Dictionary, id: String = "v") -> Array:
	var v = VehicleDef.new()
	v.id = id
	v.pose_x = int(pose["x"])
	v.pose_y = int(pose["y"])
	v.pose_angle = int(pose["angle"])
	v.length = int(pose["length"])
	v.width = int(pose["width"])
	return Geometry.vehicle_corners_fixed(v)


static func _pose_inside(pose: Dictionary, garage_width: int, garage_height: int) -> bool:
	var gw_fixed: int = garage_width * Geometry.FIXED
	var gh_fixed: int = garage_height * Geometry.FIXED
	for p in _placed_corners(pose):
		if int(p.x) < 0 or int(p.x) > gw_fixed or int(p.y) < 0 or int(p.y) > gh_fixed:
			return false
	return true


static func generate_poses(vehicle_specs: Array, garage_width: int, garage_height: int, seed: int, options: Dictionary = {}) -> Dictionary:
	## vehicle_specs: array of {"id": String (optional), "length": int, "width": int}.
	## options: max_attempts (default 300), placement_attempts (default 80),
	## require_some_blocked (default true).
	## Returns {"ok": true, "poses": Array, "exitPaths": Array, "attempts": int}
	## or {"ok": false, "reason": String, "attempts": int}.
	var max_attempts: int = int(options.get("max_attempts", 300))
	var placement_attempts: int = int(options.get("placement_attempts", 80))
	var require_some_blocked: bool = bool(options.get("require_some_blocked", true))
	var n: int = vehicle_specs.size()
	if n == 0 or garage_width <= 0 or garage_height <= 0:
		return {"ok": false, "reason": "invalid_specs", "attempts": 0}
	if n > LevelDef.MAX_VEHICLES_SUPPORTED:
		return {"ok": false, "reason": "too_many_vehicles", "attempts": 0}

	var rng: Array = [(seed % 2147483647)]
	if int(rng[0]) <= 0:
		rng[0] = 1

	for attempt in range(max_attempts):
		var poses: Array = []
		var corners_list: Array = []
		var failed: bool = false
		for i in range(n):
			var spec: Dictionary = vehicle_specs[i]
			var length: int = int(spec["length"])
			var width: int = int(spec["width"])
			if length <= 0 or width <= 0:
				return {"ok": false, "reason": "invalid_vehicle_size", "attempts": attempt + 1}
			var placed: bool = false
			for place_try in range(placement_attempts):
				var angle: int = _next(rng) % 360
				var x: int = _next(rng) % (garage_width + 1)
				var y: int = _next(rng) % (garage_height + 1)
				var pose: Dictionary = {"x": x, "y": y, "angle": angle, "length": length, "width": width}
				if not _pose_inside(pose, garage_width, garage_height):
					continue
				var corners: Array = _placed_corners(pose, "v%d" % i)
				var overlaps: bool = false
				for prev in corners_list:
					if Geometry.polygons_intersect_closed(corners, prev):
						overlaps = true
						break
				if overlaps:
					continue
				poses.append(pose)
				corners_list.append(corners)
				placed = true
				break
			if not placed:
				failed = true
				break
		if failed:
			continue

		# Build a temporary LevelDef with empty exitPaths to derive blockers.
		var temp_level = LevelDef.new()
		temp_level.garage_width = garage_width
		temp_level.garage_height = garage_height
		temp_level.all_vehicles_mask = (1 << n) - 1
		temp_level.vehicles = []
		temp_level.vehicle_index_by_id = {}
		for i2 in range(n):
			var spec2: Dictionary = vehicle_specs[i2]
			var v = VehicleDef.new()
			v.id = str(spec2.get("id", "v%d" % i2))
			v.pose_x = int(poses[i2]["x"])
			v.pose_y = int(poses[i2]["y"])
			v.pose_angle = int(poses[i2]["angle"])
			v.length = int(poses[i2]["length"])
			v.width = int(poses[i2]["width"])
			temp_level.vehicles.append(v)
			temp_level.vehicle_index_by_id[v.id] = i2
		var exit_paths: Array = []
		var any_blocked: bool = false
		for i3 in range(n):
			var blockers: Array = []
			var ids: Array = Geometry.forward_blocker_ids(temp_level, i3)
			var mask: int = 0
			for bid in ids:
				blockers.append(str(bid))
				var bidx: int = temp_level.vehicle_index(str(bid))
				if bidx >= 0:
					mask |= 1 << bidx
			exit_paths.append(blockers)
			var vdef = temp_level.vehicles[i3]
			vdef.exit_paths.clear()
			for b2 in blockers:
				vdef.exit_paths.append(str(b2))
			vdef.blocker_mask = mask
			if not blockers.is_empty():
				any_blocked = true
		if require_some_blocked and not any_blocked:
			continue
		var peel: Dictionary = Geometry.peel(temp_level)
		if not bool(peel["ok"]):
			continue
		return {
			"ok": true,
			"poses": poses,
			"exitPaths": exit_paths,
			"attempts": attempt + 1,
		}
	return {"ok": false, "reason": "attempts_exhausted", "attempts": max_attempts}


static func generate_for_level_data(data: Dictionary, seed: int, options: Dictionary = {}) -> Dictionary:
	## Takes a schema v2 level dict whose vehicles already have pose.length and
	## pose.width, generates x/y/angle/exitPaths procedurally, and returns a new
	## level dict with updated poses/exitPaths. Other gameplay fields untouched.
	var out: Dictionary = data.duplicate(true)
	if not out.has("garage") or typeof(out["garage"]) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "missing_garage"}
	var gw: int = int(out["garage"].get("width", 0))
	var gh: int = int(out["garage"].get("height", 0))
	var vehicles: Array = out.get("vehicles", [])
	var specs: Array = []
	for i in range(vehicles.size()):
		var v: Dictionary = vehicles[i]
		if not v.has("pose") or typeof(v["pose"]) != TYPE_DICTIONARY:
			return {"ok": false, "reason": "missing_pose_size"}
		var pose: Dictionary = v["pose"]
		specs.append({
			"id": str(v.get("id", "v%d" % i)),
			"length": int(pose.get("length", 0)),
			"width": int(pose.get("width", 0)),
		})
	var layout: Dictionary = generate_poses(specs, gw, gh, seed, options)
	if not bool(layout.get("ok", false)):
		return layout
	for i2 in range(vehicles.size()):
		var pose2: Dictionary = vehicles[i2]["pose"]
		var generated: Dictionary = layout["poses"][i2]
		pose2["x"] = int(generated["x"])
		pose2["y"] = int(generated["y"])
		pose2["angle"] = int(generated["angle"])
		vehicles[i2]["pose"] = pose2
		vehicles[i2]["exitPaths"] = layout["exitPaths"][i2]
	out["vehicles"] = vehicles
	return {"ok": true, "data": out, "attempts": layout["attempts"]}
