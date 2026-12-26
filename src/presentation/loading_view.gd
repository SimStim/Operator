extends Control
## Brief transition screen shown while the level board is being built.

const Palette = preload("res://src/themes/default_palette.gd")
const Fonts = preload("res://src/themes/fonts.gd")
const AssetArt = preload("res://src/presentation/asset_art.gd")

const MESSAGE: String = "Let's get you set up!"


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	var portrait_h: float = min(size.y * 0.42, size.x * 1.10)
	var portrait_w: float = portrait_h * 0.75
	var portrait_rect := Rect2(
		(size.x - portrait_w) * 0.5,
		size.y * 0.18,
		portrait_w,
		portrait_h
	)
	AssetArt.draw_fit(self, AssetArt.FRANK_PORTRAIT, portrait_rect)
	var bubble_w: float = min(size.x * 0.80, 560.0)
	var bubble_h: float = clampf(size.y * 0.085, 58.0, 112.0)
	var bubble := Rect2(
		(size.x - bubble_w) * 0.5,
		portrait_rect.end.y + size.y * 0.045,
		bubble_w,
		bubble_h
	)
	_draw_box(bubble, Color(Palette.PANEL_LIGHT, 0.98), Palette.WHITE, int(clampf(bubble_h * 0.28, 10.0, 26.0)), 2)
	var font: Font = Fonts.heading()
	if font == null:
		return
	var font_size: int = int(clampf(size.y * 0.020, 26.0, 32.0))
	var text_size: Vector2 = font.get_string_size(MESSAGE, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(bubble.get_center().x - text_size.x * 0.5, bubble.get_center().y + text_size.y * 0.32),
		MESSAGE, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.WHITE)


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
