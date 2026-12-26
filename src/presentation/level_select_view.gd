extends Control
## Icon/number-only level select and Vault screen (Milestone 4).
## No prose: cards show level number, tier pips, solved check, lock state and
## best-score number; Vault screen lists vaulted levels; bank-vault-door icon
## carries skip/archive meaning. App-layer progression only.

const Palette = preload("res://src/themes/default_palette.gd")
const Fonts = preload("res://src/themes/fonts.gd")
const OverlayView = preload("res://src/presentation/overlay_view.gd")
const UI = preload("res://src/presentation/ui_state.gd")

const AUTO_PLAY_IDLE_SECONDS: float = 15.0
const TIERS: Array[String] = ["common", "uncommon", "rare", "epic", "legendary"]
const GRID_COLS: int = 3

signal level_selected(level_id: String)
signal vault_requested
signal back_requested
signal idle_timeout

var catalog: RefCounted = null
var progression: RefCounted = null
var save_store: RefCounted = null
var vault_mode: bool = false
var settings_open: bool = false
var _about_returns_to_settings: bool = false
var settings_overlay: Control = null
var idle_timeout_seconds: float = AUTO_PLAY_IDLE_SECONDS
var selected_tier: String = "common"
var page_index: int = 0
var _idle_elapsed: float = 0.0
var _entries: Array = []
var _pointer_down: bool = false
var _pointer_dragged: bool = false
var _pointer_start: Vector2 = Vector2.ZERO
var _license_drag_last_y: float = 0.0
var _android_back_guard_until_ms: int = 0
var _app_paused: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(_on_resized)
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
	if save_store != null:
		Palette.apply_settings(save_store.get_settings())
	vault_mode = p_vault_mode
	settings_open = false
	_about_returns_to_settings = false
	if settings_overlay != null:
		settings_overlay.visible = false
	_idle_elapsed = 0.0
	selected_tier = ""
	page_index = 0
	_sync_settings_overlay()
	refresh_entries()


func _reset_idle() -> void:
	_idle_elapsed = 0.0


func _process(delta: float) -> void:
	if _app_paused:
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
		bool(s.get("autoPlay", true)),
		str(s.get("theme", "system"))
	)
	settings_overlay.set_mode(UI.SETTINGS)
	settings_overlay.queue_redraw()


func _open_settings() -> void:
	settings_open = true
	_about_returns_to_settings = false
	_reset_idle()
	if settings_overlay != null:
		_sync_settings_overlay()
		settings_overlay.visible = true
		settings_overlay.queue_redraw()
	queue_redraw()


func _close_settings() -> void:
	settings_open = false
	_about_returns_to_settings = false
	_reset_idle()
	if settings_overlay != null:
		settings_overlay.visible = false
		settings_overlay.set_mode(UI.SETTINGS)
	queue_redraw()


func _open_about_direct() -> void:
	settings_open = true
	_about_returns_to_settings = false
	_reset_idle()
	if settings_overlay != null:
		settings_overlay.set_mode(UI.ABOUT)
		settings_overlay.visible = true
		settings_overlay.queue_redraw()
	queue_redraw()


func _show_about_overlay() -> void:
	if settings_overlay == null:
		return
	_about_returns_to_settings = true
	settings_overlay.set_mode(UI.ABOUT)
	settings_overlay.queue_redraw()


func _show_settings_overlay() -> void:
	if settings_overlay == null:
		return
	_about_returns_to_settings = false
	_sync_settings_overlay()
	settings_overlay.visible = true
	settings_overlay.queue_redraw()


func _close_about_overlay() -> void:
	if _about_returns_to_settings:
		_show_settings_overlay()
	else:
		_close_settings()


func _toggle_setting(key: String) -> void:
	if not settings_open or save_store == null:
		return
	var current: Dictionary = save_store.get_settings()
	save_store.set_setting(key, not bool(current.get(key, true)))
	_reset_idle()
	_sync_settings_overlay()
	queue_redraw()


func _set_theme_setting(theme_id: String) -> void:
	if not settings_open or save_store == null:
		return
	if not Palette.THEME_MODES.has(theme_id):
		return
	if not save_store.set_setting("theme", theme_id):
		return
	_reset_idle()
	_sync_settings_overlay()
	Palette.apply_settings(save_store.get_settings())
	if is_inside_tree():
		Palette.redraw_tree(get_tree().root)
	queue_redraw()


