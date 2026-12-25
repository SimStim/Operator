extends Control
## CRT glass overlay above the garage camera feed: scanlines, vignette and a
## subtle reflection. Presentation-only; never obscures gameplay colours.

const Palette = preload("res://src/themes/default_palette.gd")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(false)


func _draw() -> void:
	if size.x <= 4.0 or size.y <= 4.0:
		return
	# Scanlines.
	var scan_gap: float = 4.0
	var y: float = 1.0
	while y < size.y:
		draw_rect(Rect2(0.0, y, size.x, 1.0), Color(0.0, 0.0, 0.0, 0.10), true)
		y += scan_gap
	# Soft vignette strips.
	var steps: int = 7
	var edge: float = min(size.x, size.y) * 0.16
	for i in range(steps):
		var t: float = float(i) / float(steps)
		var alpha: float = 0.055 * (1.0 - t)
		var inset: float = edge * t
		draw_rect(Rect2(inset, inset, size.x - inset * 2.0, 2.0), Color(0, 0, 0, alpha), true)
		draw_rect(Rect2(inset, size.y - inset - 2.0, size.x - inset * 2.0, 2.0), Color(0, 0, 0, alpha), true)
		draw_rect(Rect2(inset, inset, 2.0, size.y - inset * 2.0), Color(0, 0, 0, alpha), true)
		draw_rect(Rect2(size.x - inset - 2.0, inset, 2.0, size.y - inset * 2.0), Color(0, 0, 0, alpha), true)
	# Glass reflection across upper-left corner.
	var refl: PackedVector2Array = PackedVector2Array([
		Vector2(0.0, 0.0),
		Vector2(size.x * 0.26, 0.0),
		Vector2(size.x * 0.10, size.y * 0.45),
		Vector2(0.0, size.y * 0.45),
	])
	draw_colored_polygon(refl, Color(Palette.WHITE, 0.022))
	# Thin inner glass border.
	draw_rect(Rect2(1.0, 1.0, size.x - 2.0, size.y - 2.0), Color(Palette.WHITE, 0.06), false, 2.0)
