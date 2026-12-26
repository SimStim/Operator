extends Control
## Board renderer (Milestone 5): queues, waiting row, angled single-row bus
## terminal with drive lane and the separate CRT-camera-feed garage viewport.
## Rendering-only; never computes rules.

const Palette = preload("res://src/themes/default_palette.gd")
const TokenArt = preload("res://src/presentation/token_art.gd")
const BoardLayout = preload("res://src/presentation/board_layout.gd")
const FrankArt = preload("res://src/presentation/frank_art.gd")
const AssetArt = preload("res://src/presentation/asset_art.gd")

var level: RefCounted = null
var waiting_visual: Array[String] = []
var queues_remaining: Array = []  # one Array[String] per queue; index 0 is front
var highlight_slot: int = -1
var billboard_text: String = "Better Call Frank"
var billboard_active: bool = true:
	set(value):
		if billboard_active != value:
			billboard_active = value
			queue_redraw()

var vault_available: bool = true:
	set(value):
		if vault_available != value:
			vault_available = value
			queue_redraw()

var parking_shake_offset: Vector2 = Vector2.ZERO:
	set(value):
		parking_shake_offset = value
		queue_redraw()

var parking_warning: float = 0.0:
	set(value):
		parking_warning = value
		queue_redraw()

var vault_suction: float = 0.0:
	set(value):
		vault_suction = value
		queue_redraw()

var vault_target: Vector2 = Vector2.ZERO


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
	return BoardLayout.layout_metrics(size)


func garage_view_metrics() -> Dictionary:
	if level == null:
		return {}
	return BoardLayout.garage_view_metrics(size, int(level.garage_width), int(level.garage_height))


func garage_screen_rect() -> Rect2:
	var m: Dictionary = layout_metrics()
	return BoardLayout.garage_screen_rect(m["garage_rect"] as Rect2)


func garage_design_scale() -> float:
	return float(garage_view_metrics().get("scale", 1.0))


func garage_vehicle_visual_rect(vehicle_index: int) -> Dictionary:
	## Returns board-space center, unrotated size, and angle degrees for a
	## garage vehicle. Control rotation uses pivot center.
	if level == null or vehicle_index < 0 or vehicle_index >= level.vehicles.size():
		return {}
	var v = level.vehicles[vehicle_index]
	return BoardLayout.garage_vehicle_visual_rect(
		int(v.pose_x), int(v.pose_y), int(v.pose_angle),
		int(v.length), int(v.width), garage_view_metrics()
	)


