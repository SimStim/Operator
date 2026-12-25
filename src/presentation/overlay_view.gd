extends Control
## Icon/number-only HUD, result panel, fail overlay, forfeit confirm and menu
## placeholder. No prose labels; numbers appear only on the result panel.

const Palette = preload("res://src/themes/default_palette.gd")
const UI = preload("res://src/presentation/ui_state.gd")

var mode: String = UI.READY
var elapsed_ms: int = 0
var placeholder_score: int = 0
var result_breakdown: Dictionary = {}
var settings_sound: bool = true
var settings_music: bool = true
var vault_available: bool = true
var next_available: bool = false
var demo_mode: bool = false
var frank_visible: bool = false
var frank_quip: String = ""
var frank_progress: float = 0.0:
	set(value):
		frank_progress = value
		queue_redraw()

var vault_progress: float = 0.0:
	set(value):
		vault_progress = value
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(false)


func set_mode(new_mode: String) -> void:
	if mode == new_mode:
		queue_redraw()
		return
	mode = new_mode
	queue_redraw()


func set_result(ms: int, score: int) -> void:
	elapsed_ms = ms
	placeholder_score = score
	result_breakdown = {
		"scoreVersion": 2,
		"baseScore": score,
		"elapsedMs": ms,
		"elapsedSeconds": int(ms / 1000),
		"timeLoss": 0,
		"cleanScore": score,
		"hintCalls": 0,
		"hintPenalty": 0,
		"hintTotalPenalty": 0,
		"finalScore": score,
		"assisted": false,
	}
	queue_redraw()


func set_result_breakdown(breakdown: Dictionary) -> void:
	result_breakdown = breakdown.duplicate(true)
	elapsed_ms = int(breakdown.get("elapsedMs", 0))
	placeholder_score = int(breakdown.get("finalScore", 0))
	queue_redraw()


func show_frank_quip(text: String) -> void:
	frank_quip = text
	frank_visible = true
	frank_progress = 0.0
	queue_redraw()


func hide_frank_quip() -> void:
	frank_visible = false
	frank_quip = ""
	frank_progress = 0.0
	queue_redraw()


func set_settings(sound_on: bool, music_on: bool) -> void:
	settings_sound = sound_on
	settings_music = music_on
	queue_redraw()


func set_vault_available(available: bool) -> void:
	vault_available = available
	queue_redraw()


func set_next_available(available: bool) -> void:
	next_available = available
	queue_redraw()


func _metrics() -> Dictionary:
	var w: float = max(1.0, size.x)
	var h: float = max(1.0, size.y)
	var margin: float = clampf(w * 0.032, 10.0, 26.0)
	var gap: float = clampf(h * 0.011, 8.0, 16.0)
	var top_bar: float = clampf(h * 0.065, 40.0, 78.0)
	var radius: float = clampf(w * 0.048, 18.0, 30.0)
	return {
		"w": w, "h": h, "margin": margin, "gap": gap,
		"top_bar": top_bar, "hud_radius": radius,
	}


func _hud_slot_center(slot: int) -> Vector2:
	## Five evenly spaced HUD slots: back, settings, Frank, Vault, Restart.
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	var left: float = float(m["margin"]) + r
	var right: float = float(m["w"]) - float(m["margin"]) - r
	var x: float = left + (right - left) * float(clampi(slot, 0, 4)) / 4.0
	return Vector2(x, float(m["top_bar"]) * 0.5)


func _hud_back_center() -> Vector2:
	return _hud_slot_center(0)


func _hud_settings_center() -> Vector2:
	return _hud_slot_center(1)


func _hud_frank_center() -> Vector2:
	return _hud_slot_center(2)


func _hud_frank_radius() -> float:
	var m: Dictionary = _metrics()
	return float(m["hud_radius"])


func _hud_vault_center() -> Vector2:
	return _hud_slot_center(3)


func _hud_restart_center() -> Vector2:
	return _hud_slot_center(4)


func _hud_vault_radius() -> float:
	var m: Dictionary = _metrics()
	return float(m["hud_radius"]) * 1.25


func _vault_door_center() -> Vector2:
	var m: Dictionary = _metrics()
	return Vector2(float(m["w"]) * 0.5, float(m["h"]) * 0.30)


