extends Control
## Icon/number-only HUD, result panel, fail overlay, forfeit confirm and menu
## placeholder. No prose labels; numbers appear only on the result panel.

const Palette = preload("res://src/themes/default_palette.gd")
const Fonts = preload("res://src/themes/fonts.gd")
const FrankArt = preload("res://src/presentation/frank_art.gd")
const AssetArt = preload("res://src/presentation/asset_art.gd")
const UI = preload("res://src/presentation/ui_state.gd")

const VAULT_WARNING_TEXT: String = "Entering the Vault will forfeit the current level."
const OUT_OF_MOVES_TEXT: String = "Out of valid moves"
const THEME_CHOICES: Array[String] = ["system", "light", "dark"]
const THEME_LABELS: Dictionary = {"system": "System", "light": "Light", "dark": "Dark"}
const LICENSES_TITLE: String = "Licenses"
const LICENSES_TEXT: String = """The EB Garamond font was designed by Georg Duffner and Octavio Pardo. Copyright 2017 The EB Garamond Project Authors.

The Comfortaa font was designed by Johan Aakerlund. Copyright 2011 The Comfortaa Project.

These fonts are licensed under the Open Font License (https://openfontlicense.org/), which allows use in any product or project—print or digital, commercial or otherwise.

Godot Engine

Copyright (c) 2014-present Godot Engine contributors.
Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.

Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

The Godot Engine icon is licensed under Creative Commons Attribution 4.0 International (Godot Engine contributors)."""

var mode: String = UI.READY
var elapsed_ms: int = 0
var placeholder_score: int = 0
var result_breakdown: Dictionary = {}
var settings_sound: bool = true
var settings_music: bool = true
var settings_auto_play: bool = true
var settings_theme: String = "system"
var vault_available: bool = true
var vault_target_rect: Rect2 = Rect2()
var modal_hud_enabled: bool = true
var next_available: bool = false
var demo_mode: bool = false
var frank_visible: bool = false
var frank_quip: String = ""
var about_license_open: bool = false
var _about_license_scroll: float = 0.0
var vault_count: int = 0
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
	about_license_open = false
	_about_license_scroll = 0.0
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


func set_settings(sound_on: bool, music_on: bool, auto_play_on: bool = true, theme_mode: String = "system") -> void:
	settings_sound = sound_on
	settings_music = music_on
	settings_auto_play = auto_play_on
	settings_theme = theme_mode if THEME_CHOICES.has(theme_mode) else "system"
	queue_redraw()


func set_vault_available(available: bool) -> void:
	vault_available = available
	queue_redraw()


func set_vault_count(count: int) -> void:
	var clamped: int = max(0, count)
	if vault_count == clamped:
		return
	vault_count = clamped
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


func _hud_center_y() -> float:
	var m: Dictionary = _metrics()
	return float(m["top_bar"]) * 0.5


func _hud_vault_center() -> Vector2:
	## Persistent top-left Vault button (same position in every view).
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["margin"]) + r, _hud_center_y())


func _hud_levels_center() -> Vector2:
	## Level explorer button centred between Vault (left) and Restart (centre).
	return (_hud_vault_center() + _hud_restart_center()) * 0.5


func _hud_restart_center() -> Vector2:
	## Persistent top-centre Restart button in the level view.
	var m: Dictionary = _metrics()
	return Vector2(float(m["w"]) * 0.5, _hud_center_y())


func _hud_settings_center() -> Vector2:
	## Persistent top-right Settings button (same position in every view).
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["w"]) - float(m["margin"]) - r, _hud_center_y())


func _hud_about_center() -> Vector2:
	## About button centred between Restart (centre) and Settings (right).
	return (_hud_restart_center() + _hud_settings_center()) * 0.5


func _hud_vault_radius() -> float:
	var m: Dictionary = _metrics()
	return float(m["hud_radius"])


func _vault_door_center() -> Vector2:
	var m: Dictionary = _metrics()
	return Vector2(float(m["w"]) * 0.5, float(m["h"]) * 0.30)


func _vault_door_radius() -> float:
	var m: Dictionary = _metrics()
	return clampf(min(float(m["w"]), float(m["h"])) * 0.11, 48.0, 110.0)


func _win_next_center(panel: Rect2) -> Vector2:
	var assisted: bool = bool(result_breakdown.get("assisted", false))
	var y_frac: float = 0.835 if assisted else 0.78
	return Vector2(panel.get_center().x, panel.position.y + panel.size.y * y_frac)


func _win_next_radius(panel: Rect2) -> float:
	var layout: Dictionary = _panel_button_layout(panel)
	return float(layout["radius"]) * 0.78


func _win_next_rect(panel: Rect2) -> Rect2:
	var c: Vector2 = _win_next_center(panel)
	var r: float = _win_next_radius(panel)
	var half_w: float = clampf(panel.size.x * 0.25, r * 2.0, 180.0)
	var half_h: float = r * 1.08
	return Rect2(c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)