func refresh_entries() -> void:
	_entries = []
	if progression != null:
		if vault_mode:
			_entries = progression.vault_entries()
		else:
			_entries = progression.main_path_entries()
	if not TIERS.has(selected_tier):
		selected_tier = _first_non_empty_tier()
	page_index = 0
	_clamp_page()
	queue_redraw()


func max_scroll() -> float:
	return 0.0


func set_scroll_offset(_value: float) -> void:
	pass


func card_count() -> int:
	return _entries.size()


func display_entry(index: int) -> Dictionary:
	if index < 0 or index >= _entries.size():
		return {}
	return _entries[index]


func _first_non_empty_tier() -> String:
	for tier_name in TIERS:
		if _entries_for_tier(tier_name).size() > 0:
			return tier_name
	return "common"


func _entries_for_tier(tier_name: String) -> Array:
	var out: Array = []
	for entry in _entries:
		if str(entry.get("tier", "")) == tier_name:
			out.append(entry)
	return out


func tier_entry_count() -> int:
	return _entries_for_tier(selected_tier).size()


func page_size() -> int:
	var m: Dictionary = _metrics()
	var card_h: float = float(m["card_h"])
	var gap: float = float(m["gap"])
	var grid_h: float = float(m["grid_h"])
	var rows: int = max(1, int(floor((grid_h + gap) / (card_h + gap))))
	return GRID_COLS * rows


func page_count() -> int:
	var count: int = tier_entry_count()
	var size_per_page: int = max(1, page_size())
	return max(1, int(ceil(float(count) / float(size_per_page))))


func current_page_entries() -> Array:
	var all_in_tier: Array = _entries_for_tier(selected_tier)
	var size_per_page: int = max(1, page_size())
	var start: int = max(0, page_index) * size_per_page
	if start >= all_in_tier.size():
		return []
	return all_in_tier.slice(start, min(start + size_per_page, all_in_tier.size()))


func select_tier(tier_name: String) -> void:
	if not TIERS.has(tier_name):
		return
	if selected_tier == tier_name:
		return
	selected_tier = tier_name
	page_index = 0
	_clamp_page()
	queue_redraw()


func _clamp_page() -> void:
	page_index = clampi(page_index, 0, max(0, page_count() - 1))


func change_page(delta: int) -> void:
	var pages: int = page_count()
	if pages <= 1:
		return
	page_index = clampi(page_index + delta, 0, pages - 1)
	queue_redraw()


