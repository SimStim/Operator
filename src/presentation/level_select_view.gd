extends Control
## Icon/number-only level select and Vault screen (Milestone 4).
## No prose: cards show level number, tier pips, solved check, lock state and
## best-score number; Vault screen lists vaulted levels; bank-vault-door icon
## carries skip/archive meaning. App-layer progression only.

const Palette = preload("res://src/themes/default_palette.gd")
const OverlayView = preload("res://src/presentation/overlay_view.gd")
const UI = preload("res://src/presentation/ui_state.gd")

const AUTO_PLAY_IDLE_SECONDS: float = 5.0

signal level_selected(level_id: String)
signal vault_requested
signal back_requested
signal idle_timeout

var catalog: RefCounted = null
var progression: RefCounted = null
var save_store: RefCounted = null
var vault_mode: bool = false
var settings_open: bool = false
var settings_overlay: Control = null
var idle_timeout_seconds: float = AUTO_PLAY_IDLE_SECONDS
var scroll_offset: float = 0.0
var _idle_elapsed: float = 0.0
var _entries: Array = []
var _pointer_down: bool = false
var _pointer_dragged: bool = false
var _pointer_start: Vector2 = Vector2.ZERO
var _pointer_scroll_start: float = 0.0
var _android_back_guard_until_ms: int = 0
var _app_paused: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	set_process(true)
	settings_overlay = OverlayView.new()
	settings_overlay.modal_hud_enabled = false
	add_child(settings_overlay)
	settings_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	settings_overlay.visible = false
	settings_overlay.set_mode(UI.SETTINGS)


func bind(p_catalog: RefCounted, p_progression: RefCounted, p_vault_mode: bool = false, p_save_store: RefCounted = null) -> void:
	catalog = p_catalog
	progression = p_progression
	save_store = p_save_store
	vault_mode = p_vault_mode
	settings_open = false
	if settings_overlay != null:
		settings_overlay.visible = false
	_idle_elapsed = 0.0
	_sync_settings_overlay()
	refresh_entries()


func _reset_idle() -> void:
	_idle_elapsed = 0.0


func _process(delta: float) -> void:
	if vault_mode or settings_open or _app_paused:
		_idle_elapsed = 0.0
		return
	if save_store != null and not bool(save_store.get_settings().get("autoPlay", true)):
		_idle_elapsed = 0.0
		return
	if idle_timeout_seconds <= 0.0:
		return
	_idle_elapsed += maxf(delta, 0.0)
	if _idle_elapsed >= idle_timeout_seconds:
		_idle_elapsed = 0.0
		idle_timeout.emit()


func _sync_settings_overlay() -> void:
	if settings_overlay == null:
		return
	var s: Dictionary = save_store.get_settings() if save_store != null else {}
	settings_overlay.set_settings(
		bool(s.get("sound", true)),
		bool(s.get("music", true)),
		bool(s.get("autoPlay", true))
	)
	settings_overlay.set_mode(UI.SETTINGS)
	settings_overlay.queue_redraw()


func _open_settings() -> void:
	settings_open = true
	_reset_idle()
	if settings_overlay != null:
		_sync_settings_overlay()
		settings_overlay.visible = true
		settings_overlay.queue_redraw()
	queue_redraw()


func _close_settings() -> void:
	settings_open = false
	_reset_idle()
	if settings_overlay != null:
		settings_overlay.visible = false
		settings_overlay.set_mode(UI.SETTINGS)
	queue_redraw()


func _show_about_overlay() -> void:
	if settings_overlay == null:
		return
	settings_overlay.set_mode(UI.ABOUT)
	settings_overlay.queue_redraw()


func _show_settings_overlay() -> void:
	if settings_overlay == null:
		return
	_sync_settings_overlay()
	settings_overlay.visible = true
	settings_overlay.queue_redraw()


func _toggle_setting(key: String) -> void:
	if not settings_open or save_store == null:
		return
	var current: Dictionary = save_store.get_settings()
	save_store.set_setting(key, not bool(current.get(key, true)))
	_reset_idle()
	_sync_settings_overlay()
	queue_redraw()


func refresh_entries() -> void:
	_entries = []
	if progression != null:
		if vault_mode:
			_entries = progression.vault_entries()
		else:
			_entries = progression.main_path_entries()
	scroll_offset = clampf(scroll_offset, 0.0, max_scroll())
	queue_redraw()