func _menu_settings_center() -> Vector2:
	return _hud_settings_center()


func _hud_button_rect(center: Vector2, radius: float) -> Rect2:
	return Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)


func _settings_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.78
	var panel_h: float = h * 0.44
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _settings_theme_button_rect(index: int) -> Rect2:
	var panel: Rect2 = _settings_panel_rect()
	var side_pad: float = panel.size.x * 0.07
	var gap: float = panel.size.x * 0.035
	var total_w: float = panel.size.x - side_pad * 2.0
	var button_w: float = (total_w - gap * 2.0) / 3.0
	var button_h: float = clampf(panel.size.y * 0.085, 42.0, 58.0)
	var y: float = panel.position.y + panel.size.y * 0.20
	var x: float = panel.position.x + side_pad + float(index) * (button_w + gap)
	return Rect2(x, y, button_w, button_h)


func _settings_theme_button_center(index: int) -> Vector2:
	return _settings_theme_button_rect(index).get_center()


func _settings_theme_label_area() -> Rect2:
	var panel: Rect2 = _settings_panel_rect()
	return Rect2(panel.position.x + panel.size.x * 0.08, panel.position.y, panel.size.x * 0.84, panel.size.y)


func _settings_theme_label_y() -> float:
	var panel: Rect2 = _settings_panel_rect()
	return panel.position.y + panel.size.y * 0.125


func _settings_toggle_radius() -> float:
	var m: Dictionary = _metrics()
	var panel: Rect2 = _settings_panel_rect()
	return clampf(min(panel.size.x, panel.size.y) * 0.17, 22.0, 42.0)


func _settings_sound_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.22, panel.position.y + panel.size.y * 0.53)


func _settings_music_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.50, panel.position.y + panel.size.y * 0.53)


func _settings_auto_play_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.78, panel.position.y + panel.size.y * 0.53)


func _settings_close_center() -> Vector2:
	var panel: Rect2 = _settings_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.50, panel.position.y + panel.size.y * 0.86)


func _settings_close_rect() -> Rect2:
	var panel: Rect2 = _settings_panel_rect()
	var c: Vector2 = _settings_close_center()
	var half_w: float = clampf(panel.size.x * 0.17, 60.0, 130.0)
	var half_h: float = clampf(min(panel.size.x, panel.size.y) * 0.10, 22.0, 34.0)
	return Rect2(c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)


func _about_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.80
	var panel_h: float = h * 0.86
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _about_license_center() -> Vector2:
	var panel: Rect2 = _about_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.30, panel.position.y + panel.size.y * 0.90)


func _about_close_center() -> Vector2:
	var panel: Rect2 = _about_panel_rect()
	return Vector2(panel.position.x + panel.size.x * 0.70, panel.position.y + panel.size.y * 0.90)


func _about_license_rect() -> Rect2:
	var panel: Rect2 = _about_panel_rect()
	var c: Vector2 = _about_license_center()
	var half_w: float = clampf(panel.size.x * 0.20, 70.0, 150.0)
	var half_h: float = clampf(min(panel.size.x, panel.size.y) * 0.075, 20.0, 32.0)
	return Rect2(c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)


func _about_close_rect() -> Rect2:
	var panel: Rect2 = _about_panel_rect()
	var c: Vector2 = _about_close_center()
	var half_w: float = clampf(panel.size.x * 0.20, 70.0, 150.0)
	var half_h: float = clampf(min(panel.size.x, panel.size.y) * 0.075, 20.0, 32.0)
	return Rect2(c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)


func _about_license_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.86
	var panel_h: float = h * 0.78
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _about_license_scroll_rect() -> Rect2:
	var panel: Rect2 = _about_license_panel_rect()
	var pad: float = clampf(panel.size.x * 0.045, 16.0, 30.0)
	var top: float = panel.position.y + clampf(panel.size.y * 0.105, 54.0, 84.0)
	var close_rect: Rect2 = _about_license_close_rect()
	var bottom: float = close_rect.position.y - pad * 0.55
	return Rect2(panel.position.x + pad, top, panel.size.x - pad * 2.0, max(10.0, bottom - top))


func _about_license_close_rect() -> Rect2:
	var panel: Rect2 = _about_license_panel_rect()
	var c := Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.905)
	var half_w: float = clampf(panel.size.x * 0.20, 70.0, 150.0)
	var half_h: float = clampf(min(panel.size.x, panel.size.y) * 0.075, 20.0, 32.0)
	return Rect2(c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0)


func open_about_license() -> void:
	about_license_open = true
	_about_license_scroll = 0.0
	queue_redraw()


func close_about_license() -> void:
	about_license_open = false
	_about_license_scroll = 0.0
	queue_redraw()


func _license_wrapped_lines(width: float, font_size: int) -> Array[String]:
	var lines: Array[String] = []
	var font: Font = Fonts.body()
	if font == null:
		return lines
	for paragraph in LICENSES_TEXT.split("\n"):
		if paragraph.strip_edges() == "":
			lines.append("")
			continue
		var current: String = ""
		for word in paragraph.split(" ", false):
			var trial: String = word if current == "" else current + " " + word
			if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
				current = trial
			else:
				if current != "":
					lines.append(current)
				current = word
		if current != "":
			lines.append(current)
	return lines


