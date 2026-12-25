extends RefCounted
## Original "Frank" billboard/icon art: an anthropomorphic, human-sized rabbit
## in a suit (inspired by the eerie bunny archetype, not a copy of any
## character). Shared by the queue billboard, Frank quip bubble, assisted badge
## and score breakdown.

const Palette = preload("res://src/themes/default_palette.gd")

const BILLBOARD_BG: Color = Color("#f0cf62")
const BILLBOARD_INK: Color = Color("#201b12")
const BILLBOARD_RED: Color = Color("#c94a3f")
const FRAME_DARK: Color = Color("#2c2418")
const POST_COLOR: Color = Color("#6a5134")
const POST_LIGHT: Color = Color("#866743")
const FUR_LIGHT: Color = Color("#e8e2d6")
const FUR_SHADE: Color = Color("#b9b1a4")
const EAR_INNER: Color = Color("#c98b88")
const SUIT: Color = Color("#252b35")
const SUIT_LIGHT: Color = Color("#374151")
const SHIRT: Color = Color("#eef1f4")
const TIE: Color = Color("#b33b32")


static func draw_billboard(canvas: CanvasItem, rect: Rect2, text: String, active: bool = true) -> void:
	if rect.size.x < 10.0 or rect.size.y < 10.0:
		return
	# Two wooden posts down to the reserved gap below the board.
	var post_w: float = max(4.0, rect.size.x * 0.018)
	var post_len: float = rect.size.y * 0.22
	for frac in [0.24, 0.76]:
		var px: float = rect.position.x + rect.size.x * float(frac) - post_w * 0.5
		canvas.draw_rect(Rect2(px, rect.end.y - 2.0, post_w, post_len), POST_COLOR, true)
		canvas.draw_rect(Rect2(px, rect.end.y - 2.0, post_w * 0.38, post_len), POST_LIGHT, true)
	# Board frame + shadow.
	var shadow := Rect2(rect.position + Vector2(3.0, 4.0), rect.size)
	canvas.draw_style_box(_box(Color(0, 0, 0, 0.28), Color.TRANSPARENT, 6, 0), shadow)
	canvas.draw_style_box(_box(FRAME_DARK, Color("#16120c"), 6, 3), rect)
	var inner: Rect2 = rect.grow(-4.0)
	canvas.draw_style_box(_box(BILLBOARD_BG, Color("#7a5a1e"), 4, 1), inner)
	# Red corner ribbon/stripes for the roadside-attorney billboard feel.
	canvas.draw_rect(Rect2(inner.position.x, inner.position.y, max(4.0, inner.size.x * 0.018), inner.size.y), BILLBOARD_RED, true)
	canvas.draw_rect(Rect2(inner.position.x, inner.end.y - max(2.5, inner.size.y * 0.055), inner.size.x, max(2.5, inner.size.y * 0.055)), BILLBOARD_RED, true)
	if not active:
		canvas.draw_style_box(_box(Color(0, 0, 0, 0.35), Color.TRANSPARENT, 4, 0), inner)

	# Main text: localized "Better Call Frank" (the only non-quip in-game prose).
	var font: Font = ThemeDB.fallback_font
	var bunny_w: float = inner.size.x * 0.23
	var text_x: float = inner.position.x + inner.size.x * 0.055
	var text_w: float = inner.size.x * 0.66
	if font != null and text != "":
		var font_size: int = int(clampf(inner.size.y * 0.40, 12.0, 30.0))
		var fit_size: int = font_size
		while fit_size > 8:
			var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fit_size).x
			if width <= text_w:
				break
			fit_size -= 1
		var text_y: float = inner.position.y + inner.size.y * 0.49
		canvas.draw_string(font, Vector2(text_x + 1.5, text_y + 1.5), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fit_size, Color(1, 1, 1, 0.55))
		canvas.draw_string(font, Vector2(text_x, text_y), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, fit_size, BILLBOARD_INK)
	# Small icon-only cost cue: star + "-10%" under the headline.
	var badge_y: float = inner.end.y - max(7.0, inner.size.y * 0.105)
	var star_r: float = max(3.5, inner.size.y * 0.070)
	var star_c := Vector2(text_x + star_r, badge_y)
	_draw_star(canvas, star_c, star_r, BILLBOARD_INK)
	if font != null:
		var badge_font: int = int(clampf(inner.size.y * 0.18, 9.0, 14.0))
		canvas.draw_string(font, Vector2(star_c.x + star_r * 1.5, badge_y + float(badge_font) * 0.33), "-10%",
			HORIZONTAL_ALIGNMENT_LEFT, -1, badge_font, BILLBOARD_INK)
	# Original bunny lawyer on the right side of the billboard.
	var bunny_rect := Rect2(inner.end.x - bunny_w - inner.size.x * 0.025, inner.position.y + inner.size.y * 0.06, bunny_w * 0.88, inner.size.y * 0.84)
	draw_bunny_billboard(canvas, bunny_rect)


