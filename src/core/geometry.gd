extends RefCounted
## Pure deterministic oriented garage geometry (rulesVersion 2).
## All calculations are integer/fixed-point; no floats. Fixed coordinate scale
## is 64 units per design unit; trig table scale is 65536.

const LevelDef = preload("res://src/core/level_def.gd")
const GameState = preload("res://src/core/game_state.gd")
const Trig = preload("res://src/core/trig_table.gd")

const FIXED: int = 64
const TRIG_SCALE: int = 65536


static func round_div(num: int, den: int) -> int:
	if den == 0:
		return 0
	if num >= 0:
		return (num + den / 2) / den
	return -((-num + den / 2) / den)


static func all_angles_valid() -> bool:
	return Trig.COS.size() == 360 and Trig.SIN.size() == 360


static func heading_fixed(angle: int) -> Vector2i:
	return Vector2i(Trig.cos_fp(angle), Trig.sin_fp(angle))


static func vehicle_corners_fixed(v: RefCounted) -> Array:
	## Returns the four oriented footprint corners in fixed-point coordinates,
	## in consistent winding order around the rectangle.
	var cos_fp: int = Trig.cos_fp(v.pose_angle)
	var sin_fp: int = Trig.sin_fp(v.pose_angle)
	var cx: int = int(v.pose_x) * FIXED
	var cy: int = int(v.pose_y) * FIXED
	var l: int = int(v.length)
	var w: int = int(v.width)
	var den: int = 2 * TRIG_SCALE
	var corners: Array = []
	# Doubled local coordinates: (±length, ±width).
	var local_pairs: Array = [
		Vector2i(l, w),
		Vector2i(l, -w),
		Vector2i(-l, -w),
		Vector2i(-l, w),
	]
	for lp in local_pairs:
		var lx2: int = int(lp.x)
		var ly2: int = int(lp.y)
		var ox: int = round_div((lx2 * cos_fp - ly2 * sin_fp) * FIXED, den)
		var oy: int = round_div((lx2 * sin_fp + ly2 * cos_fp) * FIXED, den)
		corners.append(Vector2i(cx + ox, cy + oy))
	return corners


static func _project_polygon(poly: Array, axis: Vector2i) -> Dictionary:
	var ax: int = int(axis.x)
	var ay: int = int(axis.y)
	var first: Vector2i = poly[0]
	var min_v: int = int(first.x) * ax + int(first.y) * ay
	var max_v: int = min_v
	for i in range(1, poly.size()):
		var p: Vector2i = poly[i]
		var val: int = int(p.x) * ax + int(p.y) * ay
		if val < min_v:
			min_v = val
		if val > max_v:
			max_v = val
	return {"min": min_v, "max": max_v}


static func _edge_axes(poly: Array) -> Array:
	var axes: Array = []
	var n: int = poly.size()
	for i in range(n):
		var a: Vector2i = poly[i]
		var b: Vector2i = poly[(i + 1) % n]
		var ex: int = int(b.x) - int(a.x)
		var ey: int = int(b.y) - int(a.y)
		if ex == 0 and ey == 0:
			continue
		axes.append(Vector2i(-ey, ex))
	return axes


static func polygons_intersect_closed(poly_a: Array, poly_b: Array) -> bool:
	## SAT for convex polygons, counting boundary touch as intersection.
	if poly_a.is_empty() or poly_b.is_empty():
		return false
	var axes: Array = _edge_axes(poly_a)
	for ax in _edge_axes(poly_b):
		axes.append(ax)
	for axis in axes:
		var pa: Dictionary = _project_polygon(poly_a, axis)
		var pb: Dictionary = _project_polygon(poly_b, axis)
		if int(pa["max"]) < int(pb["min"]) or int(pb["max"]) < int(pa["min"]):
			return false
	return true