func _metrics() -> Dictionary:
	var w: float = max(1.0, size.x)
	var h: float = max(1.0, size.y)
	var margin: float = clampf(w * 0.032, 10.0, 26.0)
	var gap: float = clampf(h * 0.011, 8.0, 16.0)
	var top_bar: float = clampf(h * 0.065, 40.0, 78.0)
	var hud_radius: float = clampf(w * 0.048, 18.0, 30.0)
	var tab_h: float = clampf(h * 0.052, 42.0, 58.0)
	var tab_y: float = top_bar + margin * 0.35
	var pager_h: float = clampf(h * 0.048, 40.0, 54.0)
	var pager_y: float = h - margin * 0.35 - pager_h
	var grid_y: float = tab_y + tab_h + margin * 0.55
	var grid_h: float = max(1.0, pager_y - gap * 0.35 - grid_y)
	var card_h: float = clampf((grid_h - gap * 6.0) / 7.0, 96.0, 175.0)
	var card_w: float = (w - margin * 2.0 - gap * 2.0) / float(GRID_COLS)
	return {
		"w": w, "h": h, "margin": margin, "gap": gap,
		"top_bar": top_bar, "hud_radius": hud_radius,
		"card_w": card_w, "card_h": card_h,
		"grid_x": margin, "grid_y": grid_y, "grid_h": grid_h,
		"tab_x": margin, "tab_y": tab_y, "tab_w": (w - margin * 2.0 - gap * float(TIERS.size() - 1)) / float(TIERS.size()), "tab_h": tab_h,
		"pager_y": pager_y, "pager_h": pager_h,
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
	## Level explorer button centred between Vault (left) and the centre slot.
	var m: Dictionary = _metrics()
	var center_slot := Vector2(float(m["w"]) * 0.5, _header_center_y())
	return (_header_vault_center() + center_slot) * 0.5


func _header_settings_center() -> Vector2:
	## Persistent top-right Settings button (same position in every view).
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	return Vector2(float(m["w"]) - float(m["margin"]) - r, _header_center_y())


func _header_about_center() -> Vector2:
	## About button centred between the centre slot and Settings (right).
	var m: Dictionary = _metrics()
	var center_slot := Vector2(float(m["w"]) * 0.5, _header_center_y())
	return (center_slot + _header_settings_center()) * 0.5


func tier_tab_rect(tier_index: int) -> Rect2:
	var m: Dictionary = _metrics()
	var gap: float = float(m["gap"])
	var x: float = float(m["tab_x"]) + float(tier_index) * (float(m["tab_w"]) + gap)
	return Rect2(x, float(m["tab_y"]), float(m["tab_w"]), float(m["tab_h"]))


func pager_button_radius() -> float:
	var m: Dictionary = _metrics()
	return clampf(float(m["w"]) * 0.035, 18.0, 28.0)


func _pager_center_y() -> float:
	var m: Dictionary = _metrics()
	return float(m["pager_y"]) + float(m["pager_h"]) * 0.5


func pager_prev_center() -> Vector2:
	var m: Dictionary = _metrics()
	var r: float = pager_button_radius()
	return Vector2(float(m["w"]) * 0.5 - r * 4.2, _pager_center_y())


func pager_next_center() -> Vector2:
	var m: Dictionary = _metrics()
	var r: float = pager_button_radius()
	return Vector2(float(m["w"]) * 0.5 + r * 4.2, _pager_center_y())


func card_rect_for_index(index: int) -> Rect2:
	var m: Dictionary = _metrics()
	var gap: float = float(m["gap"])
	var col: int = index % GRID_COLS
	var row: int = index / GRID_COLS
	var x: float = float(m["grid_x"]) + float(col) * (float(m["card_w"]) + gap)
	var y: float = float(m["grid_y"]) + float(row) * (float(m["card_h"]) + gap)
	return Rect2(x, y, float(m["card_w"]), float(m["card_h"]))


func _card_index_at(pos: Vector2) -> int:
	var m: Dictionary = _metrics()
	var view_top: float = float(m["grid_y"]) - 2.0
	if pos.y < view_top:
		return -1
	var visible: Array = current_page_entries()
	for i in range(visible.size()):
		if card_rect_for_index(i).has_point(pos):
			return i
	return -1


func _tier_at(pos: Vector2) -> String:
	for i in range(TIERS.size()):
		if tier_tab_rect(i).has_point(pos):
			return TIERS[i]
	return ""


func _pager_action_at(pos: Vector2) -> String:
	if page_count() <= 1:
		return ""
	var r: float = pager_button_radius() * 1.2
	if _hud_square_rect(pager_prev_center(), r).has_point(pos) and page_index > 0:
		return "page_prev"
	if _hud_square_rect(pager_next_center(), r).has_point(pos) and page_index < page_count() - 1:
		return "page_next"
	return ""


func button_at(pos: Vector2) -> String:
	if settings_open and settings_overlay != null:
		return settings_overlay.button_at(pos)
	var m: Dictionary = _metrics()
	var r: float = float(m["hud_radius"])
	if _hud_square_rect(_header_settings_center(), r * 1.15).has_point(pos):
		return "settings"
	if _hud_square_rect(_header_about_center(), r * 1.15).has_point(pos):
		return "about"
	var vr: float = _header_vault_radius()
	if _hud_square_rect(_header_vault_center(), vr * 1.15).has_point(pos):
		return "vault"
	if _hud_square_rect(_header_levels_center(), r * 1.15).has_point(pos):
		return "levels"
	var tier_hit: String = _tier_at(pos)
	if tier_hit != "":
		return "tier:" + tier_hit
	var pager_hit: String = _pager_action_at(pos)
	if pager_hit != "":
		return pager_hit
	var idx: int = _card_index_at(pos)
	if idx >= 0:
		var visible: Array = current_page_entries()
		return "level:" + str(visible[idx]["id"])
	return ""


func _hud_square_rect(center: Vector2, half: float) -> Rect2:
	return Rect2(center - Vector2(half, half), Vector2(half, half) * 2.0)


func _begin_scroll_press(pos: Vector2) -> void:
	_reset_idle()
	_pointer_down = true
	_pointer_dragged = false
	_pointer_start = pos


func _update_scroll_drag(pos: Vector2) -> void:
	if not _pointer_down:
		return
	if _pointer_start.distance_to(pos) > 10.0:
		_pointer_dragged = true


func _end_scroll_press(pos: Vector2) -> void:
	if not _pointer_down:
		return
	var was_drag: bool = _pointer_dragged
	var dx: float = pos.x - _pointer_start.x
	_pointer_down = false
	_pointer_dragged = false
	if was_drag:
		if absf(dx) > 40.0 and absf(dx) > absf(pos.y - _pointer_start.y):
			change_page(-1 if dx > 0.0 else 1)
		return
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
				if settings_overlay.about_license_open:
					settings_overlay.close_about_license()
				else:
					_close_about_overlay()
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
		if save_store != null and Palette.apply_settings(save_store.get_settings()) and is_inside_tree():
			Palette.redraw_tree(get_tree().root)


func _handle_about_license_input(event: InputEvent) -> bool:
	if not settings_open or settings_overlay == null \
			or settings_overlay.mode != UI.ABOUT or not settings_overlay.about_license_open:
		return false
	var scroll_step: float = float(Palette.BODY_FONT_SIZE) * 2.0
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			settings_overlay.scroll_about_license(-scroll_step)
			return true
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			settings_overlay.scroll_about_license(scroll_step)
			return true
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_pointer_down = true
				_pointer_dragged = false
				_pointer_start = mb.position
				_license_drag_last_y = mb.position.y
			elif _pointer_down:
				_pointer_down = false
				var was_drag: bool = _pointer_dragged
				_pointer_dragged = false
				if not was_drag:
					_handle_pointer(mb.position)
			return true
	elif event is InputEventMouseMotion:
		var mm: InputEventMouseMotion = event
		if _pointer_down and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_license_drag_update(mm.position)
		return _pointer_down
	elif event is InputEventScreenTouch:
		var st: InputEventScreenTouch = event
		if st.pressed:
			_pointer_down = true
			_pointer_dragged = false
			_pointer_start = st.position
			_license_drag_last_y = st.position.y
		elif _pointer_down:
			_pointer_down = false
			var was_drag2: bool = _pointer_dragged
			_pointer_dragged = false
			if not was_drag2:
				_handle_pointer(st.position)
		return true
	elif event is InputEventScreenDrag:
		var sd: InputEventScreenDrag = event
		if _pointer_down:
			_license_drag_update(sd.position)
		return true
	return false


func _license_drag_update(pos: Vector2) -> void:
	if _pointer_start.distance_to(pos) > 10.0:
		_pointer_dragged = true
	if _pointer_dragged:
		var dy: float = _license_drag_last_y - pos.y
		settings_overlay.scroll_about_license(dy)
		_license_drag_last_y = pos.y


func _input(event: InputEvent) -> void:
	# Hovering the mouse over the emulator/desktop window emits motion events
	# without player input; only actual taps/drags/keys should reset the idle
	# auto-play timer.
	if event is InputEventMouseMotion:
		var motion: InputEventMouseMotion = event
		if (motion.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			_reset_idle()
	else:
		_reset_idle()
	if _handle_about_license_input(event):
		if is_inside_tree() and get_viewport() != null:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event
		if settings_open:
			if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
				_handle_pointer(mb.position)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			change_page(-1)
			if is_inside_tree() and get_viewport() != null:
				get_viewport().set_input_as_handled()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			change_page(1)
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
					if settings_overlay.about_license_open:
						settings_overlay.close_about_license()
					else:
						_close_about_overlay()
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
			"settings_theme_system":
				_set_theme_setting("system")
			"settings_theme_light":
				_set_theme_setting("light")
			"settings_theme_dark":
				_set_theme_setting("dark")
			"settings_about":
				_show_about_overlay()
			"about_close":
				_close_about_overlay()
			"about_license":
				settings_overlay.open_about_license()
			"about_license_close":
				settings_overlay.close_about_license()
			"settings_close":
				_close_settings()
		return
	var button: String = button_at(pos)
	if button == "settings":
		_open_settings()
		return
	if button == "about":
		_open_about_direct()
		return
	if button.begins_with("tier:"):
		select_tier(button.substr(5))
		return
	if button == "page_prev":
		change_page(-1)
		return
	if button == "page_next":
		change_page(1)
		return
	if button == "levels":
		if vault_mode:
			back_requested.emit()
		else:
			page_index = 0
			queue_redraw()
		return
	if button == "vault":
		if vault_mode:
			refresh_entries()
		else:
			vault_requested.emit()
		return
	var idx: int = _card_index_at(pos)
	if idx < 0:
		return
	var visible: Array = current_page_entries()
	if idx >= visible.size():
		return
	var entry: Dictionary = visible[idx]
	var lid: String = str(entry["id"])
	var vaulted: bool = progression != null and progression.is_vaulted(lid)
	if vault_mode or (progression != null and progression.is_unlocked(lid) and not vaulted):
		level_selected.emit(lid)


func _on_resized() -> void:
	_clamp_page()
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Palette.BACKGROUND, true)
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var m: Dictionary = _metrics()
	var visible: Array = current_page_entries()
	for i in range(visible.size()):
		_draw_card(i)
	var header_rect := Rect2(0.0, 0.0, size.x, float(m["tab_y"]))
	draw_rect(header_rect, Palette.BACKGROUND, true)
	var count: int = progression.vault_count() if progression != null else 0
	_draw_vault_button(_header_vault_center(), _header_vault_radius(), count)
	_draw_levels_button(_header_levels_center(), float(m["hud_radius"]))
	_draw_about_button(_header_about_center(), float(m["hud_radius"]))
	_draw_settings_button(_header_settings_center(), float(m["hud_radius"]))
	_draw_tier_tabs(m)
	if visible.is_empty():
		_draw_empty_state()
	_draw_pager(m)


func _draw_tier_tabs(_m: Dictionary) -> void:
	for i in range(TIERS.size()):
		var tier_name: String = TIERS[i]
		var rect: Rect2 = tier_tab_rect(i)
		var selected: bool = tier_name == selected_tier
		var has_entries: bool = _entries_for_tier(tier_name).size() > 0
		var alpha: float = 1.0 if selected else (0.80 if has_entries else 0.34)
		var tier_color: Color = Palette.tier_color(tier_name)
		var fill: Color = Palette.PANEL_LIGHT if selected else Palette.PANEL
		var border: Color = Palette.WHITE if selected else Color(Palette.BORDER, alpha)
		_draw_box(rect, Color(fill, 0.96), border, int(clampf(rect.size.y * 0.30, 10.0, 18.0)), 2 if selected else 1)
		var star_count: int = i + 1
		var star_r: float = clampf(rect.size.y * 0.115, 4.5, 7.0)
		var star_spacing: float = star_r * 2.5
		var star_start_x: float = rect.get_center().x - float(star_count - 1) * star_spacing * 0.5
		var star_y: float = rect.get_center().y
		for s in range(star_count):
			_draw_star_icon(Vector2(star_start_x + float(s) * star_spacing, star_y), star_r, Color(tier_color, alpha))


func _draw_pager(m: Dictionary) -> void:
	var pages: int = page_count()
	if pages <= 1:
		return
	var r: float = pager_button_radius()
	var prev_enabled: bool = page_index > 0
	var next_enabled: bool = page_index < pages - 1
	_draw_pager_button(pager_prev_center(), r, true, prev_enabled)
	_draw_pager_button(pager_next_center(), r, false, next_enabled)
	var font: Font = Fonts.heading()
	if font != null:
		var text: String = str(page_index + 1) + "/" + str(pages)
		var font_size: int = Palette.BODY_FONT_SIZE
		var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		draw_string(font, Vector2(float(m["w"]) * 0.5 - ts.x * 0.5, _pager_center_y() + ts.y * 0.32),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Palette.WHITE)


func _draw_pager_button(center: Vector2, radius: float, point_left: bool, enabled: bool) -> void:
	var alpha: float = 1.0 if enabled else 0.28
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95 * alpha), Color(Palette.BORDER, alpha), int(radius * 0.40), 2)
	var s: float = radius * 0.36
	var dir: float = -1.0 if point_left else 1.0
	var pts := PackedVector2Array([
		center + Vector2(dir * s, 0.0),
		center + Vector2(-dir * s * 0.72, -s),
		center + Vector2(-dir * s * 0.72, s),
	])
	draw_colored_polygon(pts, Color(Palette.WHITE, alpha))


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