func _vault_door_radius() -> float:
	var m: Dictionary = _metrics()
	return clampf(min(float(m["w"]), float(m["h"])) * 0.11, 48.0, 110.0)


func _win_next_center(panel: Rect2) -> Vector2:
	var layout: Dictionary = _panel_button_layout(panel)
	var r: float = float(layout["radius"])
	var left: Vector2 = layout["left_center"]
	return Vector2(panel.get_center().x, left.y)


func _win_next_radius(panel: Rect2) -> float:
	var layout: Dictionary = _panel_button_layout(panel)
	return float(layout["radius"]) * 0.78


func _fail_vault_center(panel: Rect2) -> Vector2:
	return _win_next_center(panel)


func _fail_vault_radius(panel: Rect2) -> float:
	return _win_next_radius(panel)


func _menu_settings_center() -> Vector2:
	return _hud_settings_center()


func _hud_button_rect(center: Vector2, radius: float) -> Rect2:
	return Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)


func _settings_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.78
	var panel_h: float = h * 0.34
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _settings_toggle_radius() -> float:
	var m: Dictionary = _metrics()
	var panel: Rect2 = _settings_panel_rect()
	return clampf(min(panel.size.x, panel.size.y) * 0.17, 22.0, 42.0)


func _settings_sound_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.32, panel.position.y + panel.size.y * 0.42)


func _settings_music_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.68, panel.position.y + panel.size.y * 0.42)


func _settings_close_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.80)


func _fail_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var margin: float = float(m["margin"])
	var top_bar: float = float(m["top_bar"])
	var panel_w: float = w - 2.0 * (margin + w * 0.04)
	var panel_h: float = h * 0.215 - 8.0
	return Rect2(margin + w * 0.04, top_bar + margin * 0.25 + 4.0, panel_w, panel_h)


func _win_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.84
	var panel_h: float = h * 0.56
	return Rect2((w - panel_w) * 0.5, h * 0.30, panel_w, panel_h)


func _confirm_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.76
	var panel_h: float = h * 0.30
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _panel_button_layout(panel: Rect2) -> Dictionary:
	var r: float = clampf(min(panel.size.x, panel.size.y) * 0.17, 20.0, 36.0)
	var y: float = panel.end.y - panel.size.y * 0.24
	var left_c := Vector2(panel.position.x + panel.size.x * 0.30, y)
	var right_c := Vector2(panel.position.x + panel.size.x * 0.70, y)
	return {"radius": r, "left_center": left_c, "right_center": right_c, "left_rect": _hud_button_rect(left_c, r * 1.25), "right_rect": _hud_button_rect(right_c, r * 1.25)}


func _menu_play_center() -> Vector2:
	return size * 0.5


func _menu_play_radius() -> float:
	return clampf(min(size.x, size.y) * 0.17, 48.0, 110.0)