func _about_license_max_scroll() -> float:
	var scroll_rect: Rect2 = _about_license_scroll_rect()
	var lines: Array[String] = _license_wrapped_lines(scroll_rect.size.x - 16.0, Palette.BODY_FONT_SIZE)
	var line_step: float = float(Palette.BODY_FONT_SIZE) * 1.35
	var content_h: float = float(lines.size()) * line_step
	return maxf(0.0, content_h - scroll_rect.size.y)


func scroll_about_license(delta_px: float) -> void:
	if not about_license_open:
		return
	_about_license_scroll = clampf(_about_license_scroll + delta_px, 0.0, _about_license_max_scroll())
	queue_redraw()


func _fail_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var margin: float = float(m["margin"])
	var top_bar: float = float(m["top_bar"])
	var panel_w: float = w - 2.0 * (margin + w * 0.04)
	var panel_h: float = h * 0.16 - 4.0
	return Rect2(margin + w * 0.04, top_bar + margin * 0.25 + 4.0, panel_w, panel_h)


func _fail_restart_radius() -> float:
	var panel: Rect2 = _fail_panel_rect()
	var hud_r: float = float(_metrics()["hud_radius"])
	var panel_r: float = minf(panel.size.y * 0.20, panel.size.x * 0.085)
	return maxf(panel_r, hud_r * 1.35)


func _fail_restart_center() -> Vector2:
	var panel: Rect2 = _fail_panel_rect()
	return Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.69)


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
	var panel_w: float = w * 0.78
	var panel_h: float = h * 0.30
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _confirm_vault_panel_rect() -> Rect2:
	var m: Dictionary = _metrics()
	var w: float = float(m["w"])
	var h: float = float(m["h"])
	var panel_w: float = w * 0.82
	var panel_h: float = h * 0.34
	return Rect2((w - panel_w) * 0.5, (h - panel_h) * 0.5, panel_w, panel_h)


func _panel_button_layout(panel: Rect2) -> Dictionary:
	var r: float = clampf(min(panel.size.x, panel.size.y) * 0.17, 20.0, 36.0)
	var y: float = panel.end.y - panel.size.y * 0.22
	var left_c := Vector2(panel.position.x + panel.size.x * 0.27, y)
	var right_c := Vector2(panel.position.x + panel.size.x * 0.73, y)
	var half_w: float = panel.size.x * 0.21
	var half_h: float = r * 1.05
	return {
		"radius": r,
		"left_center": left_c,
		"right_center": right_c,
		"left_rect": Rect2(left_c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0),
		"right_rect": Rect2(right_c - Vector2(half_w, half_h), Vector2(half_w, half_h) * 2.0),
	}


func _menu_play_center() -> Vector2:
	return size * 0.5


func _menu_play_radius() -> float:
	return clampf(min(size.x, size.y) * 0.17, 48.0, 110.0)


func _hud_action_at(pos: Vector2) -> String:
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	if _hud_button_rect(_hud_vault_center(), _hud_vault_radius() * 1.2).has_point(pos):
		return "vault"
	if _hud_button_rect(_hud_levels_center(), r * 1.2).has_point(pos):
		return "levels"
	if _hud_button_rect(_hud_restart_center(), r * 1.2).has_point(pos):
		return "restart"
	if _hud_button_rect(_hud_about_center(), r * 1.2).has_point(pos):
		return "about"
	if _hud_button_rect(_hud_settings_center(), r * 1.2).has_point(pos):
		return "settings"
	return ""


