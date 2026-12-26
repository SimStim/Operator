extends RefCounted
## Pure presentation layout math for the level board (no gameplay rules).
## Shared by BoardView and headless calibration tests/tools.
##
## Milestone 5 terminal layout: all parking platforms sit in ONE horizontal
## row, each angled at 45 degrees (buses nose-in pointing upper-left, heading
## 225 in screen coordinates). A drive lane below the platforms carries
## arriving buses from the right and full buses reverse out before leaving
## to the left. Vehicle display sizes in the terminal are independent of the
## garage camera feed scale.

const TERMINAL_HEADING_DEG: float = 225.0
const TERMINAL_ENTRY_HEADING_DEG: float = 180.0
const TERMINAL_EXIT_HEADING_DEG: float = 180.0
const TERMINAL_ANGLE_RAD: float = PI * 0.25
## Widest frozen bus footprint is the double-decker (330 x 110). The approach
## lane targets that width +25% so a single bus fits vertically.
const MAX_BUS_WIDTH: float = 110.0
const LANE_HEIGHT: float = MAX_BUS_WIDTH * 1.25
## Fixed logical diameter for every queue tourist: queue columns do not shrink
## tokens as the feed grows; overflow simply stays out of view at the top.
const QUEUE_TOKEN_DIAMETER: float = 44.0
## Cropped CRT monitor overlay art and the semi-transparent glass aperture
## inside it (texture pixels). The overlay is cover-fitted into garage_rect.
const CRT_MONITOR_SIZE: Vector2 = Vector2(780.0, 670.0)
const CRT_MONITOR_APERTURE: Rect2 = Rect2(39.0, 50.0, 699.0, 529.0)


static func layout_metrics(board_size: Vector2) -> Dictionary:
	var w: float = max(1.0, board_size.x)
	var h: float = max(1.0, board_size.y)
	var margin: float = clampf(w * 0.032, 10.0, 26.0)
	var gap: float = clampf(h * 0.011, 8.0, 16.0)
	var top_bar: float = clampf(h * 0.065, 40.0, 78.0)
	var queue_h: float = h * 0.215
	var waiting_h: float = h * 0.055
	# Keep the platform zone height identical to the old terminal layout while
	# trading waiting-row height for a full bus-width approach lane.
	var lane_gap: float = clampf(gap * 0.5, 4.0, 10.0)
	var old_parking_h: float = h * 0.20
	var old_lane_h: float = clampf(old_parking_h * 0.18, 26.0, 52.0)
	var platform_zone_h: float = max(1.0, old_parking_h - old_lane_h - lane_gap)
	var parking_h: float = platform_zone_h + lane_gap + LANE_HEIGHT
	var y: float = top_bar + margin * 0.25
	var queue_rect := Rect2(margin, y, w - margin * 2.0, queue_h)
	var waiting_rect := Rect2(margin, queue_rect.end.y + gap, w - margin * 2.0, waiting_h)
	var parking_rect := Rect2(margin, waiting_rect.end.y + gap, w - margin * 2.0, parking_h)
	var garage_top: float = parking_rect.end.y + gap
	var garage_rect := Rect2(margin, garage_top, w - margin * 2.0, max(1.0, h - garage_top - margin * 0.8))
	return {
		"margin": margin,
		"gap": gap,
		"top_bar": top_bar,
		"queue_rect": queue_rect,
		"waiting_rect": waiting_rect,
		"parking_rect": parking_rect,
		"garage_rect": garage_rect,
	}


static func garage_view_metrics(board_size: Vector2, garage_width: int, garage_height: int) -> Dictionary:
	var m: Dictionary = layout_metrics(board_size)
	var garage_rect: Rect2 = m["garage_rect"]
	var screen_rect: Rect2 = garage_screen_rect(garage_rect)
	var gw: int = max(1, garage_width)
	var gh: int = max(1, garage_height)
	var pad: float = clampf(min(screen_rect.size.x, screen_rect.size.y) * 0.06, 8.0, 24.0)
	var avail := Rect2(screen_rect.position + Vector2(pad, pad), screen_rect.size - Vector2(pad, pad) * 2.0)
	var scale: float = min(avail.size.x / float(gw), avail.size.y / float(gh))
	var design_size := Vector2(gw, gh) * scale
	var origin: Vector2 = screen_rect.position + (screen_rect.size - design_size) * 0.5
	return {
		"rect": garage_rect,
		"screen_rect": screen_rect,
		"scale": scale,
		"origin": origin,
		"design_size": design_size,
	}