func button_at(pos: Vector2) -> String:
	match mode:
		UI.READY:
			var m: Dictionary = _metrics()
			var r: float = float(m["hud_radius"])
			if _hud_button_rect(_hud_back_center(), r * 1.2).has_point(pos):
				return "back"
			if demo_mode:
				return ""
			if _hud_button_rect(_hud_restart_center(), r * 1.2).has_point(pos):
				return "restart"
			if _hud_button_rect(_hud_settings_center(), r * 1.2).has_point(pos):
				return "settings"
			if _hud_button_rect(_hud_frank_center(), _hud_frank_radius() * 1.2).has_point(pos):
				return "frank"
			if vault_available and _hud_button_rect(_hud_vault_center(), _hud_vault_radius() * 1.15).has_point(pos):
				return "vault"
		UI.WON:
			var win_panel: Rect2 = _win_panel_rect()
			var layout: Dictionary = _panel_button_layout(win_panel)
			if (layout["left_rect"] as Rect2).has_point(pos):
				return "restart"
			if (layout["right_rect"] as Rect2).has_point(pos):
				return "back"
			if next_available and _hud_button_rect(_win_next_center(win_panel), _win_next_radius(win_panel) * 1.2).has_point(pos):
				return "next"
		UI.DEADLOCK_LOSS, UI.DOOMED_LOSS:
			var fail_panel: Rect2 = _fail_panel_rect()
			var layout2: Dictionary = _panel_button_layout(fail_panel)
			if (layout2["left_rect"] as Rect2).has_point(pos):
				return "restart"
			if (layout2["right_rect"] as Rect2).has_point(pos):
				return "back"
			if vault_available and _hud_button_rect(_fail_vault_center(fail_panel), _fail_vault_radius(fail_panel) * 1.2).has_point(pos):
				return "vault"
		UI.CONFIRM_FORFEIT:
			var layout3: Dictionary = _panel_button_layout(_confirm_panel_rect())
			if (layout3["left_rect"] as Rect2).has_point(pos):
				return "cancel"
			if (layout3["right_rect"] as Rect2).has_point(pos):
				return "forfeit"
		UI.MENU:
			var m2: Dictionary = _metrics()
			var hr: float = float(m2["hud_radius"])
			if _hud_button_rect(_menu_settings_center(), hr * 1.2).has_point(pos):
				return "settings"
			var c: Vector2 = _menu_play_center()
			var r2: float = _menu_play_radius() * 1.2
			if Rect2(c - Vector2(r2, r2), Vector2(r2, r2) * 2.0).has_point(pos):
				return "play"
		UI.SETTINGS:
			var toggle_r: float = _settings_toggle_radius() * 1.25
			var close_r: float = clampf(toggle_r * 0.75, 18.0, 32.0)
			if _hud_button_rect(_settings_sound_center(), toggle_r).has_point(pos):
				return "settings_sound"
			if _hud_button_rect(_settings_music_center(), toggle_r).has_point(pos):
				return "settings_music"
			if _hud_button_rect(_settings_close_center(), close_r).has_point(pos):
				return "settings_close"
	return ""


func _draw() -> void:
	if size.x <= 0.0 or size.y <= 0.0:
		return
	match mode:
		UI.MENU:
			_draw_menu()
		UI.READY:
			_draw_hud(true)
			_draw_frank_quip()
		UI.RESOLVING, UI.AUTO_FINISHING:
			_draw_hud(false)
		UI.WON:
			_draw_win()
		UI.DEADLOCK_LOSS, UI.DOOMED_LOSS:
			_draw_fail(mode == UI.DEADLOCK_LOSS)
		UI.CONFIRM_FORFEIT:
			_draw_confirm()
		UI.SETTINGS:
			_draw_settings()
		UI.VAULTING:
			_draw_vaulting()


func _draw_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	var c: Vector2 = _menu_play_center()
	var r: float = _menu_play_radius()
	_draw_box(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Palette.PANEL, Palette.BORDER, int(r * 0.45), 3)
	_draw_play_icon(c + Vector2(r * 0.08, 0.0), r * 0.42, Palette.WHITE)
	var m: Dictionary = _metrics()
	_draw_icon_button(_menu_settings_center(), float(m["hud_radius"]), "settings", 1.0)


func _draw_hud(active: bool) -> void:
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	var alpha: float = 1.0 if active else 0.28
	if demo_mode:
		_draw_icon_button(_hud_back_center(), r, "back", 1.0)
		var c: Vector2 = Vector2(float(m["w"]) * 0.5, float(m["top_bar"]) * 0.5)
		_draw_play_icon(c + Vector2(r * 0.10, 0.0), r * 0.55, Color(Palette.WHITE, 0.55))
		return
	_draw_icon_button(_hud_back_center(), r, "back", alpha)
	_draw_icon_button(_hud_settings_center(), r, "settings", alpha)
	_draw_icon_button(_hud_frank_center(), _hud_frank_radius(), "frank", alpha)
	_draw_vault_button(_hud_vault_center(), _hud_vault_radius(), alpha, vault_available)
	_draw_icon_button(_hud_restart_center(), r, "restart", alpha)


func _draw_fail(is_deadlock: bool) -> void:
	var panel: Rect2 = _fail_panel_rect()
	_draw_box(panel, Color(Palette.PANEL, 0.97), Palette.WHITE, 16, 3)
	var icon_center := Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.32)
	var icon_r: float = min(panel.size.y * 0.17, panel.size.x * 0.10)
	if is_deadlock:
		_draw_deadlock_icon(icon_center, icon_r, Palette.WHITE)
	else:
		_draw_doom_icon(icon_center, icon_r, Palette.WHITE)
	var layout: Dictionary = _panel_button_layout(panel)
	var r: float = float(layout["radius"])
	# Restart (left), Vault (center when available) and Back (right).
	_draw_icon_button(layout["left_center"], r, "restart", 1.0)
	if vault_available:
		_draw_vault_button(_fail_vault_center(panel), _fail_vault_radius(panel), 1.0, true)
	_draw_icon_button(layout["right_center"], r, "back", 1.0)