func button_at(pos: Vector2) -> String:
	match mode:
		UI.READY, UI.RESOLVING, UI.AUTO_FINISHING:
			# Top-bar controls stay tappable during cascades/animations.
			var hud: String = _hud_action_at(pos)
			if hud != "":
				return hud
		UI.WON:
			var hud_won: String = _hud_action_at(pos)
			if hud_won != "":
				return hud_won
			var win_panel: Rect2 = _win_panel_rect()
			if next_available and _win_next_rect(win_panel).grow(4.0).has_point(pos):
				return "next"
		UI.DEADLOCK_LOSS, UI.DOOMED_LOSS:
			var hud_fail: String = _hud_action_at(pos)
			if hud_fail != "":
				return hud_fail
			if _hud_button_rect(_fail_restart_center(), _fail_restart_radius() * 1.2).has_point(pos):
				return "restart"
		UI.CONFIRM_FORFEIT:
			if modal_hud_enabled:
				var hud_mode_confirm: String = _hud_action_at(pos)
				if hud_mode_confirm != "":
					return hud_mode_confirm
			var confirm_panel: Rect2 = _confirm_panel_rect()
			var layout3: Dictionary = _panel_button_layout(confirm_panel)
			if (layout3["left_rect"] as Rect2).has_point(pos):
				return "cancel"
			if (layout3["right_rect"] as Rect2).has_point(pos):
				return "forfeit"
			if not confirm_panel.has_point(pos):
				return "cancel"
			return ""
		UI.CONFIRM_VAULT:
			if modal_hud_enabled:
				var hud_mode_vault: String = _hud_action_at(pos)
				if hud_mode_vault != "":
					return hud_mode_vault
			var vault_confirm_panel: Rect2 = _confirm_vault_panel_rect()
			var layout4: Dictionary = _panel_button_layout(vault_confirm_panel)
			if (layout4["left_rect"] as Rect2).has_point(pos):
				return "cancel_vault"
			if (layout4["right_rect"] as Rect2).has_point(pos):
				return "confirm_vault"
			if not vault_confirm_panel.has_point(pos):
				return "cancel_vault"
			return ""
		UI.MENU:
			var m2: Dictionary = _metrics()
			var hr: float = float(m2["hud_radius"])
			if _hud_button_rect(_hud_about_center(), hr * 1.2).has_point(pos):
				return "about"
			if _hud_button_rect(_menu_settings_center(), hr * 1.2).has_point(pos):
				return "settings"
			var c: Vector2 = _menu_play_center()
			var r2: float = _menu_play_radius() * 1.2
			if Rect2(c - Vector2(r2, r2), Vector2(r2, r2) * 2.0).has_point(pos):
				return "play"
		UI.SETTINGS:
			if modal_hud_enabled:
				var hud_mode_settings: String = _hud_action_at(pos)
				if hud_mode_settings != "":
					return hud_mode_settings
			var settings_panel: Rect2 = _settings_panel_rect()
			for i in range(THEME_CHOICES.size()):
				if _settings_theme_button_rect(i).grow(3.0).has_point(pos):
					return "settings_theme_" + THEME_CHOICES[i]
			var toggle_r: float = _settings_toggle_radius() * 1.25
			if _hud_button_rect(_settings_sound_center(), toggle_r).has_point(pos):
				return "settings_sound"
			if _hud_button_rect(_settings_music_center(), toggle_r).has_point(pos):
				return "settings_music"
			if _hud_button_rect(_settings_auto_play_center(), toggle_r).has_point(pos):
				return "settings_auto_play"
			if _settings_close_rect().has_point(pos):
				return "settings_close"
			if not settings_panel.has_point(pos):
				return "settings_close"
			return ""
		UI.ABOUT:
			if about_license_open:
				if _about_license_close_rect().has_point(pos):
					return "about_license_close"
				if not _about_license_panel_rect().has_point(pos):
					return "about_license_close"
				return ""
			var about_panel: Rect2 = _about_panel_rect()
			if _about_license_rect().has_point(pos):
				return "about_license"
			if _about_close_rect().has_point(pos):
				return "about_close"
			if not about_panel.has_point(pos):
				return "about_close"
			return ""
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
			_draw_hud(true)
		UI.WON:
			if not demo_mode:
				_draw_win()
			_draw_hud(true)
		UI.DEADLOCK_LOSS, UI.DOOMED_LOSS:
			_draw_fail()
			_draw_hud(true)
		UI.CONFIRM_FORFEIT:
			_draw_confirm()
			if modal_hud_enabled:
				_draw_hud(true)
		UI.CONFIRM_VAULT:
			_draw_confirm_vault()
			if modal_hud_enabled:
				_draw_hud(true)
		UI.SETTINGS:
			_draw_settings()
			if modal_hud_enabled:
				_draw_hud(true)
		UI.ABOUT:
			_draw_about()
		UI.VAULTING:
			_draw_vaulting()


func _draw_menu() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	var c: Vector2 = _menu_play_center()
	var r: float = _menu_play_radius()
	_draw_box(Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0), Palette.PANEL, Palette.BORDER, int(r * 0.45), 3)
	_draw_play_icon(c + Vector2(r * 0.08, 0.0), r * 0.42, Palette.WHITE)
	var m: Dictionary = _metrics()
	_draw_icon_button(_hud_about_center(), float(m["hud_radius"]), "about", 1.0)
	_draw_icon_button(_menu_settings_center(), float(m["hud_radius"]), "settings", 1.0)


func _draw_hud(active: bool) -> void:
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	var alpha: float = 1.0 if active else 0.28
	_draw_vault_button(_hud_vault_center(), _hud_vault_radius(), alpha, true)
	_draw_icon_button(_hud_levels_center(), r, "levels", alpha)
	_draw_icon_button(_hud_restart_center(), r, "restart", alpha)
	_draw_icon_button(_hud_about_center(), r, "about", alpha)
	_draw_icon_button(_hud_settings_center(), r, "settings", alpha)