static func garage_monitor_source_rect(garage_rect: Rect2) -> Rect2:
	var gw: float = max(1.0, garage_rect.size.x)
	var gh: float = max(1.0, garage_rect.size.y)
	var scale: float = maxf(gw / CRT_MONITOR_SIZE.x, gh / CRT_MONITOR_SIZE.y)
	var visible: Vector2 = Vector2(gw / scale, gh / scale)
	return Rect2((CRT_MONITOR_SIZE - visible) * 0.5, visible)


static func garage_screen_rect(garage_rect: Rect2) -> Rect2:
	## Map the monitor art's translucent screen aperture into board space
	## after the cover-fit crop into garage_rect.
	var gw: float = max(1.0, garage_rect.size.x)
	var gh: float = max(1.0, garage_rect.size.y)
	var src: Rect2 = garage_monitor_source_rect(garage_rect)
	var visible_ap: Rect2 = CRT_MONITOR_APERTURE.intersection(src)
	if visible_ap.size.x <= 1.0 or visible_ap.size.y <= 1.0:
		return garage_rect.grow(-6.0)
	var sx: float = gw / src.size.x
	var sy: float = gh / src.size.y
	var pos: Vector2 = garage_rect.position + (visible_ap.position - src.position) * Vector2(sx, sy)
	return Rect2(pos, Vector2(visible_ap.size.x * sx, visible_ap.size.y * sy))


static func garage_vehicle_visual_rect(
	pose_x: int,
	pose_y: int,
	pose_angle: int,
	length: int,
	width: int,
	garage_metrics: Dictionary
) -> Dictionary:
	var scale: float = float(garage_metrics.get("scale", 1.0))
	var origin: Vector2 = garage_metrics.get("origin", Vector2.ZERO)
	var center: Vector2 = origin + Vector2(float(pose_x), float(pose_y)) * scale
	var dims := Vector2(float(length), float(width)) * scale
	return {
		"center": center,
		"size": dims.max(Vector2(4.0, 4.0)),
		"angle": float(pose_angle),
	}


static func parking_bay_layout(parking_rect: Rect2, parking_bays: int, gap: float) -> Dictionary:
	## Single horizontal row of angled platforms above a drive lane.
	var p: int = max(1, parking_bays)
	var lane_h: float = minf(LANE_HEIGHT, maxf(1.0, parking_rect.size.y - 1.0))
	var platform_h: float = max(1.0, parking_rect.size.y - lane_h)
	var bay_w: float = (parking_rect.size.x - gap * float(p - 1)) / float(p)
	var lane_gap: float = clampf(gap * 0.5, 4.0, 10.0)
	var platform_zone_h: float = max(1.0, platform_h - lane_gap)
	return {
		"rows": 1,
		"cols": p,
		"row_gap": 0.0,
		"row_h": platform_zone_h,
		"bay_w": bay_w,
		"pitch": bay_w + gap,
		"lane_h": lane_h,
		"lane_gap": lane_gap,
		"platform_h": platform_h,
		"platform_zone_h": platform_zone_h,
		"row_counts": [p],
		"slot_angle_deg": TERMINAL_HEADING_DEG,
	}


static func parking_lane_rect(parking_rect: Rect2, parking_bays: int, gap: float) -> Rect2:
	var info: Dictionary = parking_bay_layout(parking_rect, parking_bays, gap)
	var lane_h: float = float(info["lane_h"])
	return Rect2(parking_rect.position.x + 4.0, parking_rect.end.y - lane_h, parking_rect.size.x - 8.0, lane_h)


static func parking_lane_center_y(parking_rect: Rect2, parking_bays: int, gap: float) -> float:
	return parking_lane_rect(parking_rect, parking_bays, gap).get_center().y


static func parking_bay_rect(parking_rect: Rect2, parking_bays: int, gap: float, bay: int) -> Rect2:
	var info: Dictionary = parking_bay_layout(parking_rect, parking_bays, gap)
	var p: int = max(1, parking_bays)
	var safe_bay: int = clampi(bay, 0, p - 1)
	var bay_w: float = float(info["bay_w"])
	var x: float = parking_rect.position.x + float(safe_bay) * (bay_w + gap)
	var zone_h: float = float(info["platform_zone_h"])
	return Rect2(x, parking_rect.position.y, bay_w, zone_h)


