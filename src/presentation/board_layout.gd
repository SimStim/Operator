extends RefCounted
## Pure presentation layout math for the level board (no gameplay rules).
## Shared by BoardView and headless calibration tests/tools.


static func layout_metrics(board_size: Vector2) -> Dictionary:
	var w: float = max(1.0, board_size.x)
	var h: float = max(1.0, board_size.y)
	var margin: float = clampf(w * 0.032, 10.0, 26.0)
	var gap: float = clampf(h * 0.011, 8.0, 16.0)
	var top_bar: float = clampf(h * 0.065, 40.0, 78.0)
	var queue_h: float = h * 0.235
	var waiting_h: float = h * 0.135
	var parking_h: float = h * 0.175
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
	var gw: int = max(1, garage_width)
	var gh: int = max(1, garage_height)
	var pad: float = clampf(min(garage_rect.size.x, garage_rect.size.y) * 0.06, 8.0, 24.0)
	var avail := Rect2(garage_rect.position + Vector2(pad, pad), garage_rect.size - Vector2(pad, pad) * 2.0)
	var scale: float = min(avail.size.x / float(gw), avail.size.y / float(gh))
	var design_size := Vector2(gw, gh) * scale
	var origin: Vector2 = garage_rect.position + (garage_rect.size - design_size) * 0.5
	return {
		"rect": garage_rect,
		"scale": scale,
		"origin": origin,
		"design_size": design_size,
	}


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
	## P>=4 uses two rows to keep vehicles large enough to read on portrait
	## phones; P<4 (synthetic/debug levels) stays in one row.
	var p: int = max(1, parking_bays)
	var rows: int = 2 if p >= 4 else 1
	var cols: int = 1 if rows == 1 else int(ceil(float(p) / float(rows)))
	var row_gap: float = gap if rows > 1 else 0.0
	var row_h: float = (parking_rect.size.y - row_gap * float(rows - 1)) / float(rows)
	var bay_w: float = (parking_rect.size.x - gap * float(cols - 1)) / float(cols)
	var row_counts: Array[int] = []
	for r in range(rows):
		if r == 0:
			row_counts.append(cols)
		else:
			var remaining: int = p - cols * r
			row_counts.append(min(cols, remaining))
	return {
		"rows": rows,
		"cols": cols,
		"row_gap": row_gap,
		"row_h": row_h,
		"bay_w": bay_w,
		"row_counts": row_counts,
	}


static func parking_bay_rect(parking_rect: Rect2, parking_bays: int, gap: float, bay: int) -> Rect2:
	var info: Dictionary = parking_bay_layout(parking_rect, parking_bays, gap)
	var rows: int = int(info["rows"])
	var cols: int = int(info["cols"])
	var p: int = max(1, parking_bays)
	var safe_bay: int = clampi(bay, 0, p - 1)
	var row: int = safe_bay / cols if rows > 1 else 0
	if row >= rows:
		row = rows - 1
	var col: int = safe_bay - row * cols
	var row_counts: Array = info["row_counts"]
	var count_in_row: int = int(row_counts[row]) if row < row_counts.size() else cols
	var bay_w: float = float(info["bay_w"])
	var row_h: float = float(info["row_h"])
	var row_gap: float = float(info["row_gap"])
	var total_w: float = bay_w * float(count_in_row) + gap * float(max(0, count_in_row - 1))
	var x0: float = parking_rect.position.x + (parking_rect.size.x - total_w) * 0.5
	var x: float = x0 + float(col) * (bay_w + gap)
	var y: float = parking_rect.position.y + float(row) * (row_h + row_gap)
	return Rect2(x, y, bay_w, row_h)


static func parking_vehicle_rect(bay_rect: Rect2, footprint: Vector2i) -> Rect2:
	var margin: float = min(bay_rect.size.x, bay_rect.size.y) * 0.12
	var inner: Rect2 = bay_rect.grow(-margin)
	var aspect: float = float(max(1, footprint.x)) / float(max(1, footprint.y))
	var w: float = inner.size.x
	var h: float = w / aspect
	if h > inner.size.y:
		h = inner.size.y
		w = h * aspect
	var pos: Vector2 = inner.position + (inner.size - Vector2(w, h)) * 0.5
	return Rect2(pos, Vector2(w, h))


static func waiting_slot_rect(waiting_rect: Rect2, waiting_slots: int, gap: float, slot: int) -> Rect2:
	var w_count: int = max(1, waiting_slots)
	var slot_w: float = (waiting_rect.size.x - gap * float(w_count - 1)) / float(w_count)
	return Rect2(
		waiting_rect.position.x + float(slot) * (slot_w + gap),
		waiting_rect.position.y,
		slot_w,
		waiting_rect.size.y
	)


static func queue_column_rect(queue_rect: Rect2, queue_count: int, gap: float, queue_index: int) -> Rect2:
	var q_count: int = max(1, queue_count)
	var col_w: float = (queue_rect.size.x - gap * float(q_count - 1)) / float(q_count)
	return Rect2(
		queue_rect.position.x + float(queue_index) * (col_w + gap),
		queue_rect.position.y,
		col_w,
		queue_rect.size.y
	)