static func polygons_overlap_positive(poly_a: Array, poly_b: Array) -> bool:
	## SAT for convex polygons; boundary-only contact is not an overlap.
	if poly_a.is_empty() or poly_b.is_empty():
		return false
	var axes: Array = _edge_axes(poly_a)
	for ax in _edge_axes(poly_b):
		axes.append(ax)
	for axis in axes:
		var pa: Dictionary = _project_polygon(poly_a, axis)
		var pb: Dictionary = _project_polygon(poly_b, axis)
		if int(pa["max"]) <= int(pb["min"]) or int(pb["max"]) <= int(pa["min"]):
			return false
	return true


static func translate_polygon(poly: Array, dx_fixed: int, dy_fixed: int) -> Array:
	var out: Array = []
	for p in poly:
		out.append(Vector2i(int(p.x) + dx_fixed, int(p.y) + dy_fixed))
	return out


static func _cross(o: Vector2i, a: Vector2i, b: Vector2i) -> int:
	return (int(a.x) - int(o.x)) * (int(b.y) - int(o.y)) - (int(a.y) - int(o.y)) * (int(b.x) - int(o.x))


static func _sort_points(points: Array) -> Array:
	var sorted: Array = points.duplicate()
	# Small insertion sort; deterministic integer ordering, no comparator overhead.
	for i in range(1, sorted.size()):
		var key: Vector2i = sorted[i]
		var j: int = i - 1
		while j >= 0:
			var cur: Vector2i = sorted[j]
			if int(cur.x) < int(key.x) or (int(cur.x) == int(key.x) and int(cur.y) <= int(key.y)):
				break
			sorted[j + 1] = cur
			j -= 1
		sorted[j + 1] = key
	return sorted


static func convex_hull(points: Array) -> Array:
	## Monotonic chain over integer Vector2i points; removes duplicates and
	## collinear interior points. Returns hull in counter-clockwise order.
	var sorted: Array = _sort_points(points)
	var unique: Array = []
	for p in sorted:
		if unique.is_empty() or unique[unique.size() - 1] != p:
			unique.append(p)
	if unique.size() <= 2:
		return unique
	var lower: Array = []
	for p2 in unique:
		while lower.size() >= 2 and _cross(lower[lower.size() - 2], lower[lower.size() - 1], p2) <= 0:
			lower.pop_back()
		lower.append(p2)
	var upper: Array = []
	for i in range(unique.size() - 1, -1, -1):
		var p3: Vector2i = unique[i]
		while upper.size() >= 2 and _cross(upper[upper.size() - 2], upper[upper.size() - 1], p3) <= 0:
			upper.pop_back()
		upper.append(p3)
	lower.pop_back()
	upper.pop_back()
	var hull: Array = []
	for p4 in lower:
		hull.append(p4)
	for p5 in upper:
		hull.append(p5)
	return hull


static func _far_distance_design(level: LevelDef, v: RefCounted) -> int:
	return level.garage_width + level.garage_height + int(v.length) + int(v.width) + 16


static func _translation_fixed_for_distance(angle: int, distance_design: int) -> Vector2i:
	var cos_fp: int = Trig.cos_fp(angle)
	var sin_fp: int = Trig.sin_fp(angle)
	var dist_fixed: int = distance_design * FIXED
	return Vector2i(
		round_div(cos_fp * dist_fixed, TRIG_SCALE),
		round_div(sin_fp * dist_fixed, TRIG_SCALE)
	)


static func sweep_polygon(level: LevelDef, vehicle_index: int, distance_design: int = -1) -> Array:
	## Convex hull of the vehicle footprint translated forward from 0 to the
	## given forward distance (design units). Default extends fully out of garage.
	var v = level.vehicles[vehicle_index]
	var corners: Array = vehicle_corners_fixed(v)
	var dist: int = distance_design if distance_design >= 0 else _far_distance_design(level, v)
	var trans: Vector2i = _translation_fixed_for_distance(v.pose_angle, dist)
	var moved: Array = translate_polygon(corners, trans.x, trans.y)
	var all_points: Array = []
	for p in corners:
		all_points.append(p)
	for p2 in moved:
		all_points.append(p2)
	return convex_hull(all_points)


