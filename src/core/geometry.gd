extends RefCounted
## Pure garage geometry: footprint/corridor blocker derivation, layout
## validation, nearest-blocker feedback and the peeling invariant.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")


static func rects_overlap(ax: int, ay: int, aw: int, ah: int, bx: int, by: int, bw: int, bh: int) -> bool:
	return ax < bx + bw and bx < ax + aw and ay < by + bh and by < ay + ah


static func corridor_blockers_indices(level: LevelDef, vehicle_index: int, direction: String) -> Array[int]:
	## Derive the blockers of one straight corridor from footprint geometry.
	## Returned indices are in level vehicle order.
	var out: Array[int] = []
	var v = level.vehicles[vehicle_index]
	for j in range(level.vehicles.size()):
		if j == vehicle_index:
			continue
		var b = level.vehicles[j]
		if not rects_overlap(v.x, v.y, v.width, v.height, b.x, b.y, b.width, b.height):
			# Keep the general ray-rectangle test below; non-overlapping with v
			# still allows b to sit inside the corridor.
			pass
		var intersects: bool = false
		match direction:
			"left":
				# Rows of v, columns [0, v.x).
				intersects = _ranges_intersect(b.y, b.y + b.height, v.y, v.y + v.height) and b.x < v.x and b.x + b.width > 0
			"right":
				# Rows of v, columns [v.x + v.width, garage_width).
				intersects = _ranges_intersect(b.y, b.y + b.height, v.y, v.y + v.height) and b.x + b.width > v.x + v.width and b.x < level.garage_width
			"up":
				# Columns of v, rows [0, v.y).
				intersects = _ranges_intersect(b.x, b.x + b.width, v.x, v.x + v.width) and b.y < v.y and b.y + b.height > 0
			"down":
				# Columns of v, rows [v.y + v.height, garage_height).
				intersects = _ranges_intersect(b.x, b.x + b.width, v.x, v.x + v.width) and b.y + b.height > v.y + v.height and b.y < level.garage_height
		if intersects:
			out.append(j)
	return out


static func _ranges_intersect(a_start: int, a_end: int, b_start: int, b_end: int) -> bool:
	return a_start < b_end and b_start < a_end


static func corridor_blockers_ids(level: LevelDef, vehicle_index: int, direction: String) -> Array[String]:
	var out: Array[String] = []
	for idx in corridor_blockers_indices(level, vehicle_index, direction):
		out.append(level.vehicles[idx].id)
	return out


static func expected_exit_paths(level: LevelDef) -> Array:
	## Derived IDs for every vehicle/corridor, aligned with exit_directions.
	var result: Array = []
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		var per_vehicle: Array = []
		for direction in v.exit_directions:
			per_vehicle.append(corridor_blockers_ids(level, i, direction))
		result.append(per_vehicle)
	return result


static func validate_layout_and_corridors(level: LevelDef) -> Array[String]:
	var errors: Array[String] = []
	if level.garage_width <= 0 or level.garage_height <= 0:
		errors.append("garage dimensions must be positive")
		return errors

	# Footprints inside bounds and non-overlapping.
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		if v.width <= 0 or v.height <= 0:
			errors.append("vehicle '%s' has non-positive footprint dimensions" % v.id)
		if v.x < 0 or v.y < 0:
			errors.append("vehicle '%s' footprint starts outside the garage" % v.id)
		if v.x + v.width > level.garage_width or v.y + v.height > level.garage_height:
			errors.append("vehicle '%s' footprint lies outside the %dx%d garage" % [v.id, level.garage_width, level.garage_height])
		if v.exit_directions.is_empty():
			errors.append("vehicle '%s' has no allowed exit corridor" % v.id)
		var seen_dirs: Dictionary = {}
		for d in v.exit_directions:
			if not LevelDef.VALID_DIRECTIONS.has(d):
				errors.append("vehicle '%s' has invalid exit direction '%s'" % [v.id, d])
			if seen_dirs.has(d):
				errors.append("vehicle '%s' repeats exit direction '%s'" % [v.id, d])
			seen_dirs[d] = true
		if v.exit_paths.size() != v.exit_directions.size():
			errors.append(
				"vehicle '%s' exitPaths count %d does not match exitDirections count %d"
				% [v.id, v.exit_paths.size(), v.exit_directions.size()]
			)

	for i in range(level.vehicles.size()):
		var a = level.vehicles[i]
		for j in range(i + 1, level.vehicles.size()):
			var b = level.vehicles[j]
			if rects_overlap(a.x, a.y, a.width, a.height, b.x, b.y, b.width, b.height):
				errors.append("footprints of vehicles '%s' and '%s' overlap" % [a.id, b.id])

	# exitPaths must exactly match geometry for each allowed corridor.
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		for c in range(v.exit_directions.size()):
			var direction: String = v.exit_directions[c]
			if not LevelDef.VALID_DIRECTIONS.has(direction):
				continue
			if c >= v.exit_paths.size():
				continue
			var listed: Array = v.exit_paths[c]
			var seen_listed: Dictionary = {}
			for raw_bid in listed:
				var bid: String = str(raw_bid)
				if bid == v.id:
					errors.append("vehicle '%s' exitPaths[%d] references itself" % [v.id, c])
				if seen_listed.has(bid):
					errors.append("vehicle '%s' exitPaths[%d] has duplicate blocker '%s'" % [v.id, c, bid])
				seen_listed[bid] = true
				if not level.vehicle_index_by_id.has(bid):
					errors.append("vehicle '%s' exitPaths[%d] references unknown vehicle '%s'" % [v.id, c, bid])
			var expected_indices: Array[int] = corridor_blockers_indices(level, i, direction)
			var expected_set: Dictionary = {}
			for eidx in expected_indices:
				expected_set[level.vehicles[eidx].id] = true
			for raw_bid2 in listed:
				var bid2: String = str(raw_bid2)
				if level.vehicle_index_by_id.has(bid2) and bid2 != v.id and not expected_set.has(bid2):
					errors.append(
						"vehicle '%s' exitPaths[%d] (%s) lists '%s', which does not intersect the corridor"
						% [v.id, c, direction, bid2]
					)
			for eidx2 in expected_indices:
				var expected_id: String = level.vehicles[eidx2].id
				if not seen_listed.has(expected_id):
					errors.append(
						"vehicle '%s' exitPaths[%d] (%s) is missing intersecting blocker '%s'"
						% [v.id, c, direction, expected_id]
					)
	return errors