func _draw_confirm() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), true)
	var panel: Rect2 = _confirm_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 18, 3)
	var icon_center := Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.30)
	_draw_warning_icon(icon_center, min(panel.size.y * 0.13, panel.size.x * 0.08), Palette.WHITE)
	var layout: Dictionary = _panel_button_layout(panel)
	var r: float = float(layout["radius"])
	_draw_icon_button(layout["left_center"], r, "back", 1.0)
	_draw_icon_button(layout["right_center"], r, "forfeit", 1.0)


func _draw_win() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.58), true)
	var panel: Rect2 = _win_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 20, 3)
	var bd: Dictionary = result_breakdown
	if bd.is_empty():
		bd = {
			"baseScore": placeholder_score, "elapsedMs": elapsed_ms, "timeLoss": 0,
			"cleanScore": placeholder_score, "hintCalls": 0, "hintTotalPenalty": 0,
			"finalScore": placeholder_score, "assisted": false,
		}
	var font: Font = ThemeDB.fallback_font
	var text_color: Color = Palette.WHITE
	var cx: float = panel.get_center().x
	var total_score: int = int(bd.get("finalScore", placeholder_score))
	var assisted: bool = bool(bd.get("assisted", false))
	var hint_calls: int = int(bd.get("hintCalls", 0))
	# Assisted Frank badge (face icon + call count), top-left inside the panel.
	if assisted:
		var badge_c := Vector2(panel.position.x + panel.size.x * 0.15, panel.position.y + panel.size.y * 0.055)
		_draw_frank_face(badge_c, min(panel.size.y * 0.050, panel.size.x * 0.052), Color("#f1c84b"))
		if font != null:
			var badge_text: String = "×" + str(max(1, hint_calls))
			draw_string(font, badge_c + Vector2(panel.size.y * 0.045, panel.size.y * 0.022), badge_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, int(max(13.0, panel.size.y * 0.045)), text_color)
	# Top row: final total (star icon + big number).
	var total_font: int = int(clampf(panel.size.y * 0.115, 26.0, 62.0))
	var star_r: float = min(panel.size.y * 0.070, panel.size.x * 0.080)
	var total_text: String = str(total_score)
	var total_w: float = 0.0
	if font != null:
		total_w = font.get_string_size(total_text, HORIZONTAL_ALIGNMENT_LEFT, -1, total_font).x
	var group_w: float = star_r * 2.0 + total_font * 0.35 + total_w
	var total_y: float = panel.position.y + panel.size.y * 0.165
	var star_x: float = cx - group_w * 0.5 + star_r
	_draw_star_icon(Vector2(star_x, total_y), star_r, Color("#f1c84b"))
	if font != null:
		draw_string(font, Vector2(star_x + star_r * 1.35, total_y + total_font * 0.35), total_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, total_font, text_color)
	# Icon/number score breakdown rows.
	var rows: Array = [
		{"icon": "clock", "value": "%.1f" % (float(int(bd.get("elapsedMs", elapsed_ms))) / 1000.0)},
		{"icon": "base", "value": str(int(bd.get("baseScore", 0)))},
		{"icon": "timeloss", "value": str(int(bd.get("timeLoss", 0)))},
		{"icon": "clean", "value": str(int(bd.get("cleanScore", 0)))},
	]
	if assisted:
		rows.append({"icon": "frank", "value": str(int(bd.get("hintTotalPenalty", 0)))})
	var row_font: int = int(clampf(panel.size.y * 0.066, 16.0, 36.0))
	var icon_r: float = min(panel.size.y * 0.034, panel.size.x * 0.040)
	var row_start: float = panel.position.y + panel.size.y * 0.305
	var row_step: float = panel.size.y * (0.078 if assisted else 0.092)
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var row_y: float = row_start + row_step * float(i)
		var icon_center := Vector2(panel.position.x + panel.size.x * 0.21, row_y)
		_draw_breakdown_icon(icon_center, icon_r, str(row["icon"]), text_color)
		if font != null:
			var value_text: String = str(row["value"])
			if str(row["icon"]) == "timeloss" or str(row["icon"]) == "frank":
				value_text = "-" + value_text
			draw_string(font, Vector2(panel.position.x + panel.size.x * 0.35, row_y + row_font * 0.34), value_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, row_font, text_color)
	var layout: Dictionary = _panel_button_layout(panel)
	var r: float = float(layout["radius"])
	_draw_icon_button(layout["left_center"], r, "restart", 1.0)
	_draw_icon_button(layout["right_center"], r, "back", 1.0)
	if next_available:
		_draw_icon_button(_win_next_center(panel), _win_next_radius(panel), "next", 1.0)