static func forward_blocker_indices(level: LevelDef, vehicle_index: int) -> Array[int]:
	var out: Array[int] = []
	var sweep: Array = sweep_polygon(level, vehicle_index)
	for j in range(level.vehicles.size()):
		if j == vehicle_index:
			continue
		var corners: Array = vehicle_corners_fixed(level.vehicles[j])
		if polygons_intersect_closed(sweep, corners):
			out.append(j)
	return out


static func forward_blocker_ids(level: LevelDef, vehicle_index: int) -> Array[String]:
	var out: Array[String] = []
	for idx in forward_blocker_indices(level, vehicle_index):
		out.append(level.vehicles[idx].id)
	return out


static func expected_exit_paths(level: LevelDef) -> Array:
	var result: Array = []
	for i in range(level.vehicles.size()):
		result.append(forward_blocker_ids(level, i))
	return result


static func validate_layout_and_corridors(level: LevelDef) -> Array[String]:
	var errors: Array[String] = []
	if level.garage_width <= 0 or level.garage_height <= 0:
		errors.append("garage dimensions must be positive")
		return errors
	var gw_fixed: int = level.garage_width * FIXED
	var gh_fixed: int = level.garage_height * FIXED

	# Pose/footprint bounds.
	for i in range(level.vehicles.size()):
		var v = level.vehicles[i]
		if int(v.length) <= 0 or int(v.width) <= 0:
			errors.append("vehicle '%s' pose length and width must be positive" % v.id)
			continue
		if int(v.pose_angle) < 0 or int(v.pose_angle) > 359:
			errors.append("vehicle '%s' angle must be in 0..359" % v.id)
		var corners: Array = vehicle_corners_fixed(v)
		for p in corners:
			if int(p.x) < 0 or int(p.x) > gw_fixed or int(p.y) < 0 or int(p.y) > gh_fixed:
				errors.append(
					"vehicle '%s' footprint lies outside the %dx%d garage"
					% [v.id, level.garage_width, level.garage_height]
				)
				break
		# exitPaths refs
		var seen_listed: Dictionary = {}
		for raw_bid in v.exit_paths:
			var bid: String = str(raw_bid)
			if bid == v.id:
				errors.append("vehicle '%s' exitPaths references itself" % v.id)
			if seen_listed.has(bid):
				errors.append("vehicle '%s' exitPaths has duplicate blocker '%s'" % [v.id, bid])
			seen_listed[bid] = true
			if not level.vehicle_index_by_id.has(bid):
				errors.append("vehicle '%s' exitPaths references unknown vehicle '%s'" % [v.id, bid])

	# Pairwise footprints: closed intersection (overlap or touching) is rejected.
	for i in range(level.vehicles.size()):
		var a = level.vehicles[i]
		var ca: Array = vehicle_corners_fixed(a)
		for j in range(i + 1, level.vehicles.size()):
			var b = level.vehicles[j]
			var cb: Array = vehicle_corners_fixed(b)
			if polygons_intersect_closed(ca, cb):
				errors.append("footprints of vehicles '%s' and '%s' overlap or touch" % [a.id, b.id])

	# exitPaths must exactly match the forward sweep blockers.
	for i in range(level.vehicles.size()):
		var v2 = level.vehicles[i]
		var listed2: Array[String] = v2.exit_paths
		var listed_set: Dictionary = {}
		for raw_bid2 in listed2:
			listed_set[str(raw_bid2)] = true
		var expected_indices: Array[int] = forward_blocker_indices(level, i)
		var expected_set: Dictionary = {}
		for eidx in expected_indices:
			expected_set[level.vehicles[eidx].id] = true
		for raw_bid3 in listed2:
			var bid3: String = str(raw_bid3)
			if level.vehicle_index_by_id.has(bid3) and bid3 != v2.id and not expected_set.has(bid3):
				errors.append(
					"vehicle '%s' exitPaths lists '%s', which does not intersect its forward corridor"
					% [v2.id, bid3]
				)
		for eidx2 in expected_indices:
			var eid: String = level.vehicles[eidx2].id
			if not listed_set.has(eid):
				errors.append(
					"vehicle '%s' exitPaths is missing intersecting blocker '%s'"
					% [v2.id, eid]
				)
	return errors