func _draw_fail() -> void:
	var panel: Rect2 = _fail_panel_rect()
	_draw_box(panel, Color(Palette.PANEL, 0.97), Palette.WHITE, 16, 3)
	var font: Font = Fonts.heading()
	if font != null:
		var text_size: int = int(clampf(panel.size.y * 0.115, float(Palette.BODY_FONT_SIZE), 34.0))
		var text_w: float = font.get_string_size(OUT_OF_MOVES_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size).x
		draw_string(font,
			Vector2(panel.get_center().x - text_w * 0.5, panel.position.y + panel.size.y * 0.34 + float(text_size) * 0.34),
			OUT_OF_MOVES_TEXT, HORIZONTAL_ALIGNMENT_LEFT, -1, text_size, Palette.WHITE)
	_draw_icon_button(_fail_restart_center(), _fail_restart_radius(), "restart", 1.0)


func _draw_confirm() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), true)
	var panel: Rect2 = _confirm_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 18, 3)
	var icon_center := Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.27)
	_draw_warning_icon(icon_center, min(panel.size.y * 0.12, panel.size.x * 0.07), Palette.WHITE)
	_draw_centered_panel_text("Leave level?", Rect2(panel.position.x + panel.size.x * 0.08, panel.position.y, panel.size.x * 0.84, panel.size.y), panel.position.y + panel.size.y * 0.50, Palette.BODY_FONT_SIZE)
	var layout: Dictionary = _panel_button_layout(panel)
	_draw_text_button(layout["left_rect"], "Cancel")
	_draw_text_button(layout["right_rect"], "Forfeit")


func _draw_confirm_vault() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.55), true)
	var panel: Rect2 = _confirm_vault_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 18, 3)
	var icon_center := Vector2(panel.get_center().x, panel.position.y + panel.size.y * 0.24)
	var icon_side: float = min(panel.size.y * 0.18, panel.size.x * 0.14)
	AssetArt.draw_fit(self, AssetArt.VAULT_DOOR, Rect2(icon_center - Vector2(icon_side, icon_side) * 0.5, Vector2(icon_side, icon_side)))
	var font: Font = Fonts.body()
	if font != null:
		var font_size: int = Palette.BODY_FONT_SIZE
		var text: String = VAULT_WARNING_TEXT
		draw_multiline_string(font,
			Vector2(panel.position.x + panel.size.x * 0.12, panel.position.y + panel.size.y * 0.46),
			text, HORIZONTAL_ALIGNMENT_CENTER, panel.size.x * 0.76, font_size, 2, Palette.WHITE)
	var layout: Dictionary = _panel_button_layout(panel)
	_draw_text_button(layout["left_rect"], "Cancel")
	_draw_text_button(layout["right_rect"], "Enter Vault")


func _draw_centered_panel_text(text: String, area: Rect2, y: float, font_size: int, heading: bool = true) -> void:
	var font: Font = Fonts.heading() if heading else Fonts.body()
	if font == null:
		return
	draw_string(font, Vector2(area.position.x, y),
		text, HORIZONTAL_ALIGNMENT_CENTER, area.size.x, font_size, Palette.WHITE)


func _draw_text_button(rect: Rect2, label: String) -> void:
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.98), Palette.BORDER, int(clampf(rect.size.y * 0.28, 10.0, 24.0)), 2)
	var font: Font = Fonts.heading()
	if font == null:
		return
	var font_size: int = Palette.BODY_FONT_SIZE
	var text_size: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(rect.get_center().x - text_size.x * 0.5, rect.get_center().y + text_size.y * 0.32),
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.WHITE)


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
	var body_font: Font = Fonts.body()
	var heading_font: Font = Fonts.heading()
	var text_color: Color = Palette.WHITE
	var cx: float = panel.get_center().x
	var total_score: int = int(bd.get("finalScore", placeholder_score))
	var assisted: bool = bool(bd.get("assisted", false))
	var hint_calls: int = int(bd.get("hintCalls", 0))
	# Assisted Frank badge (portrait + call count), top-left inside the panel.
	if assisted:
		var badge_h: float = min(panel.size.y * 0.085, panel.size.x * 0.10)
		var badge_w: float = badge_h * 0.75
		var badge_rect := Rect2(
			panel.position.x + panel.size.x * 0.07,
			panel.position.y + panel.size.y * 0.035,
			badge_w,
			badge_h
		)
		AssetArt.draw_fit(self, AssetArt.FRANK_PORTRAIT, badge_rect)
		if heading_font != null:
			var badge_text: String = "×" + str(max(1, hint_calls))
			var badge_font: int = Palette.BODY_FONT_SIZE
			draw_string(heading_font, Vector2(badge_rect.end.x + panel.size.x * 0.025, badge_rect.get_center().y + badge_font * 0.34),
				badge_text, HORIZONTAL_ALIGNMENT_LEFT, -1, badge_font, text_color)
	# Top row: final total (star icon + big number).
	var total_font: int = int(clampf(panel.size.y * 0.115, 26.0, 62.0))
	var star_r: float = min(panel.size.y * 0.070, panel.size.x * 0.080)
	var total_text: String = str(total_score)
	var total_w: float = 0.0
	if body_font != null:
		total_w = body_font.get_string_size(total_text, HORIZONTAL_ALIGNMENT_LEFT, -1, total_font).x
	var group_w: float = star_r * 2.0 + total_font * 0.35 + total_w
	var total_y: float = panel.position.y + panel.size.y * 0.165
	var star_x: float = cx - group_w * 0.5 + star_r
	_draw_star_icon(Vector2(star_x, total_y), star_r, Palette.GOLD)
	if body_font != null:
		draw_string(body_font, Vector2(star_x + star_r * 1.35, total_y + total_font * 0.35), total_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, total_font, text_color)
	# Word/number score breakdown rows (time penalty only; elapsed seconds omitted).
	var rows: Array = [
		{"label": "Target", "value": str(int(bd.get("baseScore", 0))), "negative": false},
		{"label": "Timer", "value": str(int(bd.get("timeLoss", 0))), "negative": true},
	]
	if assisted:
		rows.append({"label": "Frank", "value": str(int(bd.get("hintTotalPenalty", 0))), "negative": true})
	var row_font: int = Palette.BODY_FONT_SIZE
	var row_start: float = panel.position.y + panel.size.y * 0.305
	var row_step: float = panel.size.y * (0.078 if assisted else 0.092)
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		var row_y: float = row_start + row_step * float(i)
		if heading_font != null:
			draw_string(heading_font, Vector2(panel.position.x + panel.size.x * 0.18, row_y + row_font * 0.34), str(row["label"]),
				HORIZONTAL_ALIGNMENT_LEFT, -1, row_font, text_color)
		if body_font != null:
			var value_text: String = str(row["value"])
			if bool(row.get("negative", false)):
				value_text = "-" + value_text
			draw_string(body_font, Vector2(panel.position.x + panel.size.x * 0.47, row_y + row_font * 0.34), value_text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, row_font, text_color)
	if next_available:
		_draw_win_next_button(panel)