static func draw_bunny_billboard(canvas: CanvasItem, rect: Rect2) -> void:
	if rect.size.x < 8.0 or rect.size.y < 10.0:
		return
	var cx: float = rect.get_center().x
	var w: float = rect.size.x
	var h: float = rect.size.y
	var bottom: float = rect.end.y
	# Suit torso/shoulders.
	var body_top: float = rect.position.y + h * 0.52
	var body := PackedVector2Array([
		Vector2(cx - w * 0.38, bottom),
		Vector2(cx - w * 0.30, body_top),
		Vector2(cx - w * 0.12, body_top - h * 0.05),
		Vector2(cx + w * 0.12, body_top - h * 0.05),
		Vector2(cx + w * 0.30, body_top),
		Vector2(cx + w * 0.38, bottom),
	])
	canvas.draw_colored_polygon(body, SUIT)
	# Lapels + shirt + red tie.
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - w * 0.12, body_top - h * 0.04),
		Vector2(cx, body_top + h * 0.16),
		Vector2(cx - w * 0.04, bottom),
		Vector2(cx - w * 0.26, bottom),
		Vector2(cx - w * 0.24, body_top + h * 0.04),
	]), SUIT_LIGHT)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(cx + w * 0.12, body_top - h * 0.04),
		Vector2(cx, body_top + h * 0.16),
		Vector2(cx + w * 0.04, bottom),
		Vector2(cx + w * 0.26, bottom),
		Vector2(cx + w * 0.24, body_top + h * 0.04),
	]), SUIT_LIGHT)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - w * 0.095, body_top - h * 0.02),
		Vector2(cx + w * 0.095, body_top - h * 0.02),
		Vector2(cx, body_top + h * 0.19),
	]), SHIRT)
	canvas.draw_colored_polygon(PackedVector2Array([
		Vector2(cx - w * 0.035, body_top + h * 0.01),
		Vector2(cx + w * 0.035, body_top + h * 0.01),
		Vector2(cx + w * 0.025, body_top + h * 0.15),
		Vector2(cx, body_top + h * 0.19),
		Vector2(cx - w * 0.025, body_top + h * 0.15),
	]), TIE)
	# Long rabbit ears (one slightly bent) behind the head.
	var head_r: float = min(w * 0.30, h * 0.25)
	var head_c := Vector2(cx, rect.position.y + h * 0.39)
	_draw_ear(canvas, head_c + Vector2(-w * 0.13, -head_r * 0.35), -w * 0.20, Vector2(-w * 0.10, -h * 0.34), head_r * 0.42)
	_draw_ear(canvas, head_c + Vector2(w * 0.13, -head_r * 0.35), w * 0.19, Vector2(w * 0.15, -h * 0.36), head_r * 0.42)
	# Head + cheek fur.
	canvas.draw_circle(head_c, head_r, FUR_LIGHT)
	canvas.draw_arc(head_c, head_r, 0.0, TAU, 24, FUR_SHADE, max(1.2, head_r * 0.12), true)
	# Muzzle + nose + buck teeth.
	canvas.draw_circle(head_c + Vector2(0.0, head_r * 0.30), head_r * 0.43, Color("#f4efe5"))
	canvas.draw_circle(head_c + Vector2(0.0, head_r * 0.17), max(1.2, head_r * 0.11), Color("#3a2b2b"))
	canvas.draw_rect(Rect2(head_c.x - head_r * 0.11, head_c.y + head_r * 0.34, head_r * 0.22, head_r * 0.27), SHIRT, true)
	canvas.draw_line(head_c + Vector2(0.0, head_r * 0.34), head_c + Vector2(0.0, head_r * 0.61), FUR_SHADE, max(1.0, head_r * 0.05), true)
	# Slightly intense dark eyes with tiny highlights.
	for sx in [-1.0, 1.0]:
		var eye_c: Vector2 = head_c + Vector2(float(sx) * head_r * 0.38, -head_r * 0.08)
		canvas.draw_circle(eye_c, max(1.2, head_r * 0.14), Color("#1b1b1f"))
		canvas.draw_circle(eye_c + Vector2(-head_r * 0.04, -head_r * 0.04), max(0.6, head_r * 0.045), Color(1, 1, 1, 0.85))
	# Raised hand holding a phone handset.
	var hand_c := Vector2(cx + w * 0.32, body_top + h * 0.04)
	canvas.draw_circle(hand_c, max(2.0, w * 0.075), FUR_LIGHT)
	canvas.draw_arc(hand_c + Vector2(w * 0.03, -h * 0.03), w * 0.075, PI * 0.20, PI * 0.95, 10, BILLBOARD_INK, max(1.5, w * 0.035), true)
	# Small phone handset line on body.
	canvas.draw_arc(Vector2(cx - w * 0.20, bottom - h * 0.06), w * 0.06, -PI * 0.55, PI * 0.45, 8, BILLBOARD_INK, max(1.5, w * 0.03), true)