func _draw_about_button(center: Vector2, radius: float) -> void:
	var rect := Rect2(center - Vector2(radius, radius), Vector2(radius, radius) * 2.0)
	_draw_box(rect, Color(Palette.PANEL_LIGHT, 0.95), Palette.BORDER, int(radius * 0.45), 2)
	var color: Color = Palette.WHITE
	var r: float = radius * 0.48
	var w: float = max(2.2, r * 0.18)
	draw_arc(center, r * 0.82, 0.0, TAU, 28, color, w, true)
	draw_circle(center + Vector2(0.0, -r * 0.34), max(1.8, r * 0.13), color)
	draw_line(center + Vector2(0.0, -r * 0.06), center + Vector2(0.0, r * 0.48), color, max(2.4, r * 0.20), true)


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
		var font: Font = Fonts.heading()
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
	var visible: Array = current_page_entries()
	if display_index < 0 or display_index >= visible.size():
		return
	var entry: Dictionary = visible[display_index]
	var lid: String = str(entry["id"])
	var rec: Dictionary = progression.record_for(lid) if progression != null else {}
	var unlocked: bool = vault_mode or (progression != null and progression.is_unlocked(lid))
	var vaulted: bool = progression != null and progression.is_vaulted(lid)
	var selectable: bool = vault_mode or (unlocked and not vaulted)
	var solved: bool = bool(rec.get("solved", false))
	var best: int = progression.best_score(lid) if progression != null else 0
	var rect: Rect2 = card_rect_for_index(display_index)
	var alpha: float = 1.0 if selectable else 0.42
	var tier_color: Color = Palette.tier_color(str(entry.get("tier", "")))
	var fill: Color = Palette.PANEL_LIGHT.lerp(tier_color, 0.10) if selectable else Palette.PANEL.lerp(tier_color, 0.04)
	var border: Color = Color(tier_color, 1.0 if solved else (0.82 if selectable else 0.34))
	_draw_box(rect, Color(fill, 0.96), border, 16, 3 if solved else 2)
	var font: Font = Fonts.heading()
	var level_number: int = _category_level_number(entry)
	var content_color: Color = Color(Palette.WHITE, alpha if not solved else 1.0)
	var big_font: int = int(clampf(min(rect.size.x, rect.size.y) * 0.36, 22.0, 58.0))
	if font != null:
		var text: String = str(level_number)
		var ts: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, big_font)
		draw_string(font, Vector2(rect.get_center().x - ts.x * 0.5, rect.position.y + rect.size.y * 0.55), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, big_font, content_color)
	var card_min: float = min(rect.size.x, rect.size.y)
	var info_r: float = clampf(card_min * 0.062, 6.5, 12.0)
	var info_font: int = Palette.BODY_FONT_SIZE
	var info_color: Color = Color(Palette.WHITE, alpha * 0.92)
	var top_y: float = rect.position.y + clampf(rect.size.y * 0.145, 18.0, 25.0)
	var item_pad: float = clampf(rect.size.x * 0.065, 12.0, 18.0)
	# Top-left: tourist count; top-right: bus count.
	var tourist_c := Vector2(rect.position.x + item_pad + info_r, top_y)
	_draw_tourist_icon(tourist_c, info_r, info_color)
	if font != null:
		var tourist_text: String = str(int(entry.get("touristCount", 0)))
		draw_string(font, Vector2(tourist_c.x + info_r * 1.65, top_y + info_font * 0.34), tourist_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, info_font, info_color)
	var bus_text: String = str(int(entry.get("vehicleCount", 0)))
	var bus_text_w: float = 0.0
	if font != null:
		bus_text_w = font.get_string_size(bus_text, HORIZONTAL_ALIGNMENT_LEFT, -1, info_font).x
	var bus_total_w: float = info_r * 2.0 + info_r * 0.65 + bus_text_w
	var bus_start_x: float = rect.end.x - item_pad - bus_total_w
	var bus_c := Vector2(bus_start_x + info_r, top_y)
	_draw_bus_icon(bus_c, info_r, info_color, Color(fill, 0.96))
	if font != null:
		draw_string(font, Vector2(bus_c.x + info_r * 1.65, top_y + info_font * 0.34), bus_text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, info_font, info_color)
	# Bottom-left: solved check + saved score (replaces the old star).
	var bottom_y: float = rect.end.y - clampf(rect.size.y * 0.145, 18.0, 25.0)
	var mark_r: float = clampf(card_min * 0.060, 6.0, 11.0)
	if solved:
		var check_c := Vector2(rect.position.x + item_pad + mark_r, bottom_y)
		_draw_check_icon(check_c, mark_r, content_color)
		if best > 0 and font != null:
			var score_font: int = Palette.BODY_FONT_SIZE
			draw_string(font, Vector2(check_c.x + mark_r * 1.65, bottom_y + score_font * 0.34), str(best),
				HORIZONTAL_ALIGNMENT_LEFT, -1, score_font, content_color)
	# Bottom-right: lock for locked levels, vault emblem for vaulted levels.
	if not unlocked and not vault_mode and not vaulted:
		_draw_lock_icon(Vector2(rect.end.x - item_pad - mark_r, bottom_y), mark_r, Color(Palette.WHITE, alpha))
	elif vaulted and not solved:
		_draw_vault_emblem(Vector2(rect.end.x - item_pad - mark_r, bottom_y), clampf(card_min * 0.070, 7.0, 13.0), 0.85 if vault_mode else 0.75)