func _draw_win_next_button(panel: Rect2) -> void:
	var rect: Rect2 = _win_next_rect(panel)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.98), Palette.BORDER, int(clampf(rect.size.y * 0.28, 10.0, 24.0)), 2)
	var font: Font = Fonts.heading()
	if font == null:
		return
	var label: String = "Next level"
	var font_size: int = Palette.BODY_FONT_SIZE
	var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var glyph_r: float = clampf(rect.size.y * 0.22, 7.0, 14.0)
	var gap: float = font_size * 0.35
	var glyph_w: float = glyph_r * 1.65
	var total_w: float = ts.x + gap + glyph_w
	var start_x: float = rect.get_center().x - total_w * 0.5
	draw_string(font, Vector2(start_x, rect.get_center().y + ts.y * 0.32), label,
		HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.WHITE)
	var glyph_c := Vector2(start_x + ts.x + gap + glyph_w * 0.5, rect.get_center().y)
	_draw_next_icon(glyph_c, glyph_r, Palette.WHITE)


func _draw_breakdown_icon(c: Vector2, r: float, kind: String, color: Color) -> void:
	match kind:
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
			FrankArt.draw_bunny_face(self, c + Vector2(0.0, r * 0.30), r * 0.68, color)
		_:
			draw_circle(c, r * 0.55, color)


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
	var portrait_pad: float = scaled.size.y * 0.055
	var portrait_h: float = scaled.size.y - portrait_pad * 2.0
	var portrait_w: float = portrait_h * 0.75
	var portrait_rect := Rect2(
		scaled.position.x + portrait_pad * 1.8,
		scaled.position.y + portrait_pad,
		portrait_w,
		portrait_h
	)
	AssetArt.draw_fit(self, AssetArt.FRANK_PORTRAIT, portrait_rect)
	var font: Font = Fonts.body_italic()
	if font != null and frank_quip != "":
		var text_x: float = portrait_rect.end.x + portrait_pad * 1.6
		var text_w: float = scaled.end.x - text_x - portrait_pad * 1.6
		var font_size: int = Palette.BODY_FONT_SIZE
		draw_multiline_string(font, Vector2(text_x, scaled.get_center().y + float(font_size) * 0.34), frank_quip,
			HORIZONTAL_ALIGNMENT_CENTER, text_w, font_size, 2, Palette.WHITE)


func _draw_vaulting() -> void:
	# Suction rings converge on the on-board vault-door image (drawn by
	# BoardView and used as the suction target); no overlay vault icon.
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.14), true)
	var c: Vector2 = _vault_door_center()
	var r: float = _vault_door_radius()
	if vault_target_rect.size.x > 0.0 and vault_target_rect.size.y > 0.0:
		c = vault_target_rect.get_center()
		r = min(vault_target_rect.size.x, vault_target_rect.size.y) * 0.5
	for ring in range(3):
		var phase: float = fposmod(vault_progress * 1.6 + float(ring) / 3.0, 1.0)
		var rr: float = r * (1.12 + phase * 0.72)
		var alpha: float = (1.0 - phase) * 0.50
		draw_arc(c, rr, 0.0, TAU, 36, Color(Palette.WHITE, alpha), 2.5, true)