func max_scroll() -> float:
	var m: Dictionary = _metrics()
	var rows: int = int(ceil(float(_entries.size()) / 3.0))
	if rows <= 0:
		return 0.0
	var gap: float = float(m["gap"])
	var content_h: float = float(rows) * float(m["card_h"]) + float(max(0, rows - 1)) * gap
	var view_top: float = float(m["grid_y"])
	var view_h: float = max(1.0, size.y - view_top - float(m["margin"]) * 0.4)
	return max(0.0, content_h - view_h)


func set_scroll_offset(value: float) -> void:
	scroll_offset = clampf(value, 0.0, max_scroll())
	queue_redraw()


func card_count() -> int:
	return _entries.size()


func display_entry(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size():
		return {}
	return _entries[index]


func _metrics() -> Dictionary:
	var w: float = max(1.0, size.x)
	var h: float = max(1.0, size.y)
	var margin: float = clampf(w * 0.032, 10.0, 26.0)
	var gap: float = clampf(h * 0.011, 8.0, 16.0)
	var top_bar: float = clampf(h * 0.065, 40.0, 78.0)
	var hud_radius: float = clampf(w * 0.048, 18.0, 30.0)
	var avail_h: float = h - top_bar - margin * 1.5
	var card_h: float = clampf((avail_h - gap * 6.0) / 7.0, 96.0, 175.0)
	var card_w: float = (w - margin * 2.0 - gap * 2.0) / 3.0
	return {
		"w": w, "h": h, "margin": margin, "gap": gap,
		"top_bar": top_bar, "hud_radius": hud_radius,
		"card_w": card_w, "card_h": card_h,
		"grid_x": margin, "grid_y": top_bar + margin * 0.55,
	}


func _header_center_y() -> float:
	var m: Dictionary = _metrics()
	return float(m["top_bar"]) * 0.5


func _header_vault_center() -> Vector2:
	## Persistent top-left Vault button (same position in every view).
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["margin"]) + r, _header_center_y())


func _header_vault_radius() -> float:
	var m: Dictionary = _metrics()
	return float(m["hud_radius"])


func _header_levels_center() -> Vector2:
	## Persistent Choose Level button next to the top-left Vault.
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["margin"]) + r * 3.0 + float(m["gap"]) * 0.5, _header_center_y())


func _header_settings_center() -> Vector2:
	## Persistent top-right Settings button (same position in every view).
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["w"]) - float(m["margin"]) - r, _header_center_y())


func card_rect_for_index(index: int) -> Rect2:
	var m: Dictionary = _metrics()
	var cols: int = 3
	var gap: float = float(m["gap"])
	var col: int = index % cols
	var row: int = index / cols
	var x: float = float(m["grid_x"]) + float(col) * (float(m["card_w"]) + gap)
	var y: float = float(m["grid_y"]) + float(row) * (float(m["card_h"]) + gap) - scroll_offset
	return Rect2(x, y, float(m["card_w"]), float(m["card_h"]))


func _card_index_at(pos: Vector2) -> int:
	var m: Dictionary = _metrics()
	var view_top: float = float(m["grid_y"]) - 2.0
	if pos.y < view_top:
		return -1
	for i in range(_entries.size()):
		if card_rect_for_index(i).has_point(pos):
			return i
	return -1


func button_at(pos: Vector2) -> String:
	if settings_open and settings_overlay != null:
		return settings_overlay.button_at(pos)
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	if _hud_square_rect(_header_settings_center(), r * 1.15).has_point(pos):
		return "settings"
	var vr: float = _header_vault_radius()
	if _hud_square_rect(_header_vault_center(), vr * 1.15).has_point(pos):
		return "vault"
	if _hud_square_rect(_header_levels_center(), r * 1.15).has_point(pos):
		return "levels"
	var idx: int = _card_index_at(pos)
	if idx >= 0:
		return "level:" + str(_entries[idx]["id"])
	return ""


func _hud_square_rect(center: Vector2, half: float) -> Rect2:
	return Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)


func _begin_scroll_press(pos: Vector2) -> void:
	_reset_idle()
	_pointer_down = true
	_pointer_dragged = false
	_pointer_start = pos
	_pointer_scroll_start = scroll_offset


func _update_scroll_drag(pos: Vector2) -> void:
	if not _pointer_down:
		return
	if absf(pos.y - _pointer_start.y) > 10.0:
		_pointer_dragged = true
	if _pointer_dragged and max_scroll() > 0.0:
		set_scroll_offset(_pointer_scroll_start + (_pointer_start.y - pos.y))


