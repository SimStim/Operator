extends Control
## Grey-box board renderer: queues, waiting row, parking bays and the separate
## garage camera viewport. Rendering-only; never computes rules.

const Palette = preload("res://src/themes/default_palette.gd")
const TokenArt = preload("res://src/presentation/token_art.gd")

var level: RefCounted = null
var waiting_visual: Array[String] = []
var queues_remaining: Array = []  # one Array[String] per queue; index 0 is front
var highlight_slot: int = -1

var parking_shake_offset: Vector2 = Vector2.ZERO:
	set(value):
		parking_shake_offset = value
		queue_redraw()

var parking_warning: float = 0.0:
	set(value):
		parking_warning = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(false)


func bind_level(p_level: RefCounted) -> void:
	level = p_level
	waiting_visual = []
	queues_remaining = []
	highlight_slot = -1
	queue_redraw()


func layout_metrics() -> Dictionary:
	var w: float = max(1.0, size.x)
	var h: float = max(1.0, size.y)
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


func garage_view_metrics() -> Dictionary:
	if level == null:
		return {}
	var m: Dictionary = layout_metrics()
	var garage_rect: Rect2 = m["garage_rect"]
	var gw: int = max(1, int(level.garage_width))
	var gh: int = max(1, int(level.garage_height))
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


func garage_design_scale() -> float:
	return float(garage_view_metrics().get("scale", 1.0))


func garage_vehicle_visual_rect(vehicle_index: int) -> Dictionary:
	## Returns board-space center, unrotated size, and angle degrees for a
	## garage vehicle. Control rotation uses pivot center.
	if level == null or vehicle_index < 0 or vehicle_index >= level.vehicles.size():
		return {}
	var v = level.vehicles[vehicle_index]
	var gm: Dictionary = garage_view_metrics()
	var scale: float = float(gm.get("scale", 1.0))
	var origin: Vector2 = gm.get("origin", Vector2.ZERO)
	var center: Vector2 = origin + Vector2(float(v.pose_x), float(v.pose_y)) * scale
	var dims := Vector2(float(v.length), float(v.width)) * scale
	return {
		"center": center,
		"size": dims.max(Vector2(4.0, 4.0)),
		"angle": float(v.pose_angle),
	}