func parking_bay_rect(bay: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	return BoardLayout.parking_bay_rect(parking_rect, p, float(m["gap"]), bay)


func parking_vehicle_visual(bay: int, footprint: Vector2i) -> Dictionary:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	return BoardLayout.parking_vehicle_visual(parking_rect, p, float(m["gap"]), bay, footprint)


func parking_vehicle_rect(bay: int, footprint: Vector2i) -> Rect2:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	return BoardLayout.parking_vehicle_rect(parking_rect, p, float(m["gap"]), bay, footprint)


func parking_lane_rect() -> Rect2:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	return BoardLayout.parking_lane_rect(parking_rect, p, float(m["gap"]))


func parking_lane_center_y() -> float:
	var m: Dictionary = layout_metrics()
	var parking_rect: Rect2 = m["parking_rect"]
	var p: int = max(1, level.parking_bays if level != null else 1)
	return BoardLayout.parking_lane_center_y(parking_rect, p, float(m["gap"]))


func frank_billboard_rect() -> Rect2:
	var m: Dictionary = layout_metrics()
	return BoardLayout.queue_billboard_rect(m["queue_rect"] as Rect2)


func vault_door_rect() -> Rect2:
	var m: Dictionary = layout_metrics()
	return BoardLayout.queue_vault_door_rect(m["queue_rect"] as Rect2)


func queue_tokens_rect() -> Rect2:
	var m: Dictionary = layout_metrics()
	return BoardLayout.queue_tokens_rect(m["queue_rect"] as Rect2)


func queue_token_center(queue_index: int, depth: int = 0) -> Vector2:
	## Board-space center of a queue tourist at `depth` from the waiting row
	## (0 = queue front nearest the waiting row), with fixed token diameter.
	var tokens_rect: Rect2 = queue_tokens_rect()
	var q_count: int = max(1, level.queues.size() if level != null else 1)
	var gap: float = clampf(tokens_rect.size.x * 0.015, 6.0, 18.0)
	var col: Rect2 = BoardLayout.queue_column_rect(tokens_rect, q_count, gap, clampi(queue_index, 0, q_count - 1))
	var token_d: float = BoardLayout.QUEUE_TOKEN_DIAMETER
	var step: float = token_d * 1.12
	var bottom_pad: float = clampf(tokens_rect.size.y * 0.05, 3.0, 10.0)
	return Vector2(col.get_center().x, tokens_rect.end.y - bottom_pad - token_d * 0.5 - float(depth) * step)


func waiting_slot_rect(slot: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var waiting_rect: Rect2 = m["waiting_rect"]
	var w_count: int = max(1, level.waiting_slots_count if level != null else 1)
	return BoardLayout.waiting_slot_rect(waiting_rect, w_count, float(m["gap"]), slot)


func waiting_slot_center(slot: int) -> Vector2:
	return waiting_slot_rect(slot).get_center()


func queue_column_rect(queue_index: int) -> Rect2:
	var m: Dictionary = layout_metrics()
	var q_rect: Rect2 = m["queue_rect"]
	var q_count: int = max(1, level.queues.size() if level != null else 1)
	return BoardLayout.queue_column_rect(q_rect, q_count, float(m["gap"]), queue_index)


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
	_draw_terminal_panel(parking_rect)

	_draw_queues(queue_rect)
	_draw_frank_billboard(queue_rect)
	_draw_waiting_row(waiting_rect)
	_draw_vault_door(queue_rect)
	_draw_parking(parking_rect)
	_draw_garage(garage_rect)


func _draw_frank_billboard(queue_rect: Rect2) -> void:
	var rect: Rect2 = BoardLayout.queue_billboard_rect(queue_rect)
	FrankArt.draw_billboard(self, rect, billboard_text, billboard_active)


func _draw_vault_door(queue_rect: Rect2) -> void:
	if not vault_available:
		return
	var rect: Rect2 = BoardLayout.queue_vault_door_rect(queue_rect)
	if rect.size.x <= 0.0 or rect.size.y <= 0.0:
		return
	var suction: float = clampf(vault_suction, 0.0, 1.0)
	var eased: float = suction * suction * (3.0 - 2.0 * suction)
	var draw_rect_box: Rect2 = rect.grow(rect.size.x * 0.045 * eased)
	# Subtle warm glow while vaulting pulls tourists into the door.
	if eased > 0.001:
		draw_rect(rect.grow(6.0), Color(0.96, 0.78, 0.31, 0.22 * eased), false, 3.0)
	AssetArt.draw_fit(self, AssetArt.VAULT_DOOR, draw_rect_box)


func _draw_queues(queue_rect: Rect2) -> void:
	var q_count: int = level.queues.size()
	if q_count <= 0:
		return
	var tokens_rect: Rect2 = BoardLayout.queue_tokens_rect(queue_rect)
	var gap: float = clampf(tokens_rect.size.x * 0.015, 6.0, 18.0)
	var token_d: float = BoardLayout.QUEUE_TOKEN_DIAMETER
	var step: float = token_d * 1.12
	for q2 in range(q_count):
		var col: Rect2 = BoardLayout.queue_column_rect(tokens_rect, q_count, gap, q2)
		var guide := Rect2(col.position + Vector2(col.size.x * 0.18, 3.0), Vector2(col.size.x * 0.64, col.size.y - 6.0))
		_draw_box(guide, Color(Palette.PANEL_LIGHT, 0.35), Color(Palette.BORDER, 0.4), 10, 1)
		var tokens: Array = queues_remaining[q2] if q2 < queues_remaining.size() else []
		for i in range(tokens.size()):
			var center: Vector2 = queue_token_center(q2, i)
			if center.y - token_d * 0.5 < tokens_rect.position.y + 2.0:
				break
			var adjusted: Dictionary = _apply_vault_suction(center, i, token_d)
			TokenArt.draw_tourist(self, adjusted["center"], float(adjusted["size"]), str(tokens[i]))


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
			var adjusted2: Dictionary = _apply_vault_suction(slot_rect.get_center(), 40 + i, d)
			TokenArt.draw_tourist(self, adjusted2["center"], float(adjusted2["size"]), waiting_visual[i])


func _draw_terminal_panel(parking_rect: Rect2) -> void:
	_draw_box(parking_rect, Color("#1a222b"), Palette.BORDER, 14, 2)
	# Drive lane below the platforms (buses enter from right, exit left).
	var lane: Rect2 = parking_lane_rect()
	lane.position += parking_shake_offset
	_draw_box(lane.grow(-1.0), Color("#121920"), Color(Palette.BORDER, 0.65), 8, 1)
	# Subtle dashed lane markings.
	var dash_w: float = clampf(lane.size.x * 0.035, 10.0, 22.0)
	var dash_y: float = lane.get_center().y - 1.0
	var x: float = lane.position.x + 16.0
	while x + dash_w < lane.end.x - 16.0:
		draw_rect(Rect2(x, dash_y, dash_w, 2.0), Color(Palette.NEUTRAL_MID, 0.24), true)
		x += dash_w * 2.2
	# Small painted lane direction markers (pointing left, toward the exit).
	var mark_y: float = lane.get_center().y
	for i in range(2):
		var mx: float = lane.position.x + lane.size.x * (0.16 + 0.11 * float(i))
		var s: float = clampf(lane.size.y * 0.16, 3.5, 7.0)
		draw_polyline(PackedVector2Array([
			Vector2(mx + s, mark_y - s),
			Vector2(mx - s * 0.6, mark_y),
			Vector2(mx + s, mark_y + s),
		]), Color(Palette.NEUTRAL_MID, 0.25), max(1.5, s * 0.35), true)


func _draw_parking(parking_rect: Rect2) -> void:
	var p: int = level.parking_bays
	var shake: Vector2 = parking_shake_offset
	var m: Dictionary = layout_metrics()
	var gap: float = float(m["gap"])
	# Keep platform markings above the drive lane and inside the terminal.
	var lane: Rect2 = parking_lane_rect()
	var clip_top: Rect2 = Rect2(parking_rect.position, Vector2(parking_rect.size.x, max(1.0, lane.position.y - parking_rect.position.y)))
	var clip_poly: PackedVector2Array = PackedVector2Array([
		clip_top.position,
		Vector2(clip_top.end.x, clip_top.position.y),
		clip_top.end,
		Vector2(clip_top.position.x, clip_top.end.y),
	])
	for bay in range(p):
		var raw_pts: PackedVector2Array = BoardLayout.parking_platform_polygon(parking_rect, p, gap, bay, 2.0)
		for i in range(raw_pts.size()):
			raw_pts[i] += shake
		var pieces: Array = Geometry2D.intersect_polygons(raw_pts, clip_poly)
		var poly: PackedVector2Array = raw_pts
		if not pieces.is_empty():
			var best: PackedVector2Array = pieces[0]
			for piece in pieces:
				if (piece as PackedVector2Array).size() > best.size():
					best = piece
			poly = best
		if poly.size() < 3:
			continue
		var fill: Color = Color("#222b35")
		var border: Color = Palette.BORDER
		if parking_warning > 0.0:
			var wt: float = clampf(parking_warning, 0.0, 1.0)
			border = Palette.WHITE.lerp(Color("#ffcb66"), wt)
			fill = fill.lerp(Color("#4a3a20"), wt * 0.6)
		draw_colored_polygon(poly, fill)
		var outline: PackedVector2Array = poly.duplicate()
		outline.append(poly[0])
		draw_polyline(outline, border, 2.0, true)
		# Front stop bar near the nose (NW) edge of the platform.
		var center: Vector2 = BoardLayout.parking_platform_center(parking_rect, p, gap, bay) + shake
		var ang: float = deg_to_rad(BoardLayout.TERMINAL_HEADING_DEG)
		var fwd := Vector2(cos(ang), sin(ang))
		var side := Vector2(-sin(ang), cos(ang))
		var slot: Vector2 = BoardLayout.parking_platform_slot_size(parking_rect, p, gap, bay)
		var nose: Vector2 = center + fwd * (slot.x * 0.5 - max(4.0, slot.x * 0.045))
		if clip_top.has_point(nose):
			draw_line(nose - side * slot.y * 0.35, nose + side * slot.y * 0.35, Color(Palette.NEUTRAL_MID, 0.55), 2.0, true)
	if parking_warning > 0.0:
		_draw_box(parking_rect, Color.TRANSPARENT, Color(Palette.WHITE, 0.4 + 0.5 * clampf(parking_warning, 0.0, 1.0)), 14, 3)


func _draw_garage(garage_rect: Rect2) -> void:
	# CRT camera-feed viewport: rounded plastic bezel, dark screen, glass sheen
	# (scanlines/vignette are drawn by GarageFxView above the vehicles).
	_draw_box(garage_rect, Color("#0b0f13"), Color("#2b3540"), 22, 4)
	var screen: Rect2 = BoardLayout.garage_screen_rect(garage_rect)
	_draw_box(screen.grow(2.0), Color("#05080a"), Color("#1a232c"), 16, 2)
	draw_rect(screen, Color("#0f171d"), true)
	# CRT rounded-screen corner masks.
	var corner_r: float = min(screen.size.x, screen.size.y) * 0.07
	for cy in [screen.position.y, screen.end.y]:
		for cx in [screen.position.x, screen.end.x]:
			var sx: float = 1.0 if cx == screen.position.x else -1.0
			var sy: float = 1.0 if cy == screen.position.y else -1.0
			draw_rect(Rect2(min(cx, cx + sx * corner_r), min(cy, cy + sy * corner_r), corner_r, corner_r), Color("#0b0f13"), true)
	# Power LED on the lower bezel.
	var led_c := Vector2(garage_rect.end.x - 16.0, garage_rect.end.y - 3.5)
	draw_circle(led_c, 2.2, Color("#e2645f"))
	draw_circle(led_c, 1.1, Color("#ffb0a8"))
	# Decorative ventilation notches on the top bezel.
	var notch_y: float = garage_rect.position.y + 3.0
	for i in range(5):
		var nx: float = garage_rect.position.x + garage_rect.size.x * 0.5 - 28.0 + float(i) * 14.0
		draw_line(Vector2(nx, notch_y), Vector2(nx + 7.0, notch_y), Color(Palette.NEUTRAL_MID, 0.35), 1.5, true)


func _apply_vault_suction(base_center: Vector2, token_index: int, base_size: float) -> Dictionary:
	var t: float = clampf(vault_suction, 0.0, 1.0)
	if t <= 0.001:
		return {"center": base_center, "size": base_size}
	var target: Vector2 = vault_target if vault_target != Vector2.ZERO else size * 0.5
	var eased: float = t * t * (3.0 - 2.0 * t)
	var ang: float = float(token_index) * 0.9 + t * TAU * 1.25
	var swirl_radius: float = (1.0 - eased) * min(size.x, size.y) * 0.06
	var swirl := Vector2(cos(ang), sin(ang)) * swirl_radius
	var center: Vector2 = base_center.lerp(target, eased) + swirl
	var sz: float = base_size * (1.0 - 0.72 * eased)
	return {"center": center, "size": max(2.0, sz)}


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