func _end_scroll_press(pos: Vector2) -> void:
	if not _pointer_down:
		return
	var was_drag: bool = _pointer_dragged
	_pointer_down = false
	_pointer_dragged = false
	if not was_drag:
		_handle_pointer(pos)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# Godot/Android can deliver the back request more than once per press.
		if OS.get_name() == "Android":
			var now_ms: int = Time.get_ticks_msec()
			if now_ms < _android_back_guard_until_ms:
				return
			_android_back_guard_until_ms = now_ms + 180
		if settings_open:
			if settings_overlay != null and settings_overlay.mode == UI.ABOUT:
				_show_settings_overlay()
			else:
				_close_settings()
		elif vault_mode:
			back_requested.emit()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		_app_paused = true
		_reset_idle()
	elif what == NOTIFICATION_APPLICATION_RESUMED:
		_app_paused = false
		_reset_idle()


func _input(event: InputEvent) -> void:
	_reset_idle()
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if settings_open:
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_handle_pointer(mb.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			set_scroll_offset(scroll_offset - float(_metrics()["card_h"]) * 0.85)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			set_scroll_offset(scroll_offset + float(_metrics()["card_h"]) * 0.85)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_begin_scroll_press(mb.position)
			else:
				_end_scroll_press(mb.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if not settings_open and _pointer_down and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_update_scroll_drag(mm.position)
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if settings_open:
			if st.pressed:
				_handle_pointer(st.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if st.pressed:
			_begin_scroll_press(st.position)
		else:
			_end_scroll_press(st.position)
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if not settings_open:
			_update_scroll_drag(sd.position)
	elif event is InputEventKey:
		# Android back arrives as NOTIFICATION_WM_GO_BACK_REQUEST; avoid
		# handling it a second time as a desktop Escape key.
		if OS.get_name() == "Android":
			return
		var key: InputEventKey = event
		if key.pressed and not key.echo and (key.keycode == KEY_ESCAPE or key.is_action_pressed("ui_cancel")):
			if settings_open:
				if settings_overlay != null and settings_overlay.mode == UI.ABOUT:
					_show_settings_overlay()
				else:
					_close_settings()
			elif vault_mode:
				back_requested.emit()
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()


func _handle_pointer(pos: Vector2) -> void:
	_reset_idle()
	if settings_open and settings_overlay != null:
		var sbtn: String = settings_overlay.button_at(pos)
		match sbtn:
			"settings_sound":
				_toggle_setting("sound")
			"settings_music":
				_toggle_setting("music")
			"settings_auto_play":
				_toggle_setting("autoPlay")
			"settings_about":
				_show_about_overlay()
			"about_close":
				_show_settings_overlay()
			"settings_close":
				_close_settings()
		return
	var button: String = button_at(pos)
	if button == "settings":
		_open_settings()
		return
	if button == "levels":
		if vault_mode:
			back_requested.emit()
		else:
			set_scroll_offset(0.0)
		return
	if button == "vault":
		if vault_mode:
			refresh_entries()
			set_scroll_offset(0.0)
		else:
			vault_requested.emit()
		return
	var idx: int = _card_index_at(pos)
	if idx < 0:
		return
	var entry: Dictionary = _entries[idx]
	var lid: String = str(entry["id"])
	if vault_mode or (progression != null and progression.is_unlocked(lid)):
		level_selected.emit(lid)


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var m: Dictionary = _metrics()
	for i in range(_entries.size()):
		var card_rect: Rect2 = card_rect_for_index(i)
		if card_rect.end.y < float(m["grid_y"]) - 2.0 or card_rect.position.y > size.y + 2.0:
			continue
		_draw_card(i)
	# Header drawn above scrolled cards.
	var header_rect := Rect2(0.0, 0.0, size.x, float(m["grid_y"]) - float(m["gap"]) * 0.3)
	draw_rect(header_rect, Palette.BACKGROUND, true)
	var count: int = progression.vault_count() if progression != null else 0
	_draw_vault_button(_header_vault_center(), _header_vault_radius(), count)
	_draw_levels_button(_header_levels_center(), float(m["hud_radius"]))
	_draw_settings_button(_header_settings_center(), float(m["hud_radius"]))
	if _entries.is_empty():
		_draw_empty_state()
	_draw_scrollbar(m)


func _draw_scrollbar(m: Dictionary) -> void:
	var total: float = max_scroll()
	if total <= 0.5:
		return
	var view_top: float = float(m["grid_y"])
	var view_h: float = max(1.0, size.y - view_top - float(m["margin"]) * 0.4)
	var rows: int = int(ceil(float(_entries.size()) / 3.0))
	var content_h: float = float(rows) * float(m["card_h"]) + float(max(0, rows - 1)) * float(m["gap"])
	var track := Rect2(size.x - 7.0, view_top, 3.0, view_h)
	draw_rect(track, Color(Palette.BORDER, 0.45), true)
	var thumb_h: float = max(30.0, view_h * view_h / max(view_h, content_h))
	var thumb_y: float = view_top + (view_h - thumb_h) * (scroll_offset / total)
	draw_rect(Rect2(size.x - 8.0, thumb_y, 5.0, thumb_h), Color(Palette.NEUTRAL_MID, 0.75), true)


func _draw_levels_button(center: Vector2, radius: float) -> void:
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95), Palette.BORDER, int(radius * 0.45), 2)
	var r: float = radius * 0.48
	var s: float = r * 0.52
	var off: float = r * 0.56
	for ix in range(-1, 2, 2):
		for iy in range(-1, 2, 2):
			var cc: Vector2 = center + Vector2(float(ix) * off, float(iy) * off)
			draw_rect(Rect2(cc - Vector2(s, s) * 0.5, Vector2(s, s)), Palette.WHITE, true)


func _draw_settings_button(center: Vector2, radius: float) -> void:
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95), Palette.BORDER, int(radius * 0.45), 2)
	var color: Color = Palette.WHITE
	var r: float = radius * 0.48
	var w: float = max(2.2, r * 0.18)
	draw_arc(center, r * 0.44, 0.0, TAU, 20, color, w, true)
	draw_circle(center, r * 0.16, color)
	for i in range(8):
		var ang: float = TAU * float(i) / 8.0
		var d := Vector2(cos(ang), sin(ang))
		var perp := Vector2(-d.y, d.x)
		var inner: Vector2 = center + d * r * 0.54
		var outer: Vector2 = center + d * r * 0.86
		draw_line(inner, outer, color, max(2.0, r * 0.22), true)
		draw_line(outer - perp * w * 0.2, outer + perp * w * 0.2, color, max(2.0, r * 0.22), true)