func _draw_breakdown_icon(c: Vector2, r: float, kind: String, color: Color) -> void:
	match kind:
		"clock":
			_draw_clock_icon(c, r, color)
		"base":
			# Medal / target icon for base score.
			var w: float = max(2.0, r * 0.20)
			draw_arc(c, r * 0.72, 0.0, TAU, 24, color, w, true)
			draw_circle(c, r * 0.26, color)
		"timeloss":
			_draw_clock_icon(c, r * 0.92, color)
			draw_line(c + Vector2(r * 0.55, r * 0.55), c + Vector2(r * 1.05, r * 1.05), Palette.PANEL, max(3.0, r * 0.42), false)
			draw_line(c + Vector2(r * 0.55, r * 0.55), c + Vector2(r * 1.05, r * 1.05), color, max(1.8, r * 0.18), true)
		"clean":
			var w2: float = max(2.2, r * 0.24)
			draw_arc(c, r * 0.76, 0.0, TAU, 24, color, max(1.8, r * 0.17), true)
			draw_polyline(PackedVector2Array([
				c + Vector2(-r * 0.38, 0.0),
				c + Vector2(-r * 0.08, r * 0.32),
				c + Vector2(r * 0.44, -r * 0.34),
			]), color, w2, true)
		"frank":
			_draw_frank_face(c, r * 0.82, color)
		_:
			draw_circle(c, r * 0.55, color)


func _draw_frank_face(c: Vector2, r: float, color: Color) -> void:
	# Angry Frank face: head outline, slanted brows, eyes and frowning mouth.
	var w: float = max(1.8, r * 0.14)
	draw_arc(c, r * 0.82, 0.0, TAU, 28, color, w, true)
	draw_line(c + Vector2(-r * 0.52, -r * 0.36), c + Vector2(-r * 0.10, -r * 0.14), color, w, true)
	draw_line(c + Vector2(r * 0.52, -r * 0.36), c + Vector2(r * 0.10, -r * 0.14), color, w, true)
	draw_circle(c + Vector2(-r * 0.28, -r * 0.02), max(1.1, r * 0.10), color)
	draw_circle(c + Vector2(r * 0.28, -r * 0.02), max(1.1, r * 0.10), color)
	draw_arc(c + Vector2(0.0, r * 0.46), r * 0.38, PI + 0.35, TAU - 0.35, 14, color, w, true)


func _draw_frank_icon(c: Vector2, r: float, color: Color) -> void:
	# Phone handset + Frank face for the Call Frank HUD button.
	_draw_frank_face(c, r, color)
	# Small handset over the lower-right corner.
	var hc: Vector2 = c + Vector2(r * 0.62, r * 0.62)
	draw_arc(hc, r * 0.26, PI * 0.12, PI * 0.88, 10, color, max(1.8, r * 0.16), true)