static func parking_platform_center(parking_rect: Rect2, parking_bays: int, gap: float, bay: int) -> Vector2:
	var bay_rect: Rect2 = parking_bay_rect(parking_rect, parking_bays, gap, bay)
	return bay_rect.get_center()


static func parking_platform_slot_size(parking_rect: Rect2, parking_bays: int, gap: float, bay: int) -> Vector2:
	## Visual platform marking size (length along heading, then width).
	var info: Dictionary = parking_bay_layout(parking_rect, parking_bays, gap)
	var zone_h: float = float(info["platform_zone_h"])
	var pitch: float = float(info["pitch"])
	var perp_space: float = pitch * sin(TERMINAL_ANGLE_RAD)
	var slot_w: float = max(14.0, perp_space * 0.86)
	var slot_l: float = max(34.0, zone_h * sqrt(2.0) - slot_w)
	# Keep the rotated bounding box inside the platform zone vertically.
	var max_vert: float = zone_h * 0.96
	var vert_box: float = (slot_l + slot_w) / sqrt(2.0)
	if vert_box > max_vert and vert_box > 0.0:
		var factor: float = max_vert / vert_box
		slot_l *= factor
		slot_w *= factor
	# Let slots be a bit wider than the actual bus for a visible platform edge.
	return Vector2(slot_l, slot_w)


static func parking_platform_polygon(parking_rect: Rect2, parking_bays: int, gap: float, bay: int, inset: float = 0.0) -> PackedVector2Array:
	var center: Vector2 = parking_platform_center(parking_rect, parking_bays, gap, bay)
	var slot: Vector2 = parking_platform_slot_size(parking_rect, parking_bays, gap, bay)
	var hl: float = max(1.0, slot.x * 0.5 - inset)
	var hw: float = max(1.0, slot.y * 0.5 - inset)
	var ang: float = deg_to_rad(TERMINAL_HEADING_DEG)
	var fx := Vector2(cos(ang), sin(ang))
	var fy := Vector2(-sin(ang), cos(ang))
	var pts: PackedVector2Array = PackedVector2Array([
		center + fx * hl + fy * hw,
		center + fx * hl - fy * hw,
		center - fx * hl - fy * hw,
		center - fx * hl + fy * hw,
	])
	return pts


static func parking_vehicle_visual(parking_rect: Rect2, parking_bays: int, gap: float, bay: int, footprint: Vector2i) -> Dictionary:
	## Returns {center, size, angle, heading_deg, bay_center} for a parked bus.
	## The display size is fitted independently to the terminal platform scale.
	var info: Dictionary = parking_bay_layout(parking_rect, parking_bays, gap)
	var center: Vector2 = parking_platform_center(parking_rect, parking_bays, gap, bay)
	var zone_h: float = float(info["platform_zone_h"])
	var pitch: float = float(info["pitch"])
	var perp_space: float = pitch * sin(TERMINAL_ANGLE_RAD)
	var max_w: float = max(8.0, perp_space * 0.80)
	var max_vert: float = zone_h * 0.86
	var fp_l: float = float(max(1, footprint.x))
	var fp_w: float = float(max(1, footprint.y))
	# Rotated vertical bounding box of a rectangle at 45 deg is (L + W) / sqrt(2).
	var max_sum: float = max_vert * sqrt(2.0)
	var scale_w: float = max_w / fp_w
	var scale_l: float = max_sum / (fp_l + fp_w)
	# Keep the rotated bus on-screen horizontally (symmetric board margins).
	var screen_w: float = parking_rect.size.x + 2.0 * parking_rect.position.x
	var max_half_x: float = max(4.0, min(center.x - 2.0, screen_w - center.x - 2.0))
	var scale_x: float = (max_half_x * 2.0 * sqrt(2.0)) / max(1.0, fp_l + fp_w)
	var scale: float = min(scale_w, scale_l, scale_x)
	var size: Vector2 = Vector2(fp_l, fp_w) * max(0.02, scale)
	return {
		"center": center,
		"size": size.max(Vector2(4.0, 3.0)),
		"angle": TERMINAL_HEADING_DEG,
		"heading_deg": TERMINAL_HEADING_DEG,
		"bay_center": center,
	}


static func parking_vehicle_rect(parking_rect: Rect2, parking_bays: int, gap: float, bay: int, footprint: Vector2i) -> Rect2:
	## Axis-aligned bounding rectangle of the rotated terminal vehicle.
	var vis: Dictionary = parking_vehicle_visual(parking_rect, parking_bays, gap, bay, footprint)
	var center: Vector2 = vis["center"]
	var size: Vector2 = vis["size"]
	var ang: float = deg_to_rad(float(vis["angle"]))
	var ca: float = abs(cos(ang))
	var sa: float = abs(sin(ang))
	var half := Vector2(size.x * ca + size.y * sa, size.x * sa + size.y * ca) * 0.5
	return Rect2(center - half, half * 2.0)