func _draw_vault_button(center: Vector2, radius: float, count: int) -> void:
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95), Palette.BORDER, int(radius * 0.4), 2)
	_draw_vault_emblem(center, radius * 0.56, 1.0)
	if count > 0:
		var badge_c: Vector2 = center + Vector2(radius * 0.70, -radius * 0.70)
		var badge_r: float = max(9.0, radius * 0.42)
		draw_circle(badge_c, badge_r, Palette.WHITE)
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var font_size: int = int(max(12.0, badge_r * 1.25))
			var text: String = str(count)
			var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			draw_string(font, badge_c + Vector2(-text_size.x * 0.5, text_size.y * 0.32), text,
				HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.BACKGROUND)


func _draw_vault_emblem(c: Vector2, r: float, alpha: float) -> void:
	var color: Color = Color(Palette.WHITE, alpha)
	var frame_w: float = max(2.0, r * 0.14)
	_draw_box(Rect2(c - Vector2(r * 0.92, r * 0.92), Vector2(r * 1.84, r * 1.84)),
		Color.TRANSPARENT, color, int(max(4.0, r * 0.24)), int(ceil(frame_w)))
	var door_r: float = r * 0.66
	draw_arc(c, door_r, 0.0, TAU, 32, color, max(2.0, r * 0.11), true)
	for i in range(6):
		var ang: float = TAU * float(i) / 6.0
		var d := Vector2(cos(ang), sin(ang))
		draw_line(c + d * r * 0.22, c + d * door_r * 0.86, color, max(1.8, r * 0.075), true)
	draw_circle(c, r * 0.17, color)
	for k in range(4):
		var corner := c + Vector2(-1.0 if k % 2 == 0 else 1.0, -1.0 if k < 2 else 1.0) * r * 0.78
		draw_circle(corner, max(1.2, r * 0.055), color)


