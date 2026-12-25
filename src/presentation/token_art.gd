extends RefCounted
## Shared grey-box tourist/ink drawing helpers. Neutral head/hair/body; only
## the ink shape carries the logical colour.

const Palette = preload("res://src/themes/default_palette.gd")


static func draw_tourist(canvas: CanvasItem, center: Vector2, diameter: float, color_id: String) -> void:
	var r: float = diameter * 0.5
	# Neutral body silhouette.
	canvas.draw_circle(center + Vector2(0.0, r * 0.30), r * 0.72, Palette.NEUTRAL_BODY)
	# Neutral head + hair (never tinted by logical colour).
	canvas.draw_circle(center + Vector2(0.0, -r * 0.22), r * 0.44, Palette.SKIN)
	canvas.draw_circle(center + Vector2(0.0, -r * 0.48), r * 0.30, Palette.HAIR)
	# Logical colour ink shape on the shirt/body.
	draw_ink_shape(canvas, center + Vector2(0.0, r * 0.40), r * 0.44, color_id)


static func draw_ink_shape(canvas: CanvasItem, center: Vector2, size: float, color_id: String, color_override: Color = Color.TRANSPARENT) -> void:
	var color: Color = color_override if color_override.a > 0.0 else Palette.ink(color_id)
	var shape_name: String = Palette.shape(color_id)
	match shape_name:
		"circle":
			canvas.draw_circle(center, size, color)
		"square":
			canvas.draw_rect(Rect2(center - Vector2(size, size) * 0.82, Vector2(size, size) * 1.64), color)
		"triangle":
			var pts := PackedVector2Array([
				center + Vector2(0.0, -size * 1.05),
				center + Vector2(size * 1.0, size * 0.80),
				center + Vector2(-size * 1.0, size * 0.80),
			])
			canvas.draw_colored_polygon(pts, color)
		"diamond":
			var pts2 := PackedVector2Array([
				center + Vector2(0.0, -size * 1.1),
				center + Vector2(size * 0.95, 0.0),
				center + Vector2(0.0, size * 1.1),
				center + Vector2(-size * 0.95, 0.0),
			])
			canvas.draw_colored_polygon(pts2, color)
		"hexagon":
			var pts3 := PackedVector2Array()
			for i in range(6):
				var a: float = TAU * float(i) / 6.0
				pts3.append(center + Vector2(cos(a), sin(a)) * size * 1.05)
			canvas.draw_colored_polygon(pts3, color)
		_:
			var w: float = size * 0.42
			canvas.draw_rect(Rect2(center - Vector2(size, w), Vector2(size * 2.0, w * 2.0)), color)
			canvas.draw_rect(Rect2(center - Vector2(w, size), Vector2(w * 2.0, size * 2.0)), color)