static func waiting_slot_rect(waiting_rect: Rect2, waiting_slots: int, gap: float, slot: int) -> Rect2:
	var w_count: int = max(1, waiting_slots)
	var safe_slot: int = clampi(slot, 0, w_count - 1)
	if w_count <= 14:
		var single_w: float = (waiting_rect.size.x - gap * float(w_count - 1)) / float(w_count)
		return Rect2(
			waiting_rect.position.x + float(safe_slot) * (single_w + gap),
			waiting_rect.position.y,
			single_w,
			waiting_rect.size.y
		)
	# More than 14 slots: split into two rows inside the same vertical space.
	var cols: int = int(ceil(float(w_count) / 2.0))
	var row_gap: float = clampf(gap * 0.35, 3.0, 6.0)
	var slot_h: float = max(1.0, (waiting_rect.size.y - row_gap) / 2.0)
	var slot_w: float = max(1.0, (waiting_rect.size.x - gap * float(cols - 1)) / float(cols))
	var row: int = safe_slot / cols
	var col: int = safe_slot % cols
	var row_count: int = cols if row == 0 else w_count - cols
	var centered_offset: float = float(cols - row_count) * 0.5
	return Rect2(
		waiting_rect.position.x + (float(col) + centered_offset) * (slot_w + gap),
		waiting_rect.position.y + float(row) * (slot_h + row_gap),
		slot_w,
		slot_h
	)


static func queue_header_rects(queue_rect: Rect2) -> Dictionary:
	## Top row of the queue panel: 3:1 Frank billboard on the left and a square
	## interactive vault-door image on the right, both sharing one height.
	const BILLBOARD_ASPECT: float = 3.0
	var side_pad: float = clampf(queue_rect.size.x * 0.03, 6.0, 18.0)
	var gap: float = clampf(queue_rect.size.x * 0.018, 5.0, 14.0)
	var top_pad: float = clampf(queue_rect.size.y * 0.02, 4.0, 8.0)
	var post_gap: float = clampf(queue_rect.size.y * 0.06, 10.0, 16.0)
	var avail_w: float = max(1.0, queue_rect.size.x - 2.0 * side_pad - gap)
	var width_based_h: float = avail_w / (BILLBOARD_ASPECT + 1.0)
	var height_based_h: float = max(24.0, queue_rect.size.y - top_pad - post_gap - 2.0 - 90.0)
	var door_side: float = minf(width_based_h, height_based_h)
	var billboard_w: float = door_side * BILLBOARD_ASPECT
	var total_w: float = billboard_w + gap + door_side
	var x0: float = queue_rect.position.x + (queue_rect.size.x - total_w) * 0.5
	var y0: float = queue_rect.position.y + top_pad
	return {
		"billboard": Rect2(x0, y0, billboard_w, door_side),
		"vault_door": Rect2(x0 + billboard_w + gap, y0, door_side, door_side),
	}


static func queue_billboard_rect(queue_rect: Rect2) -> Rect2:
	## Interactive "Better Call Frank" billboard in the upper queue area.
	return queue_header_rects(queue_rect)["billboard"] as Rect2


static func queue_vault_door_rect(queue_rect: Rect2) -> Rect2:
	## Interactive vault-door image beside the billboard (triggers vaulting).
	return queue_header_rects(queue_rect)["vault_door"] as Rect2


static func queue_tokens_rect(queue_rect: Rect2) -> Rect2:
	## Tourist columns run the full queue panel height (just below the top
	## menu); the billboard/vault-door header simply overlaps the upper part.
	return Rect2(queue_rect.position.x, queue_rect.position.y, queue_rect.size.x, max(1.0, queue_rect.size.y - 2.0))


static func queue_column_rect(queue_rect: Rect2, queue_count: int, gap: float, queue_index: int) -> Rect2:
	var q_count: int = max(1, queue_count)
	var col_w: float = (queue_rect.size.x - gap * float(q_count - 1)) / float(q_count)
	return Rect2(
		queue_rect.position.x + float(queue_index) * (col_w + gap),
		queue_rect.position.y,
		col_w,
		queue_rect.size.y
	)