static func is_unblocked_in_mask(level: LevelDef, garage_mask: int, vehicle_index: int) -> bool:
	var v = level.vehicles[vehicle_index]
	return (int(v.blocker_mask) & garage_mask) == 0


static func peel(level: LevelDef) -> Dictionary:
	## Repeatedly removes vehicles with no remaining blockers. Deterministic
	## order (lowest vehicle index first); removal only clears corridors.
	var remaining: int = level.all_vehicles_mask
	var removed_order: Array[int] = []
	var count: int = level.vehicles.size()
	while remaining != 0:
		var chosen: int = -1
		for i in range(count):
			if (remaining & (1 << i)) == 0:
				continue
			var v = level.vehicles[i]
			if (int(v.blocker_mask) & remaining) == 0:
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


static func contact_distance_fixed(level: LevelDef, vehicle_index: int, blocker_index: int) -> int:
	## Minimal forward translation (fixed-point distance units) at which the
	## moving vehicle's footprint first touches the blocker, or -1 if clear.
	## Monotonic binary search over convex swept hull + SAT; deterministic ints.
	var v = level.vehicles[vehicle_index]
	var b = level.vehicles[blocker_index]
	var corners: Array = vehicle_corners_fixed(v)
	var blocker_corners: Array = vehicle_corners_fixed(b)
	var far_design: int = _far_distance_design(level, v)
	var far_fixed: int = far_design * FIXED
	var cos_fp: int = Trig.cos_fp(v.pose_angle)
	var sin_fp: int = Trig.sin_fp(v.pose_angle)

	var hi: int = far_fixed
	var lo: int = 0
	# Ensure hi collides (it should for a blocker).
	if not _collides_by(hi, corners, blocker_corners, cos_fp, sin_fp):
		return -1
	while lo < hi:
		var mid: int = (lo + hi) / 2
		if _collides_by(mid, corners, blocker_corners, cos_fp, sin_fp):
			hi = mid
		else:
			lo = mid + 1
	return hi


static func _collides_by(
	distance_fixed: int,
	corners: Array,
	blocker_corners: Array,
	cos_fp: int,
	sin_fp: int
) -> bool:
	var dx: int = round_div(cos_fp * distance_fixed, TRIG_SCALE)
	var dy: int = round_div(sin_fp * distance_fixed, TRIG_SCALE)
	var moved: Array = translate_polygon(corners, dx, dy)
	var all_points: Array = []
	for p in corners:
		all_points.append(p)
	for p2 in moved:
		all_points.append(p2)
	var hull: Array = convex_hull(all_points)
	return polygons_intersect_closed(hull, blocker_corners)


static func nearest_blocker(level: LevelDef, garage_mask: int, vehicle_index: int) -> Dictionary:
	var v = level.vehicles[vehicle_index]
	var best_index: int = -1
	var best_dist: int = 2147483647
	for raw_bidx in v.blocker_indices:
		var bidx: int = int(raw_bidx)
		if (garage_mask & (1 << bidx)) == 0:
			continue
		var dist: int = contact_distance_fixed(level, vehicle_index, bidx)
		if dist < 0:
			continue
		if best_index == -1 or dist < best_dist or (dist == best_dist and bidx < best_index):
			best_index = bidx
			best_dist = dist
	if best_index == -1:
		return {}
	return {
		"ok": true,
		"blocked": true,
		"blocker_index": best_index,
		"blocker_id": level.vehicles[best_index].id,
		"distance_fixed": best_dist,
		"angle": int(v.pose_angle),
		"corridor_index": 0,
	}