func _draw_frank_quip() -> void:
	if not frank_visible:
		return
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var margin: float = float(m["margin"])
	var top_bar: float = float(m["top_bar"])
	var bubble_h: float = clampf(h * 0.085, 58.0, 126.0)
	var bubble_w: float = w * 0.76
	var bubble := Rect2((w - bubble_w) * 0.5, top_bar + margin * 0.35, bubble_w, bubble_h)
	var pop: float = clampf(frank_progress, 0.0, 1.0)
	var scale_pop: float = 0.82 + 0.18 * pop
	var center: Vector2 = bubble.get_center()
	var scaled := Rect2(center - bubble.size * 0.5 * scale_pop, bubble.size * scale_pop)
	_draw_box(scaled, Color(Palette.PANEL_LIGHT, 0.98), Palette.WHITE, int(clampf(bubble_h * 0.28, 10.0, 26.0)), 2)
	var face_r: float = min(scaled.size.y * 0.34, scaled.size.x * 0.075)
	var face_c := Vector2(scaled.position.x + face_r * 1.9, scaled.get_center().y)
	_draw_frank_face(face_c, face_r, Color("#f1c84b"))
	var font: Font = ThemeDB.fallback_font
	if font != null and frank_quip != "":
		var text_x: float = face_c.x + face_r * 1.7
		var text_w: float = scaled.end.x - text_x - face_r * 0.8
		var font_size: int = int(clampf(scaled.size.y * 0.27, 12.0, 24.0))
		draw_multiline_string(font, Vector2(text_x, scaled.get_center().y + float(font_size) * 0.34), frank_quip,
			HORIZONTAL_ALIGNMENT_CENTER, text_w, font_size, 2, Palette.WHITE)


func _draw_vaulting() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.28), true)
	var c: Vector2 = _vault_door_center()
	var r: float = _vault_door_radius()
	# Suction rings pulling toward the opening door.
	for ring in range(3):
		var phase: float = fposmod(vault_progress * 1.6 + float(ring) / 3.0, 1.0)
		var rr: float = r * (1.15 + phase * 1.25)
		var alpha: float = (1.0 - phase) * 0.45
		draw_arc(c, rr, 0.0, TAU, 36, Color(Palette.WHITE, alpha), 2.5, true)
	_draw_vault_icon(c, r, Palette.WHITE, vault_progress)


func _draw_vault_button(center: Vector2, radius: float, alpha: float, available: bool) -> void:
	var effective_alpha: float = alpha if available else alpha * 0.35
	var rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95 * effective_alpha), Color(Palette.BORDER, effective_alpha), int(radius * 0.40), 2)
	_draw_vault_icon(center, radius * 0.56, Color(Palette.WHITE, effective_alpha), 0.0)


func _draw_vault_icon(c: Vector2, r: float, color: Color, open_amount: float) -> void:
	var frame_w: float = max(2.0, r * 0.14)
	_draw_box(Rect2(c - Vector2(r * 0.92, r * 0.92), Vector2(r * 1.84, r * 1.84)), Color.TRANSPARENT, color, int(max(4.0, r * 0.24)), int(ceil(frame_w)))
	var door_r: float = r * 0.66
	draw_arc(c, door_r, 0.0, TAU, 36, color, max(2.0, r * 0.11), true)
	if open_amount > 0.02:
		var open_t: float = clampf(open_amount, 0.0, 1.0)
		draw_circle(c, door_r * (0.85 + 0.15 * open_t), Color(Palette.WHITE, 0.10 + 0.45 * open_t))
		draw_circle(c, door_r * 0.35, Color(Palette.WHITE, 0.35 + 0.5 * open_t))
	else:
		for i in range(6):
			var ang: float = TAU * float(i) / 6.0
			var d := Vector2(cos(ang), sin(ang))
			draw_line(c + d * r * 0.22, c + d * door_r * 0.86, color, max(1.8, r * 0.075), true)
		draw_circle(c, r * 0.17, color)
		for k in range(4):
			var corner := c + Vector2(-1.0 if k % 2 == 0 else 1.0, -1.0 if k < 2 else 1.0) * r * 0.78
			draw_circle(corner, max(1.2, r * 0.055), color)


func _draw_settings() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), true)
	var panel: Rect2 = _settings_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 18, 3)
	var tr: float = _settings_toggle_radius()
	_draw_toggle_button(_settings_sound_center(), tr, "sound", settings_sound)
	_draw_toggle_button(_settings_music_center(), tr, "music", settings_music)
	var cr: float = clampf(tr * 0.75, 18.0, 32.0)
	_draw_icon_button(_settings_close_center(), cr, "back", 1.0)


