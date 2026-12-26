extends Control
## Final top-down 2D vehicle visual (Milestone 5): neutral body + logical-colour
## ink panels. Direction is conveyed purely by the bus design: a large dark
## windshield / curved front glass, front mirrors and headlights at local +x,
## plus a darker rear engine deck with louvres / exhaust at local -x.
## No chevrons, no blocked/unblocked outlines or state markers. Call Frank's
## solver highlight is a separate pulsing hint ring (never a persistent state).

const Palette = preload("res://src/themes/default_palette.gd")
const TokenArt = preload("res://src/presentation/token_art.gd")

const GLASS: Color = Color("#13212e")
const GLASS_HIGHLIGHT: Color = Color("#b8d4ea")
const HEADLIGHT: Color = Color("#ffe7a3")
const TAILLIGHT: Color = Color("#e2645f")
const EXHAUST: Color = Color("#0b0e12")
const EXHAUST_RIM: Color = Color("#7f8b98")

var vehicle_id: String = ""
var logical_color: String = ""
var vehicle_type: String = ""
var footprint_size: Vector2i = Vector2i(2, 1)
var hint_active: bool = false
var _hint_time: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(hint_active)


func set_hint_highlight(active: bool) -> void:
	if hint_active == active:
		return
	hint_active = active
	if active:
		_hint_time = 0.0
		set_process(true)
	else:
		set_process(false)
	queue_redraw()


func _process(delta: float) -> void:
	if not hint_active:
		set_process(false)
		return
	_hint_time += delta
	queue_redraw()


func _draw() -> void:
	if size.x <= 2.0 or size.y <= 2.0:
		return
	var body := Rect2(Vector2(1.5, 1.5), size - Vector2(3.0, 3.0))
	var short_side: float = min(body.size.x, body.size.y)
	var radius: int = int(clampf(short_side * (0.32 if vehicle_type == "car" else 0.24), 4.0, 14.0))
	var ink: Color = Palette.ink(logical_color)
	var ink_dark: Color = ink.darkened(0.32)
	_draw_rounded(body, Palette.NEUTRAL_BODY, Palette.NEUTRAL_DARK, radius, max(1, int(round(short_side * 0.045))))
	_draw_type_body(body, ink, ink_dark, radius)
	_draw_direction_features(body, ink, ink_dark)
	if hint_active:
		_draw_hint_highlight(body, radius)


func _draw_type_body(body: Rect2, ink: Color, ink_dark: Color, radius: int) -> void:
	var L: float = body.size.x
	var W: float = body.size.y
	var x0: float = body.position.x
	var y0: float = body.position.y
	var is_car: bool = vehicle_type == "car"
	var is_decker: bool = vehicle_type == "double_decker"
	var is_long: bool = vehicle_type == "long_bus"
	var is_coaster: bool = vehicle_type == "coaster"
	var is_minibus: bool = vehicle_type == "minibus"

	# Ink panels are the only logical-colour-bearing areas (roof / body stripe).
	if is_car:
		var roof := Rect2(x0 + L * 0.28, y0 + W * 0.18, L * 0.30, W * 0.64)
		_draw_rounded(roof, ink, ink_dark, max(3, radius - 1), 1)
		_draw_ink_symbol(roof)
		# Hood stripe / rear deck stripe.
		_draw_rounded(Rect2(x0 + L * 0.74, y0 + W * 0.28, L * 0.14, W * 0.44), Color(ink, 0.88), ink_dark, 3, 1)
	else:
		# Bus roof mask runs from behind the cab to the rear engine deck.
		var roof_x: float = x0 + L * (0.25 if not is_decker else 0.22)
		var roof_w: float = L * (0.46 if not is_decker else 0.48)
		var roof2 := Rect2(roof_x, y0 + W * 0.14, roof_w, W * 0.72)
		_draw_rounded(roof2, ink, ink_dark, max(4, radius - 2), 1)
		if is_decker:
			# Second deck rim + inset upper roof panel make the double-decker unmistakable.
			_draw_rounded(roof2.grow(-max(1.5, W * 0.06)), ink.lightened(0.08), ink_dark, max(3, radius - 3), 1)
		# Side colour bands (ink mask along the long edges, stops before cab/engine).
		var band_w: float = max(2.0, W * 0.13)
		_draw_rounded(Rect2(roof_x, y0 + W * 0.035, roof_w, band_w), Color(ink, 0.9), ink_dark, 2, 0)
		_draw_rounded(Rect2(roof_x, y0 + W - W * 0.035 - band_w, roof_w, band_w), Color(ink, 0.9), ink_dark, 2, 0)
		_draw_ink_symbol(roof2)
		# Type-specific roof equipment: hatches / AC pods / vents.
		var pod_count: int = 1
		if is_coaster:
			pod_count = 2
		elif is_long:
			pod_count = 3
		elif is_decker:
			pod_count = 2
		for i in range(pod_count):
			var frac: float = 0.36 + 0.16 * float(i) if pod_count > 1 else 0.46
			if is_decker and i == 1:
				frac = 0.62
			var pod := Rect2(
				x0 + L * frac,
				y0 + W * 0.36,
				max(4.0, L * (0.085 if not is_long else 0.06)),
				W * 0.28
			)
			_draw_rounded(pod, Palette.NEUTRAL_BODY.darkened(0.12), Palette.NEUTRAL_DARK, 2, 1)
			if is_decker:
				draw_line(pod.position + Vector2(pod.size.x * 0.5, 2.0), pod.position + Vector2(pod.size.x * 0.5, pod.size.y - 2.0), Palette.NEUTRAL_DARK, 1.0, true)
		if is_long:
			# Two roof hatches + longer articulation look via dark seams.
			for frac2 in [0.30, 0.78]:
				draw_line(Vector2(x0 + L * frac2, y0 + W * 0.12), Vector2(x0 + L * frac2, y0 + W * 0.88), Color(Palette.NEUTRAL_DARK, 0.45), max(1.0, W * 0.035), true)
		if is_minibus:
			_draw_rounded(Rect2(x0 + L * 0.39, y0 + W * 0.40, L * 0.09, W * 0.20), Palette.NEUTRAL_DARK, Palette.NEUTRAL_DARK, 2, 0)