static func _draw_ear(canvas: CanvasItem, base: Vector2, sideways: float, up: Vector2, width: float) -> void:
	var tip: Vector2 = base + up
	var perp := Vector2(-up.y, up.x).normalized()
	var mid: Vector2 = base + up * 0.52 + perp * sideways * 0.22
	var outer := PackedVector2Array([
		base - perp * width * 0.50,
		mid - perp * width * 0.46,
		tip,
		mid + perp * width * 0.46,
		base + perp * width * 0.50,
	])
	canvas.draw_colored_polygon(outer, FUR_LIGHT)
	canvas.draw_polyline(PackedVector2Array([outer[0], outer[1], outer[2], outer[3], outer[4], outer[0]]), FUR_SHADE, max(1.0, width * 0.10), true)
	var inner := PackedVector2Array([
		base + up * 0.18 - perp * width * 0.23,
		mid - perp * width * 0.20,
		base + up * 0.82,
		mid + perp * width * 0.20,
		base + up * 0.18 + perp * width * 0.23,
	])
	canvas.draw_colored_polygon(inner, EAR_INNER)


static func draw_bunny_face(canvas: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	## Line-art angry bunny face used in the quip bubble, assisted badge and
	## hint-penalty score row. Shape/pulse carries meaning (not hue alone).
	if r <= 0.5:
		return
	var w: float = max(1.6, r * 0.14)
	# Ears.
	for sx in [-1.0, 1.0]:
		var ear_base := c + Vector2(float(sx) * r * 0.36, -r * 0.52)
		var ear_tip := c + Vector2(float(sx) * r * 0.55, -r * 1.42)
		canvas.draw_line(ear_base, ear_tip, color, max(1.8, r * 0.26), true)
		canvas.draw_line(ear_base.lerp(ear_tip, 0.22), ear_tip.lerp(ear_base, 0.22), Color(color.darkened(0.35), 0.55), max(1.0, r * 0.10), true)
	# Head outline.
	canvas.draw_arc(c + Vector2(0.0, r * 0.10), r * 0.78, 0.0, TAU, 28, color, w, true)
	# Angry brows.
	canvas.draw_line(c + Vector2(-r * 0.48, -r * 0.16), c + Vector2(-r * 0.10, r * 0.02), color, w, true)
	canvas.draw_line(c + Vector2(r * 0.48, -r * 0.16), c + Vector2(r * 0.10, r * 0.02), color, w, true)
	# Eyes.
	canvas.draw_circle(c + Vector2(-r * 0.27, r * 0.14), max(1.1, r * 0.095), color)
	canvas.draw_circle(c + Vector2(r * 0.27, r * 0.14), max(1.1, r * 0.095), color)
	# Nose + mouth + buck teeth.
	canvas.draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 0.10, r * 0.38),
		c + Vector2(r * 0.10, r * 0.38),
		c + Vector2(0.0, r * 0.50),
	]), color)
	canvas.draw_line(c + Vector2(0.0, r * 0.50), c + Vector2(0.0, r * 0.64), color, max(1.2, r * 0.09), true)
	canvas.draw_rect(Rect2(c + Vector2(-r * 0.12, r * 0.64), Vector2(r * 0.24, r * 0.16)), color, false, max(1.0, r * 0.07))
	canvas.draw_line(c + Vector2(0.0, r * 0.64), c + Vector2(0.0, r * 0.80), color, max(1.0, r * 0.07), true)
	canvas.draw_arc(c + Vector2(0.0, r * 0.66), r * 0.32, PI * 0.18, PI * 0.82, 10, color, max(1.2, r * 0.09), true)


static func _draw_star(canvas: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var ang: float = -PI * 0.5 + TAU * float(i) / 10.0
		var rad: float = r * (1.0 if i % 2 == 0 else 0.46)
		pts.append(c + Vector2(cos(ang), sin(ang)) * rad)
	canvas.draw_colored_polygon(pts, color)


static func _box(fill: Color, border: Color, radius: int, border_width: int) -> StyleBoxFlat:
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
	return style