func _draw_toggle_button(center: Vector2, radius: float, icon_name: String, active: bool) -> void:
	var rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	var fill: Color = Color(Palette.PANEL_LIGHT, 0.95) if active else Color(Palette.PANEL, 0.85)
	var border: Color = Palette.WHITE if active else Palette.BORDER
	_draw_box(rect, fill, border, int(radius * 0.42), 2)
	var color: Color = Palette.WHITE if active else Color(Palette.WHITE, 0.55)
	if icon_name == "sound":
		_draw_speaker_icon(center, radius * 0.50, color)
	else:
		_draw_music_icon(center, radius * 0.50, color)
	if not active:
		var w: float = max(2.5, radius * 0.14)
		draw_line(center + Vector2(-radius * 0.48, -radius * 0.48), center + Vector2(radius * 0.48, radius * 0.48), Palette.WHITE, w, true)


func _draw_icon_button(center: Vector2, radius: float, icon_name: String, alpha: float) -> void:
	var rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95 * alpha), Color(Palette.BORDER, alpha), int(radius * 0.45), 2)
	var color: Color = Color(Palette.WHITE, alpha)
	match icon_name:
		"back":
			_draw_back_icon(center, radius * 0.48, color)
		"restart":
			_draw_restart_icon(center, radius * 0.48, color)
		"forfeit":
			_draw_forfeit_icon(center, radius * 0.48, color)
		"settings":
			_draw_gear_icon(center, radius * 0.48, color)
		"frank":
			_draw_frank_icon(center, radius * 0.52, color)
		"next":
			_draw_next_icon(center, radius * 0.48, color)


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


func _draw_back_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.5, r * 0.24)
	draw_line(c + Vector2(-r * 0.35, 0.0), c + Vector2(r * 0.72, 0.0), color, w, true)
	draw_polyline(PackedVector2Array([
		c + Vector2(-r * 0.72, 0.0),
		c + Vector2(-r * 0.10, -r * 0.62),
	]), color, w, true)
	draw_polyline(PackedVector2Array([
		c + Vector2(-r * 0.72, 0.0),
		c + Vector2(-r * 0.10, r * 0.62),
	]), color, w, true)


func _draw_restart_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.5, r * 0.22)
	draw_arc(c, r * 0.62, deg_to_rad(-55.0), deg_to_rad(255.0), 28, color, w, true)
	var tip := c + Vector2(r * 0.62 * cos(deg_to_rad(-55.0)), r * 0.62 * sin(deg_to_rad(-55.0)))
	var dir := Vector2(cos(deg_to_rad(-55.0)), sin(deg_to_rad(-55.0)))
	var perp := Vector2(-dir.y, dir.x)
	draw_colored_polygon(PackedVector2Array([
		tip + dir * r * 0.34,
		tip + perp * r * 0.32,
		tip - perp * r * 0.32,
	]), color)


func _draw_play_icon(c: Vector2, r: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 0.62, -r * 0.82),
		c + Vector2(-r * 0.62, r * 0.82),
		c + Vector2(r * 0.86, 0.0),
	]), color)


func _draw_forfeit_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.5, r * 0.20)
	# Open door outline.
	var door := Rect2(c + Vector2(-r * 0.78, -r * 0.78), Vector2(r * 0.86, r * 1.56))
	draw_rect(door, color, false, w)
	# Arrow leaving to the right.
	draw_line(c + Vector2(-r * 0.10, 0.0), c + Vector2(r * 0.78, 0.0), color, w, true)
	draw_polyline(PackedVector2Array([
		c + Vector2(r * 0.34, -r * 0.42),
		c + Vector2(r * 0.78, 0.0),
		c + Vector2(r * 0.34, r * 0.42),
	]), color, w, true)


func _draw_gear_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	draw_arc(c, r * 0.44, 0.0, TAU, 20, color, w, true)
	draw_circle(c, r * 0.16, color)
	for i in range(8):
		var ang: float = TAU * float(i) / 8.0
		var d := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-d.y, d.x)
		var inner: Vector2 = c + d * r * 0.54
		var outer: Vector2 = c + d * r * 0.86
		draw_line(inner, outer, color, max(2.0, r * 0.22), true)
		draw_line(outer - perp * w * 0.2, outer + perp * w * 0.2, color, max(2.0, r * 0.22), true)


