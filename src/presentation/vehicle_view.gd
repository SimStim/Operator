extends Control
## Grey-box vehicle visual: neutral body + logical-colour ink mask/shape.
## No counts, seat pips or text. Unblocked state gets a white outline plus a
## directional chevron (never hue-only).

const Palette = preload("res://src/themes/default_palette.gd")
const TokenArt = preload("res://src/presentation/token_art.gd")

var vehicle_id: String = ""
var logical_color: String = ""
var vehicle_type: String = ""
var footprint_size: Vector2i = Vector2i(2, 1)
var unblocked: bool = false:
	set(value):
		if unblocked != value:
			unblocked = value
			queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x <= 2.0 or size.y <= 2.0:
		return
	var body_rect := Rect2(Vector2(2, 2), size - Vector2(4, 4))
	var radius: int = int(clampf(min(body_rect.size.x, body_rect.size.y) * 0.28, 5.0, 14.0))
	_draw_rounded(body_rect, Palette.NEUTRAL_BODY, Palette.NEUTRAL_DARK, radius, 2)

	# Coloured ink roof/panel (only ink area is tinted by the logical colour).
	var ink: Color = Palette.ink(logical_color)
	var ink_h: float = body_rect.size.y * 0.42
	var ink_rect := Rect2(
		body_rect.position + Vector2(body_rect.size.x * 0.10, body_rect.size.y * 0.48),
		Vector2(body_rect.size.x * 0.80, ink_h)
	)
	_draw_rounded(ink_rect, Color(ink, 0.92), Color(ink.darkened(0.35), 0.8), max(4, radius - 2), 1)

	# Windows.
	var window_count: int = clampi(int(round(body_rect.size.x / max(12.0, body_rect.size.y * 1.10))), 1, 4)
	var win_area_w: float = body_rect.size.x * 0.68
	var win_gap: float = max(2.0, body_rect.size.x * 0.04)
	var win_w: float = (win_area_w - win_gap * float(window_count - 1)) / float(window_count)
	var win_h: float = body_rect.size.y * 0.30
	var win_y: float = body_rect.position.y + body_rect.size.y * 0.13
	var win_x0: float = body_rect.get_center().x - win_area_w * 0.5
	for i in range(window_count):
		var wr := Rect2(win_x0 + float(i) * (win_w + win_gap), win_y, win_w, win_h)
		_draw_rounded(wr, Palette.NEUTRAL_DARK, Color("#0d1116"), 3, 1)
		draw_rect(Rect2(wr.position + Vector2(1.5, 1.5), Vector2(wr.size.x * 0.45, wr.size.y * 0.35)), Color(1, 1, 1, 0.18), true)

	# Coloured shape symbol on the lower ink panel (non-hue identifier).
	var sym_size: float = min(ink_rect.size.y * 0.34, ink_rect.size.x * 0.10)
	TokenArt.draw_ink_shape(self, ink_rect.get_center(), max(2.0, sym_size), logical_color, Palette.WHITE)

	# Wheels.
	var wheel_r: float = max(2.5, body_rect.size.y * 0.16)
	var wheel_y: float = body_rect.end.y - wheel_r * 0.35
	draw_circle(Vector2(body_rect.position.x + body_rect.size.x * 0.22, wheel_y), wheel_r, Palette.NEUTRAL_DARK)
	draw_circle(Vector2(body_rect.end.x - body_rect.size.x * 0.22, wheel_y), wheel_r, Palette.NEUTRAL_DARK)

	# Forward marker on every vehicle: front is local +x and the control is
	# rotated by the pose angle. Unblocked buses get a bright white outline and
	# bright arrow; blocked buses still show a muted arrow to read their heading.
	var arrow_color: Color = Palette.WHITE if unblocked else Color("#9aa7b6")
	_draw_chevron(body_rect, arrow_color, 1.0 if unblocked else 0.82)
	if unblocked:
		var outline := StyleBoxFlat.new()
		outline.bg_color = Color.TRANSPARENT
		outline.border_color = Palette.WHITE
		outline.border_width_left = 3
		outline.border_width_top = 3
		outline.border_width_right = 3
		outline.border_width_bottom = 3
		outline.corner_radius_top_left = radius
		outline.corner_radius_top_right = radius
		outline.corner_radius_bottom_left = radius
		outline.corner_radius_bottom_right = radius
		outline.anti_aliasing = true
		draw_style_box(outline, body_rect)


func _draw_chevron(body_rect: Rect2, color: Color, scale_factor: float) -> void:
	# Front is local +x; vehicle controls are rotated by their pose angle.
	var c: Vector2 = body_rect.get_center()
	var x_edge: float = body_rect.end.x + 4.0
	var tip_len: float = 7.0 * scale_factor
	var wing: float = 8.0 * scale_factor
	var back: float = 3.0 * scale_factor
	draw_colored_polygon(PackedVector2Array([
		Vector2(x_edge + tip_len, c.y),
		Vector2(x_edge - back, c.y - wing),
		Vector2(x_edge - back, c.y + wing),
	]), color)


func _draw_rounded(rect: Rect2, fill: Color, border: Color, radius: int, border_width: int) -> void:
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