func _draw_vault_button(center: Vector2, radius: float, alpha: float, _available: bool) -> void:
	var effective_alpha: float = alpha
	var rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95 * effective_alpha), Color(Palette.BORDER, effective_alpha), int(radius * 0.40), 2)
	_draw_vault_icon(center, radius * 0.56, Color(Palette.WHITE, effective_alpha), 0.0)
	if vault_count > 0:
		var badge_c: Vector2 = center + Vector2(radius * 0.70, -radius * 0.70)
		var badge_r: float = max(9.0, radius * 0.42)
		draw_circle(badge_c, badge_r, Palette.WHITE)
		var font: Font = Fonts.heading()
		if font != null:
			var font_size: int = int(max(12.0, badge_r * 1.25))
			var text: String = str(vault_count)
			var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			draw_string(font, badge_c + Vector2(-text_size.x * 0.5, text_size.y * 0.32), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.BACKGROUND)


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
	var body: int = Palette.BODY_FONT_SIZE
	_draw_centered_panel_text("Theme", _settings_theme_label_area(), _settings_theme_label_y(), body)
	for i in range(THEME_CHOICES.size()):
		var theme_id: String = THEME_CHOICES[i]
		_draw_theme_button(_settings_theme_button_rect(i), str(THEME_LABELS.get(theme_id, theme_id)), theme_id == settings_theme)
	var tr: float = _settings_toggle_radius()
	_draw_toggle_button(_settings_sound_center(), tr, "sound", settings_sound)
	_draw_toggle_button(_settings_music_center(), tr, "music", settings_music)
	_draw_toggle_button(_settings_auto_play_center(), tr, "auto", settings_auto_play)
	var label_y: float = _settings_sound_center().y + tr + 30.0
	_draw_centered_panel_text("Sound", Rect2(panel.position.x + panel.size.x * 0.04, panel.position.y, panel.size.x * 0.36, panel.size.y), label_y, body)
	_draw_centered_panel_text("Music", Rect2(panel.position.x + panel.size.x * 0.32, panel.position.y, panel.size.x * 0.36, panel.size.y), label_y, body)
	_draw_centered_panel_text("Auto Play", Rect2(panel.position.x + panel.size.x * 0.60, panel.position.y, panel.size.x * 0.36, panel.size.y), label_y, body)
	_draw_centered_panel_text("on Idle", Rect2(panel.position.x + panel.size.x * 0.60, panel.position.y, panel.size.x * 0.36, panel.size.y), label_y + float(body) * 1.18, body)
	_draw_text_button(_settings_close_rect(), "Close")


func _draw_theme_button(rect: Rect2, label: String, selected: bool) -> void:
	var fill: Color = Color(Palette.ACCENT, 0.22) if selected else Color(Palette.PANEL, 0.72)
	var border: Color = Palette.ACCENT if selected else Palette.BORDER
	_draw_box(rect, fill, border, int(clampf(rect.size.y * 0.30, 10.0, 20.0)), 3 if selected else 2)
	var font: Font = Fonts.heading()
	if font == null:
		return
	var font_size: int = Fonts.fit_size(font, label, Palette.BODY_FONT_SIZE, rect.size.x - 14.0, 14)
	var ts: Vector2 = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	draw_string(font, Vector2(rect.get_center().x - ts.x * 0.5, rect.get_center().y + ts.y * 0.32),
		label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.WHITE)


func _draw_about() -> void:
	if about_license_open:
		_draw_about_license()
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.60), true)
	var panel: Rect2 = _about_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 20, 3)
	var title_area := Rect2(panel.position.x, panel.position.y, panel.size.x, panel.size.y)
	var content_w: float = panel.size.x * 0.60
	var portrait_h: float = content_w * (4.0 / 3.0)
	var godot_h: float = content_w * 0.50
	var title_font: int = 34
	var title_h: float = float(title_font) * 1.15
	var body_h: float = float(Palette.BODY_FONT_SIZE) * 1.15
	var total_h: float = portrait_h + 10.0 + title_h + body_h + body_h + 8.0 + godot_h
	var button_half_h: float = clampf(min(panel.size.x, panel.size.y) * 0.075, 20.0, 32.0)
	var area_top: float = panel.position.y + panel.size.y * 0.035
	var area_bottom: float = panel.position.y + panel.size.y * 0.90 - button_half_h - panel.size.y * 0.02
	var cursor_y: float = area_top + maxf(0.0, (area_bottom - area_top - total_h) * 0.5)
	var portrait_rect := Rect2(panel.get_center().x - content_w * 0.5, cursor_y, content_w, portrait_h)
	AssetArt.draw_fit(self, AssetArt.FRANK_PORTRAIT, portrait_rect)
	cursor_y += portrait_h + 10.0
	_draw_centered_panel_text("Operator", title_area, cursor_y + title_h * 0.78, title_font)
	cursor_y += title_h + body_h
	_draw_centered_panel_text("Made with Godot", title_area, cursor_y + body_h * 0.78, Palette.BODY_FONT_SIZE, false)
	cursor_y += body_h + 8.0
	var godot_rect := Rect2(panel.get_center().x - godot_h * 0.5, cursor_y, godot_h, godot_h)
	AssetArt.draw_fit(self, AssetArt.GODOT_ICON, godot_rect)
	_draw_text_button(_about_license_rect(), "Licenses")
	_draw_text_button(_about_close_rect(), "Close")


