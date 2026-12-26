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

var queue_visual_offsets: Array[float] = []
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


func queue_token_step() -> float:
	return BoardLayout.QUEUE_TOKEN_DIAMETER * 1.12


func queue_visual_offset(queue_index: int) -> float:
	if queue_index < 0 or queue_index >= queue_visual_offsets.size():
		return 0.0
	return queue_visual_offsets[queue_index]


func set_queue_visual_offset(queue_index: int, offset: float) -> void:
	if queue_index < 0:
		return
	while queue_visual_offsets.size() <= queue_index:
		queue_visual_offsets.append(0.0)
	if is_equal_approx(queue_visual_offsets[queue_index], offset):
		return
	queue_visual_offsets[queue_index] = offset
	queue_redraw()


func clear_queue_visual_offsets() -> void:
	if queue_visual_offsets.is_empty():
		return
	queue_visual_offsets.clear()
	queue_redraw()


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

	_draw_upper_background(queue_rect, waiting_rect)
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
	var token_d: float = BoardLayout.QUEUE_TOKEN_DIAMETER
	var step: float = token_d * 1.12
	for q2 in range(q_count):
		var tokens: Array = queues_remaining[q2] if q2 < queues_remaining.size() else []
		var q_offset: float = queue_visual_offset(q2)
		for i in range(tokens.size()):
			var center: Vector2 = queue_token_center(q2, i) + Vector2(0.0, q_offset)
			if center.y - token_d * 0.5 < tokens_rect.position.y + 2.0:
				break
			var adjusted: Dictionary = _apply_vault_suction(center, i, token_d)
			TokenArt.draw_tourist(self, adjusted["center"], float(adjusted["size"]), str(tokens[i]))


func _array_size(arr: Variant) -> int:
	if typeof(arr) == TYPE_ARRAY:
		return (arr as Array).size()
	return 0


func _draw_cover_texture(tex: Texture2D, target: Rect2, fallback: Color) -> void:
	if tex == null:
		draw_rect(target, fallback, true)
		return
	var tex_size: Vector2 = tex.get_size()
	if tex_size.x <= 0.0 or tex_size.y <= 0.0:
		draw_rect(target, fallback, true)
		return
	var cover_scale: float = maxf(target.size.x / tex_size.x, target.size.y / tex_size.y)
	var visible: Vector2 = Vector2(target.size.x / cover_scale, target.size.y / cover_scale)
	var src := Rect2((tex_size - visible) * 0.5, visible)
	draw_texture_rect_region(tex, target, src)


func _draw_upper_background(queue_rect: Rect2, waiting_rect: Rect2) -> void:
	# One continuous indoor-terminal wall behind both the feed and waiting row;
	# a small gap remains before the separate center bus-platform piece.
	var upper_rect := Rect2(
		queue_rect.position,
		Vector2(queue_rect.size.x, waiting_rect.end.y - queue_rect.position.y)
	)
	_draw_cover_texture(AssetArt.TERMINAL_INDOORS, upper_rect, Palette.PANEL)


func _draw_waiting_row(_waiting_rect: Rect2) -> void:
	var w_count: int = level.waiting_slots_count
	for i in range(w_count):
		var slot_rect: Rect2 = waiting_slot_rect(i)
		if i < waiting_visual.size() and waiting_visual[i] != "":
			var d: float = min(slot_rect.size.x, slot_rect.size.y) * 0.72
			var adjusted2: Dictionary = _apply_vault_suction(slot_rect.get_center(), 40 + i, d)
			TokenArt.draw_tourist(self, adjusted2["center"], float(adjusted2["size"]), waiting_visual[i])


func _draw_terminal_panel(parking_rect: Rect2) -> void:
	# Final asphalt/bus-lane background art fills the center section. Bays are
	# abstract gameplay slots only: no painted parking boxes are overlaid, so
	# buses park freely on the concrete upper part.
	var target := Rect2(parking_rect.position, parking_rect.size)
	_draw_cover_texture(AssetArt.BUS_PLATFORMS, target, Palette.TERMINAL_BG)


func _draw_parking(parking_rect: Rect2) -> void:
	if parking_warning > 0.0:
		draw_rect(
			parking_rect.grow(-1.5),
			Color(Palette.WARNING, 0.4 + 0.5 * clampf(parking_warning, 0.0, 1.0)),
			false, 3.0
		)


func _draw_garage(garage_rect: Rect2) -> void:
	# Plain dark CRT screen behind the vehicle viewport; the final monitor
	# bezel/glass art is drawn by CrtMonitorView above the vehicles.
	var screen: Rect2 = BoardLayout.garage_screen_rect(garage_rect)
	draw_rect(screen.grow(4.0), Color("#0f171d"), true)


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