func _draw_empty_state() -> void:
	var m: Dictionary = _metrics()
	var c: Vector2 = Vector2(size.x * 0.5, float(m["grid_y"]) + float(m["grid_h"]) * 0.42)
	var r: float = clampf(min(size.x, size.y) * 0.16, 60.0, 130.0)
	if vault_mode:
		_draw_vault_emblem(c, r, 0.35)
		_draw_check_icon(c + Vector2(r * 1.15, r * 0.85), r * 0.28, Color(Palette.WHITE, 0.35))
	else:
		var pips: int = _tier_rank(selected_tier)
		var pip_r: float = clampf(r * 0.14, 7.0, 16.0)
		var spacing: float = pip_r * 2.7
		var start_x: float = c.x - float(max(0, pips - 1)) * spacing * 0.5
		for p in range(pips):
			draw_circle(Vector2(start_x + float(p) * spacing, c.y), pip_r, Color(Palette.WHITE, 0.26))


func _tier_rank(tier: String) -> int:
	match tier:
		"common":
			return 1
		"uncommon":
			return 2
		"rare":
			return 3
		"epic":
			return 4
		"legendary":
			return 5
	return 1


func _category_level_number(entry: Dictionary) -> int:
	var tier: String = str(entry.get("tier", ""))
	var lid: String = str(entry.get("id", ""))
	if catalog != null:
		var n: int = 0
		for i in range(catalog.count()):
			var candidate: Dictionary = catalog.level_entry_at(i)
			if str(candidate.get("tier", "")) != tier:
				continue
			n += 1
			if str(candidate.get("id", "")) == lid:
				return n
	var fallback: int = 0
	for item in _entries:
		if str(item.get("tier", "")) != tier:
			continue
		fallback += 1
		if str(item.get("id", "")) == lid:
			return fallback
	return int(entry.get("index", 0)) + 1