func parking_bay_rect(bay: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	var gap: float = float(m["gap"])
	var bay_w: float = (parking_rect.size.x - gap * float(p - 1)) / float(p)
	return Rect2(
		parking_rect.position.x + float(bay) * (bay_w + gap),
		parking_rect.position.y,
		bay_w,
		parking_rect.size.y
	)


func parking_vehicle_rect(bay: int, footprint: Vector2i) -> Rect2:
	var bay_rect: Rect2 = parking_bay_rect(bay)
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


func waiting_slot_rect(slot: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var waiting_rect: Rect2 = m["waiting_rect"]
	var w_count: int = max(1, level.waiting_slots_count if level != null else 1)
	var gap: float = float(m["gap"])
	var slot_w: float = (waiting_rect.size.x - gap * float(w_count - 1)) / float(w_count)
	return Rect2(
		waiting_rect.position.x + float(slot) * (slot_w + gap),
		waiting_rect.position.y,
		slot_w,
		waiting_rect.size.y
	)


func waiting_slot_center(slot: int) -> Vector2:
	return waiting_slot_rect(slot).get_center()


func queue_column_rect(queue_index: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var q_rect: Rect2 = m["queue_rect"]
	var q_count: int = max(1, level.queues.size() if level != null else 1)
	var gap: float = float(m["gap"])
	var col_w: float = (q_rect.size.x - gap * float(q_count - 1)) / float(q_count)
	return Rect2(
		q_rect.position.x + float(queue_index) * (col_w + gap),
		q_rect.position.y,
		col_w,
		q_rect.size.y
	)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	if level == null or size.x <= 0.0 or size.y <= 0.0:
		return
	var m: Dictionary = layout_metrics()
	var queue_rect: Rect2 = m["queue_rect"]
	var waiting_rect: Rect2 = m["waiting_rect"]
	var parking_rect: Rect2 = m["parking_rect"]
	var garage_rect: Rect2 = m["garage_rect"]

	_draw_box(queue_rect, Palette.PANEL, Palette.BORDER, 14, 2)
	_draw_box(waiting_rect, Palette.PANEL, Palette.BORDER, 14, 2)
	_draw_box(parking_rect, Palette.PANEL, Palette.BORDER, 14, 2)
	_draw_box(garage_rect, Palette.PANEL, Palette.BORDER, 14, 2)

	_draw_queues(queue_rect)
	_draw_waiting_row(waiting_rect)
	_draw_parking(parking_rect)
	_draw_garage(garage_rect)


func _draw_queues(queue_rect: Rect2) -> void:
	var q_count: int = level.queues.size()
	if q_count <= 0:
		return
	var max_count: int = 1
	for q in range(q_count):
		if q < queues_remaining.size():
			max_count = max(max_count, _array_size(queues_remaining[q]))
	var gap: float = clampf(queue_rect.size.x * 0.015, 6.0, 18.0)
	var col_w: float = (queue_rect.size.x - gap * float(q_count - 1)) / float(q_count)
	var avail_h: float = max(1.0, queue_rect.size.y * 0.88)
	var token_d: float = min(col_w * 0.42, avail_h / (float(max_count) * 1.18))
	token_d = clampf(token_d, 7.0, 24.0)
	var step: float = token_d * 1.12
	var bottom_pad: float = clampf(queue_rect.size.y * 0.06, 4.0, 12.0)
	for q2 in range(q_count):
		var col: Rect2 = queue_column_rect(q2)
		var guide := Rect2(col.position + Vector2(col.size.x * 0.18, 4.0), Vector2(col.size.x * 0.64, col.size.y - 8.0))
		_draw_box(guide, Color(Palette.PANEL_LIGHT, 0.35), Color(Palette.BORDER, 0.4), 10, 1)
		var tokens: Array = queues_remaining[q2] if q2 < queues_remaining.size() else []
		for i in range(tokens.size()):
			var center: Vector2 = Vector2(
				col.get_center().x,
				queue_rect.end.y - bottom_pad - token_d * 0.5 - float(i) * step
			)
			if center.y - token_d * 0.5 < queue_rect.position.y + 2.0:
				break
			TokenArt.draw_tourist(self, center, token_d, str(tokens[i]))


func _array_size(arr: Variant) -> int:
	if typeof(arr) == TYPE_ARRAY:
		return (arr as Array).size()
	return 0


func _draw_waiting_row(_waiting_rect: Rect2) -> void:
	var w_count: int = level.waiting_slots_count
	for i in range(w_count):
		var slot_rect: Rect2 = waiting_slot_rect(i)
		var is_highlight: bool = (i == highlight_slot)
		var bg: Color = Palette.PANEL_LIGHT if not is_highlight else Color("#3a4654")
		var border: Color = Palette.BORDER if not is_highlight else Palette.WHITE
		_draw_box(slot_rect, bg, border, 12, 3 if is_highlight else 2)
		if i < waiting_visual.size() and waiting_visual[i] != "":
			var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
			TokenArt.draw_tourist(self, slot_rect.get_center(), d, waiting_visual[i])


func _draw_parking(parking_rect: Rect2) -> void:
	var p: int = level.parking_bays
	var shake: Vector2 = parking_shake_offset
	for bay in range(p):
		var bay_rect: Rect2 = parking_bay_rect(bay)
		var rect: Rect2 = Rect2(bay_rect.position + shake, bay_rect.size)
		var fill: Color = Color("#222b35")
		var border: Color = Palette.BORDER
		if parking_warning > 0.0:
			border = Palette.WHITE.lerp(Color("#ffcb66"), clampf(parking_warning, 0.0, 1.0))
			fill = fill.lerp(Color("#4a3a20"), clampf(parking_warning, 0.0, 1.0) * 0.6)
		_draw_box(rect.grow(-2.0), fill, border, 12, 2)
		var notch_w: float = rect.size.x * 0.26
		draw_rect(
			Rect2(rect.get_center().x - notch_w * 0.5, rect.position.y + 8.0, notch_w, 4.0),
			Color(Palette.NEUTRAL_MID, 0.35),
			true
		)
	if parking_warning > 0.0:
		_draw_box(parking_rect, Color.TRANSPARENT, Color(Palette.WHITE, 0.4 + 0.5 * clampf(parking_warning, 0.0, 1.0)), 14, 3)


func _draw_garage(garage_rect: Rect2) -> void:
	# Separate garage camera feed viewport: no grid, just a dark frame with
	# corner brackets and a subtle vignette.
	var inner := garage_rect.grow(-6.0)
	draw_rect(inner, Color("#10161c"), true)
	var corner: float = clampf(min(inner.size.x, inner.size.y) * 0.08, 12.0, 28.0)
	var w: float = 3.0
	var c: Color = Color(Palette.NEUTRAL_MID, 0.55)
	# Top-left, top-right, bottom-left, bottom-right brackets.
	draw_line(inner.position + Vector2(0, corner), inner.position, c, w)
	draw_line(inner.position, inner.position + Vector2(corner, 0), c, w)
	draw_line(Vector2(inner.end.x - corner, inner.position.y), Vector2(inner.end.x, inner.position.y), c, w)
	draw_line(Vector2(inner.end.x, inner.position.y), Vector2(inner.end.x, inner.position.y + corner), c, w)
	draw_line(Vector2(inner.position.x, inner.end.y - corner), Vector2(inner.position.x, inner.end.y), c, w)
	draw_line(Vector2(inner.position.x, inner.end.y), Vector2(inner.position.x + corner, inner.end.y), c, w)
	draw_line(Vector2(inner.end.x - corner, inner.end.y), inner.end, c, w)
	draw_line(Vector2(inner.end.x, inner.end.y - corner), inner.end, c, w)


func _draw_box(rect: Rect2, fill: Color, border: Color, radius: int, border_width: int) -> void:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.border_width_left = border_width
	style.border_width_top = border_width
	style.border_width_right = border_width
	style.border_width_bottom = border_width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.anti_aliasing = true
	draw_style_box(style, rect)