func _draw_about_license() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.72), true)
	var panel: Rect2 = _about_license_panel_rect()
	_draw_box(panel, Palette.PANEL, Palette.WHITE, 20, 3)
	var heading_font: Font = Fonts.heading()
	var body_font: Font = Fonts.body()
	if heading_font != null:
		var title_size: int = Palette.BODY_FONT_SIZE
		var title_w: float = heading_font.get_string_size(LICENSES_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
		draw_string(heading_font, Vector2(panel.get_center().x - title_w * 0.5, panel.position.y + clampf(panel.size.y * 0.065, 32.0, 52.0)),
			LICENSES_TITLE, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, Palette.WHITE)
	var scroll_rect: Rect2 = _about_license_scroll_rect()
	var line_step: float = float(Palette.BODY_FONT_SIZE) * 1.35
	if body_font != null:
		var lines: Array[String] = _license_wrapped_lines(scroll_rect.size.x - 16.0, Palette.BODY_FONT_SIZE)
		var content_h: float = float(lines.size()) * line_step
		var max_scroll: float = maxf(0.0, content_h - scroll_rect.size.y)
		_about_license_scroll = clampf(_about_license_scroll, 0.0, max_scroll)
		for i in range(lines.size()):
			var y: float = scroll_rect.position.y - _about_license_scroll + float(i) * line_step
			if y < scroll_rect.position.y - 0.01 or y + line_step > scroll_rect.end.y + 0.01:
				continue
			draw_string(body_font, Vector2(scroll_rect.position.x, y + float(Palette.BODY_FONT_SIZE) * 0.82),
				lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, Palette.BODY_FONT_SIZE, Palette.WHITE)
		if max_scroll > 0.5:
			var track := Rect2(scroll_rect.end.x - 3.0, scroll_rect.position.y, 3.0, scroll_rect.size.y)
			draw_rect(track, Color(Palette.BORDER, 0.55), true)
			var thumb_h: float = maxf(28.0, scroll_rect.size.y * scroll_rect.size.y / maxf(scroll_rect.size.y, content_h))
			var thumb_y: float = scroll_rect.position.y + (scroll_rect.size.y - thumb_h) * (_about_license_scroll / max_scroll)
			draw_rect(Rect2(scroll_rect.end.x - 5.0, thumb_y, 7.0, thumb_h), Color(Palette.NEUTRAL_MID, 0.85), true)
	_draw_text_button(_about_license_close_rect(), "Close")


func _draw_toggle_button(center: Vector2, radius: float, icon_name: String, active: bool) -> void:
	var rect: Rect2 = Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	var fill: Color = Color(Palette.PANEL_LIGHT, 0.95) if active else Color(Palette.PANEL, 0.85)
	var border: Color = Palette.WHITE if active else Palette.BORDER
	_draw_box(rect, fill, border, int(radius * 0.42), 2)
	var color: Color = Palette.WHITE if active else Color(Palette.WHITE, 0.55)
	if icon_name == "sound":
		_draw_speaker_icon(center, radius * 0.50, color)
	elif icon_name == "auto":
		var font: Font = Fonts.heading()
		if font != null:
			var text: String = "ON" if active else "OFF"
			var font_size: int = Palette.BODY_FONT_SIZE
			var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			draw_string(font, center + Vector2(-ts.x * 0.5, font_size * 0.34), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		return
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
		"about":
			_draw_about_icon(center, radius * 0.48, color)
		"levels":
			_draw_levels_icon(center, radius * 0.48, color)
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


func _draw_levels_icon(c: Vector2, r: float, color: Color) -> void:
	# 2x2 level/card grid icon.
	var s: float = r * 0.52
	var off: float = r * 0.56
	for ix in range(-1, 2, 2):
		for iy in range(-1, 2, 2):
			var cc: Vector2 = c + Vector2(float(ix) * off, float(iy) * off)
			draw_rect(Rect2(cc - Vector2(s, s) * 0.5, Vector2(s, s)), color, true)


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


func _draw_about_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.18)
	draw_arc(c, r * 0.82, 0.0, TAU, 28, color, w, true)
	draw_circle(c + Vector2(0.0, -r * 0.34), max(1.8, r * 0.13), color)
	draw_line(c + Vector2(0.0, -r * 0.06), c + Vector2(0.0, r * 0.48), color, max(2.4, r * 0.20), true)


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