func _draw_tourist_icon(c: Vector2, r: float, color: Color) -> void:
	# Simple head + shoulders tourist silhouette.
	draw_circle(c + Vector2(0.0, -r * 0.36), r * 0.38, color)
	var torso := Rect2(c.x - r * 0.72, c.y + r * 0.02, r * 1.44, r * 0.86)
	_draw_box(torso, color, color, int(max(2.0, r * 0.34)), 0)


func _draw_bus_icon(c: Vector2, r: float, color: Color, cut_color: Color) -> void:
	# Small front-facing bus silhouette with windows and wheels.
	var body := Rect2(c - Vector2(r * 0.95, r * 0.68), Vector2(r * 1.90, r * 1.36))
	_draw_box(body, color, color, int(max(2.0, r * 0.30)), 0)
	var win_w: float = r * 0.42
	var win_h: float = r * 0.36
	var win_y: float = body.position.y + r * 0.22
	for i in range(3):
		var wx: float = body.position.x + r * 0.22 + float(i) * r * 0.48
		draw_rect(Rect2(wx, win_y, win_w, win_h), cut_color, true)
	draw_circle(Vector2(body.position.x + r * 0.38, body.end.y), r * 0.20, color)
	draw_circle(Vector2(body.end.x - r * 0.38, body.end.y), r * 0.20, color)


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