func _draw_card(display_index: int) -> void:
	var entry: Dictionary = _entries[display_index]
	var lid: String = str(entry["id"])
	var rec: Dictionary = progression.record_for(lid) if progression != null else {}
	var unlocked: bool = vault_mode or (progression != null and progression.is_unlocked(lid))
	var solved: bool = bool(rec.get("solved", false))
	var best: int = progression.best_score(lid) if progression != null else 0
	var rect: Rect2 = card_rect_for_index(display_index)
	var alpha: float = 1.0 if unlocked else 0.42
	var fill: Color = Palette.PANEL_LIGHT if unlocked else Palette.PANEL
	var border: Color = Palette.WHITE if solved else Color(Palette.BORDER, alpha)
	_draw_box(rect, Color(fill, 0.96), border, 16, 3 if solved else 2)
	var font: Font = ThemeDB.fallback_font
	var level_number: int = int(entry.get("index", display_index)) + 1
	var content_color: Color = Color(Palette.WHITE, alpha if not solved else 1.0)
	var big_font: int = int(clampf(min(rect.size.x, rect.size.y) * 0.36, 22.0, 58.0))
	if font != null:
		var text: String = str(level_number)
		var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_font)
		draw_string(font, Vector2(rect.get_center().x - ts.x * 0.5, rect.position.y + rect.size.y * 0.55), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, big_font, content_color)
	# Tier pips at top-left (1 tutorial .. 4 hard .. 5 expert).
	var pips: int = _tier_rank(str(entry.get("tier", "")))
	var pip_r: float = clampf(min(rect.size.x, rect.size.y) * 0.032, 2.6, 5.5)
	for i in range(pips):
		var pc := Vector2(rect.position.x + 16.0 + float(i) * pip_r * 2.7, rect.position.y + 16.0)
		draw_circle(pc, pip_r, Color(Palette.WHITE, alpha * 0.85))
	if solved:
		_draw_check_icon(Vector2(rect.end.x - 22.0, rect.position.y + 22.0), clampf(min(rect.size.x, rect.size.y) * 0.075, 7.0, 14.0), Palette.WHITE)
	elif not unlocked:
		_draw_lock_icon(Vector2(rect.end.x - 22.0, rect.position.y + 22.0), clampf(min(rect.size.x, rect.size.y) * 0.075, 7.0, 14.0), Color(Palette.WHITE, alpha))
	if vault_mode and not solved:
		_draw_vault_emblem(Vector2(rect.end.x - 23.0, rect.position.y + 22.0), clampf(min(rect.size.x, rect.size.y) * 0.085, 8.0, 15.0), alpha * 0.85)
	if best > 0:
		var star_c := Vector2(rect.position.x + 22.0, rect.end.y - 22.0)
		var star_r: float = clampf(min(rect.size.x, rect.size.y) * 0.062, 6.0, 11.0)
		_draw_star_icon(star_c, star_r, Color("#f1c84b"))
		if font != null:
			var small_font: int = int(clampf(min(rect.size.x, rect.size.y) * 0.135, 12.0, 24.0))
			draw_string(font, Vector2(star_c.x + star_r * 1.7, star_c.y + small_font * 0.34), str(best),
				HORIZONTAL_ALIGNMENT_LEFT, -1, small_font, content_color)


func _draw_empty_state() -> void:
	var c: Vector2 = size * 0.5 + Vector2(0.0, float(_metrics()["top_bar"]) * 0.4)
	var r: float = clampf(min(size.x, size.y) * 0.16, 60.0, 130.0)
	_draw_vault_emblem(c, r, 0.35)
	if vault_mode:
		_draw_check_icon(c + Vector2(r * 1.15, r * 0.85), r * 0.28, Color(Palette.WHITE, 0.35))


func _tier_rank(tier: String) -> int:
	match tier:
		"tutorial":
			return 1
		"easy":
			return 2
		"medium":
			return 3
		"hard":
			return 4
		"expert":
			return 5
	return 1


func _draw_check_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.2, r * 0.28)
	draw_polyline(PackedVector2Array([
		c + Vector2(-r * 0.72, 0.0),
		c + Vector2(-r * 0.16, r * 0.58),
		c + Vector2(r * 0.78, -r * 0.62),
	]), color, w, true)


func _draw_lock_icon(c: Vector2, r: float, color: Color) -> void:
	var w: float = max(2.0, r * 0.22)
	var body := Rect2(c + Vector2(-r * 0.66, -r * 0.08), Vector2(r * 1.32, r * 0.96))
	draw_rect(body, color, true)
	draw_arc(c + Vector2(0.0, -r * 0.10), r * 0.42, PI, TAU, 16, color, w, true)


func _draw_star_icon(c: Vector2, r: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in range(10):
		var angle: float = -PI * 0.5 + TAU * float(i) / 10.0
		var rad: float = r * (1.0 if i % 2 == 0 else 0.46)
		pts.append(c + Vector2(cos(angle), sin(angle)) * rad)
	draw_colored_polygon(pts, color)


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