static func corridor_clear(level: LevelDef, garage_mask: int, vehicle_index: int, corridor_index: int) -> bool:
	var v = level.vehicles[vehicle_index]
	if corridor_index < 0 or corridor_index >= v.corridor_blocker_masks.size():
		return false
	return (v.corridor_blocker_masks[corridor_index] & garage_mask) == 0


static func is_unblocked_in_mask(level: LevelDef, garage_mask: int, vehicle_index: int) -> bool:
	var v = level.vehicles[vehicle_index]
	for c in range(v.corridor_blocker_masks.size()):
		if (v.corridor_blocker_masks[c] & garage_mask) == 0:
			return true
	return false


static func peel(level: LevelDef) -> Dictionary:
	## Repeatedly removes unblocked vehicles. Deterministic order (lowest
	## vehicle index first); the fixed point is unique because removal only
	## clears corridors.
	var remaining: int = level.all_vehicles_mask
	var removed_order: Array[int] = []
	var count: int = level.vehicles.size()
	while remaining != 0:
		var chosen: int = -1
		for i in range(count):
			if (remaining & (1 << i)) == 0:
				continue
			if is_unblocked_in_mask(level, remaining, i):
				chosen = i
				break
		if chosen == -1:
			break
		remaining &= ~(1 << chosen)
		removed_order.append(chosen)
	var remaining_indices: Array[int] = []
	for i in range(count):
		if (remaining & (1 << i)) != 0:
			remaining_indices.append(i)
	return {
		"ok": remaining == 0,
		"remaining_mask": remaining,
		"remaining_indices": remaining_indices,
		"removal_order": removed_order,
	}


static func blocker_distance(level: LevelDef, vehicle_index: int, direction: String, blocker_index: int) -> int:
	var v = level.vehicles[vehicle_index]
	var b = level.vehicles[blocker_index]
	match direction:
		"left":
			return v.x - (b.x + b.width)
		"right":
			return b.x - (v.x + v.width)
		"up":
			return v.y - (b.y + b.height)
		"down":
			return b.y - (v.y + v.height)
	return 2147483647


static func nearest_blocker_for_corridor(level: LevelDef, garage_mask: int, vehicle_index: int, corridor_index: int) -> Dictionary:
	## Returns nearest remaining blocker along one corridor, or empty dict if
	## the corridor is clear. Tie-break: lowest blocker vehicle index.
	var v = level.vehicles[vehicle_index]
	if corridor_index < 0 or corridor_index >= v.exit_directions.size():
		return {}
	var direction: String = v.exit_directions[corridor_index]
	var best_index: int = -1
	var best_distance: int = 2147483647
	if corridor_index < v.corridor_blocker_indices.size():
		for raw_bidx in v.corridor_blocker_indices[corridor_index]:
			var bidx: int = int(raw_bidx)
			if (garage_mask & (1 << bidx)) == 0:
				continue
			var dist: int = blocker_distance(level, vehicle_index, direction, bidx)
			if best_index == -1 or dist < best_distance or (dist == best_distance and bidx < best_index):
				best_index = bidx
				best_distance = dist
	if best_index == -1:
		return {}
	return {
		"blocker_index": best_index,
		"blocker_id": level.vehicles[best_index].id,
		"distance": best_distance,
		"corridor_index": corridor_index,
		"direction": direction,
	}