func _draw_speaker_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 0.72, -r * 0.20),
		c + Vector2(-r * 0.38, -r * 0.20),
		c + Vector2(0.02, -r * 0.58),
		c + Vector2(0.02, r * 0.58),
		c + Vector2(-r * 0.38, r * 0.20),
		c + Vector2(-r * 0.72, r * 0.20),
	]), color)
	draw_arc(c + Vector2(r * 0.12, 0.0), r * 0.48, -PI * 0.32, PI * 0.32, 12, color, w, true)
	draw_arc(c + Vector2(r * 0.12, 0.0), r * 0.78, -PI * 0.30, PI * 0.30, 16, color, w, true)


func _draw_music_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	draw_line(c + Vector2(-r * 0.16, r * 0.34), c + Vector2(-r * 0.16, -r * 0.58), color, w, true)
	draw_line(c + Vector2(-r * 0.16, -r * 0.58), c + Vector2(r * 0.58, -r * 0.78), color, w, true)
	draw_line(c + Vector2(r * 0.58, -r * 0.78), c + Vector2(r * 0.58, r * 0.12), color, w, true)
	draw_circle(c + Vector2(-r * 0.42, r * 0.44), r * 0.28, color)
	draw_circle(c + Vector2(r * 0.32, r * 0.22), r * 0.28, color)


func _draw_next_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	draw_colored_polygon(PackedVector2Array([
		c + Vector2(-r * 0.72, -r * 0.62),
		c + Vector2(-r * 0.10, 0.0),
		c + Vector2(-r * 0.72, r * 0.62),
	]), color)
	draw_line(c + Vector2(r * 0.08, -r * 0.62), c + Vector2(r * 0.68, 0.0), color, w, true)
	draw_line(c + Vector2(r * 0.08, r * 0.62), c + Vector2(r * 0.68, 0.0), color, w, true)
	draw_line(c + Vector2(r * 0.76, -r * 0.62), c + Vector2(r * 0.76, r * 0.62), color, w, true)


func _draw_clock_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.0, r * 0.20)
	draw_arc(c, r * 0.78, 0.0, TAU, 32, color, w, true)
	draw_line(c, c + Vector2(0.0, -r * 0.50), color, w, true)
	draw_line(c, c + Vector2(r * 0.40, r * 0.18), color, w, true)


func _draw_star_icon(c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var angle: float = -PI * 0.5 + TAU * float(i) / 10.0
		var rad: float = r * (1.0 if i % 2 == 0 else 0.46)
		pts.append(c + Vector2(cos(angle), sin(angle)) * rad)
	draw_colored_polygon(pts, color)


func _draw_warning_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.5, r * 0.20)
	var pts := PackedVector2Array([
		c + Vector2(0.0, -r * 0.92),
		c + Vector2(r * 0.92, r * 0.76),
		c + Vector2(-r * 0.92, r * 0.76),
	])
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[0]]), color, w, true)
	draw_line(c + Vector2(0.0, -r * 0.28), c + Vector2(0.0, r * 0.24), color, w, true)
	draw_circle(c + Vector2(0.0, r * 0.50), max(1.6, w * 0.58), color)


func _draw_deadlock_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	# Jammed bay: outer bay + two car blocks packed inside.
	draw_rect(Rect2(c - Vector2(r * 0.95, r * 0.78), Vector2(r * 1.90, r * 1.56)), color, false, w)
	var car_w: float = r * 1.18
	var car_h: float = r * 0.38
	draw_rect(Rect2(c + Vector2(-car_w * 0.5, -r * 0.50), Vector2(car_w, car_h)), color, true)
	draw_rect(Rect2(c + Vector2(-car_w * 0.5, -r * 0.04), Vector2(car_w, car_h)), color, true)
	draw_rect(Rect2(c + Vector2(-car_w * 0.5, r * 0.42), Vector2(car_w, car_h)), color, true)


func _draw_doom_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.5, r * 0.20)
	var pts := PackedVector2Array([
		c + Vector2(0.0, -r * 0.95),
		c + Vector2(r * 0.90, 0.0),
		c + Vector2(0.0, r * 0.95),
		c + Vector2(-r * 0.90, 0.0),
	])
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), color, w, true)
	draw_line(c + Vector2(-r * 0.34, -r * 0.34), c + Vector2(r * 0.34, r * 0.34), color, w, true)
	draw_line(c + Vector2(r * 0.34, -r * 0.34), c + Vector2(-r * 0.34, r * 0.34), color, w, true)