func _draw_ink_symbol(roof: Rect2) -> void:
	var sym_size: float = min(roof.size.y * 0.30, roof.size.x * 0.16)
	if sym_size < 1.8:
		return
	TokenArt.draw_ink_shape(self, roof.get_center(), max(1.6, sym_size), logical_color, Palette.ON_INK)


func _draw_direction_features(body: Rect2, ink: Color, ink_dark: Color) -> void:
	var L: float = body.size.x
	var W: float = body.size.y
	var x0: float = body.position.x
	var y0: float = body.position.y
	var is_car: bool = vehicle_type == "car"
	var is_decker: bool = vehicle_type == "double_decker"
	var is_long: bool = vehicle_type == "long_bus"
	var glass := GLASS
	var glass_border := Color("#081018")

	# --- FRONT (+x) ---
	# Big front windshield band, always dark and high-contrast.
	if is_decker:
		# Tall double-decker: wide curved upper canopy band + lower cab glass strip.
		var canopy := Rect2(x0 + L * 0.63, y0 + W * 0.10, L * 0.17, W * 0.80)
		_draw_rounded(canopy, glass, glass_border, int(max(3.0, W * 0.16)), max(1, int(round(W * 0.045))))
		var cab := Rect2(x0 + L * 0.81, y0 + W * 0.18, L * 0.12, W * 0.64)
		_draw_rounded(cab, glass, glass_border, int(max(2.0, W * 0.12)), max(1, int(round(W * 0.04))))
		draw_line(canopy.position + Vector2(canopy.size.x * 0.35, canopy.size.y * 0.18), canopy.position + Vector2(canopy.size.x * 0.35, canopy.size.y * 0.68), Color(GLASS_HIGHLIGHT, 0.55), max(1.0, W * 0.04), true)
	else:
		var ws_x: float = x0 + L * (0.68 if not is_car else 0.56)
		var ws_w: float = L * (0.17 if not is_car else 0.16)
		var ws_y: float = y0 + W * (0.16 if not is_car else 0.20)
		var ws_h: float = W * (0.68 if not is_car else 0.60)
		var ws := Rect2(ws_x, ws_y, ws_w, ws_h)
		_draw_rounded(ws, glass, glass_border, int(max(2.0, min(ws.size.x, ws.size.y) * (0.28 if is_car else 0.20))), max(1, int(round(W * 0.04))))
		# Glass sheen stripe.
		draw_line(Vector2(ws.position.x + ws.size.x * 0.32, ws.position.y + ws.size.y * 0.18), Vector2(ws.position.x + ws.size.x * 0.32, ws.position.y + ws.size.y * 0.66), Color(GLASS_HIGHLIGHT, 0.52), max(1.0, W * 0.04), true)

	if is_car:
		# Small rear window / boot deck.
		_draw_rounded(Rect2(x0 + L * 0.10, y0 + W * 0.22, L * 0.13, W * 0.56), glass, glass_border, 3, 1)
		# Front hood contour line.
		draw_line(Vector2(x0 + L * 0.80, y0 + W * 0.22), Vector2(x0 + L * 0.62, y0 + W * 0.22), Color(Palette.NEUTRAL_DARK, 0.35), 1.0, true)
		draw_line(Vector2(x0 + L * 0.80, y0 + W * 0.78), Vector2(x0 + L * 0.62, y0 + W * 0.78), Color(Palette.NEUTRAL_DARK, 0.35), 1.0, true)
	else:
		# Rear engine deck / louvres at local -x.
		var deck := Rect2(x0 + L * 0.045, y0 + W * 0.15, L * (0.16 if not is_long else 0.19), W * 0.70)
		_draw_rounded(deck, Palette.NEUTRAL_MID.darkened(0.28), Palette.NEUTRAL_DARK, max(2, int(W * 0.10)), max(1, int(round(W * 0.035))))
		var slats: int = 4 if not is_decker else 5
		for s in range(slats):
			var t: float = (float(s) + 0.5) / float(slats)
			var sx: float = deck.position.x + deck.size.x * t
			draw_line(Vector2(sx, deck.position.y + deck.size.y * 0.14), Vector2(sx, deck.position.y + deck.size.y * 0.86), Color(Palette.NEUTRAL_DARK, 0.85), max(1.0, deck.size.x * 0.05), true)
		if is_decker:
			# Rear staircase/vent hatch on the upper deck makes the double-decker asymmetric from behind.
			_draw_rounded(Rect2(x0 + L * 0.22, y0 + W * 0.28, L * 0.10, W * 0.44), Palette.NEUTRAL_DARK, Palette.NEUTRAL_DARK, 2, 0)
			for i in range(3):
				var yline: float = y0 + W * (0.34 + 0.10 * float(i))
				draw_line(Vector2(x0 + L * 0.235, yline), Vector2(x0 + L * 0.305, yline), Palette.NEUTRAL_MID, 1.0, true)

	# Side mirrors near the front corners.
	var mirror_x: float = x0 + L * (0.56 if is_car else 0.66)
	var mirror_w: float = max(2.0, L * 0.065)
	var mirror_h: float = max(2.0, W * 0.13)
	_draw_rounded(Rect2(mirror_x, y0 + W * 0.015, mirror_w, mirror_h), ink_dark if not is_car else Palette.NEUTRAL_DARK, Palette.NEUTRAL_DARK, 2, 1)
	_draw_rounded(Rect2(mirror_x, y0 + W - W * 0.015 - mirror_h, mirror_w, mirror_h), ink_dark if not is_car else Palette.NEUTRAL_DARK, Palette.NEUTRAL_DARK, 2, 1)

	# Headlights at the nose (+x corners).
	var hl_r: float = max(1.0, min(W * 0.075, L * 0.035))
	var hl_x: float = x0 + L * 0.945
	draw_circle(Vector2(hl_x, y0 + W * 0.25), hl_r, HEADLIGHT)
	draw_circle(Vector2(hl_x, y0 + W * 0.75), hl_r, HEADLIGHT)
	# Taillights at rear corners (-x) + exhaust stub.
	var tl_r: float = max(0.8, min(W * 0.055, L * 0.025))
	draw_circle(Vector2(x0 + L * 0.055, y0 + W * 0.26), tl_r, TAILLIGHT)
	draw_circle(Vector2(x0 + L * 0.055, y0 + W * 0.74), tl_r, TAILLIGHT)
	var ex_r: float = max(1.2, min(W * 0.085, L * 0.038))
	var ex_center := Vector2(x0 + L * 0.018, y0 + W * 0.80)
	draw_circle(ex_center, ex_r, EXHAUST_RIM)
	draw_circle(ex_center, max(0.8, ex_r * 0.58), EXHAUST)
	# A second small exhaust/vent hint near the rear deck.
	if not is_car:
		draw_circle(Vector2(x0 + L * 0.018, y0 + W * 0.20), max(0.7, ex_r * 0.42), EXHAUST_RIM)

	# Front destination board (non-colour, light panel) for bus types.
	if not is_car:
		var sign_y: float = y0 + W * 0.40
		var sign_h: float = W * 0.20
		var sign_x: float = x0 + L * 0.875
		_draw_rounded(Rect2(sign_x, sign_y, max(2.0, L * 0.055), max(2.0, sign_h)), Palette.NEUTRAL_BODY.lightened(0.08), Palette.NEUTRAL_DARK, 1, 1)
		draw_line(Vector2(sign_x + L * 0.012, sign_y + sign_h * 0.5), Vector2(sign_x + L * 0.043, sign_y + sign_h * 0.5), ink_dark, max(1.0, sign_h * 0.25), true)


func _draw_hint_highlight(body: Rect2, radius: int) -> void:
	# Call Frank highlight: pulsing double ring + corner brackets. Shape/pulse
	# based (not hue alone), disappears after the move/input/timeout.
	var pulse: float = 0.5 + 0.5 * sin(_hint_time * 8.5)
	for i in range(2):
		var grow_amt: float = 1.5 + float(i) * 3.0 + pulse * 1.8
		var border_w: int = max(1, int(round(2.0 + pulse * 2.0 - float(i))))
		var box := StyleBoxFlat.new()
		box.bg_color = Color.TRANSPARENT
		box.border_color = Color(1.0, 0.87, 0.35, 0.55 + 0.40 * pulse - float(i) * 0.18)
		box.border_width_left = border_w
		box.border_width_top = border_w
		box.border_width_right = border_w
		box.border_width_bottom = border_w
		box.corner_radius_top_left = radius + int(grow_amt)
		box.corner_radius_top_right = radius + int(grow_amt)
		box.corner_radius_bottom_left = radius + int(grow_amt)
		box.corner_radius_bottom_right = radius + int(grow_amt)
		box.anti_aliasing = true
		draw_style_box(box, body.grow(grow_amt))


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
