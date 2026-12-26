extends RefCounted
## Logophilia theme tokens. Two fixed palettes share one semantic API:
##   Light — Pearled Ivory base with a warm surface ladder and Ink text.
##   Dark  — Bright Cobalt surface ladder with Pearled Ivory text and Rich Gold accent.
## Logical colour IDs map to ink colours plus distinct non-hue shapes; art stays
## neutral and only ink masks take the logical colour.

const THEME_MODES: Array[String] = ["system", "light", "dark"]
const DEFAULT_THEME: String = "system"

const SHAPES: Dictionary = {
	"red": "circle",
	"blue": "square",
	"green": "triangle",
	"yellow": "diamond",
	"purple": "hexagon",
	"orange": "cross",
}
const BODY_FONT_SIZE: int = 22

const LIGHT_THEME: Dictionary = {
	"ink": {
		"red": Color("#b33b32"),
		"blue": Color("#416392"),
		"green": Color("#36482e"),
		"yellow": Color("#9a7b2e"),
		"purple": Color("#7a4fa8"),
		"orange": Color("#a85a36"),
	},
	"neutral_body": Color("#dfe2e6"),
	"neutral_dark": Color("#3e4837"),
	"neutral_mid": Color("#6c6f69"),
	"skin": Color("#e7c3a0"),
	"hair": Color("#5a3f2d"),
	"background": Color("#f0e4d2"),
	"panel": Color("#faf4ea"),
	"panel_light": Color("#fffdf8"),
	"border": Color("#b8a88d"),
	"white": Color("#1c1b1f"),
	"accent": Color("#416392"),
	"gold": Color("#c8b273"),
	"on_ink": Color("#fffdf8"),
	"highlight_bg": Color("#dce7f4"),
	"terminal_bg": Color("#efe6d7"),
	"terminal_lane_bg": Color("#e7dccb"),
	"terminal_slot_bg": Color("#faf4ea"),
	"warning": Color("#8a6a28"),
	"warning_bg": Color("#f5e1b8"),
}

const DARK_THEME: Dictionary = {
	"ink": {
		"red": Color("#f28b82"),
		"blue": Color("#8fb4e0"),
		"green": Color("#9cc49a"),
		"yellow": Color("#e6d08f"),
		"purple": Color("#c4a0ec"),
		"orange": Color("#e0a07e"),
	},
	"neutral_body": Color("#dfe2e6"),
	"neutral_dark": Color("#1e2e46"),
	"neutral_mid": Color("#939597"),
	"skin": Color("#e7c3a0"),
	"hair": Color("#5a3f2d"),
	"background": Color("#20324e"),
	"panel": Color("#2a4061"),
	"panel_light": Color("#304a70"),
	"border": Color("#4c6e9e"),
	"white": Color("#f0e4d2"),
	"accent": Color("#c8b273"),
	"gold": Color("#c8b273"),
	"on_ink": Color("#1c1b1f"),
	"highlight_bg": Color("#355179"),
	"terminal_bg": Color("#1e2e46"),
	"terminal_lane_bg": Color("#182640"),
	"terminal_slot_bg": Color("#2a4061"),
	"warning": Color("#e6d08f"),
	"warning_bg": Color("#60522e"),
}

static var INK: Dictionary = DARK_THEME["ink"]
static var NEUTRAL_BODY: Color = Color("#dfe2e6")
static var NEUTRAL_DARK: Color = Color("#1e2e46")
static var NEUTRAL_MID: Color = Color("#939597")
static var SKIN: Color = Color("#e7c3a0")
static var HAIR: Color = Color("#5a3f2d")
static var BACKGROUND: Color = Color("#20324e")
static var PANEL: Color = Color("#2a4061")
static var PANEL_LIGHT: Color = Color("#304a70")
static var BORDER: Color = Color("#4c6e9e")
static var WHITE: Color = Color("#f0e4d2")
static var ACCENT: Color = Color("#c8b273")
static var GOLD: Color = Color("#c8b273")
static var ON_INK: Color = Color("#1c1b1f")
static var HIGHLIGHT_BG: Color = Color("#355179")
static var TERMINAL_BG: Color = Color("#1e2e46")
static var TERMINAL_LANE_BG: Color = Color("#182640")
static var TERMINAL_SLOT_BG: Color = Color("#2a4061")
static var WARNING: Color = Color("#e6d08f")
static var WARNING_BG: Color = Color("#60522e")

static var _theme_setting: String = DEFAULT_THEME
static var _resolved_dark: bool = true
static var _palette_applied: bool = false


static func ink(color_id: String) -> Color:
	return (INK as Dictionary).get(color_id, NEUTRAL_MID)


static func shape(color_id: String) -> String:
	return str(SHAPES.get(color_id, "circle"))


static func tier_color(tier_name: String) -> Color:
	var light: bool = not _resolved_dark
	match tier_name:
		"common":
			return Color("#6c6f69") if light else Color("#939597")
		"uncommon":
			return Color("#36482e") if light else Color("#9cc49a")
		"rare":
			return Color("#416392") if light else Color("#8fb4e0")
		"epic":
			return Color("#7a4fa8") if light else Color("#c4a0ec")
		"legendary":
			return Color("#a85a36") if light else Color("#c8b273")
	return WHITE


static func resolve_is_dark(theme_setting: String, system_dark: bool) -> bool:
	match theme_setting:
		"light":
			return false
		"dark":
			return true
		_:
			return system_dark


static func system_is_dark() -> bool:
	if DisplayServer.has_method("is_dark_mode_supported") and DisplayServer.is_dark_mode_supported():
		return DisplayServer.is_dark_mode()
	return false


static func apply_settings(settings: Dictionary) -> bool:
	return apply_theme(str(settings.get("theme", DEFAULT_THEME)))


static func apply_theme(theme_setting: String) -> bool:
	var setting: String = theme_setting if THEME_MODES.has(theme_setting) else DEFAULT_THEME
	_theme_setting = setting
	var dark: bool = resolve_is_dark(setting, system_is_dark())
	if _palette_applied and dark == _resolved_dark:
		return false
	_resolved_dark = dark
	_palette_applied = true
	_apply_palette(dark)
	return true


static func is_dark() -> bool:
	return _resolved_dark


static func theme_setting() -> String:
	return _theme_setting


static func _apply_palette(dark: bool) -> void:
	var theme: Dictionary = DARK_THEME if dark else LIGHT_THEME
	INK = theme["ink"]
	NEUTRAL_BODY = theme["neutral_body"]
	NEUTRAL_DARK = theme["neutral_dark"]
	NEUTRAL_MID = theme["neutral_mid"]
	SKIN = theme["skin"]
	HAIR = theme["hair"]
	BACKGROUND = theme["background"]
	PANEL = theme["panel"]
	PANEL_LIGHT = theme["panel_light"]
	BORDER = theme["border"]
	WHITE = theme["white"]
	ACCENT = theme["accent"]
	GOLD = theme["gold"]
	ON_INK = theme["on_ink"]
	HIGHLIGHT_BG = theme["highlight_bg"]
	TERMINAL_BG = theme["terminal_bg"]
	TERMINAL_LANE_BG = theme["terminal_lane_bg"]
	TERMINAL_SLOT_BG = theme["terminal_slot_bg"]
	WARNING = theme["warning"]
	WARNING_BG = theme["warning_bg"]


static func redraw_tree(node: Node) -> void:
	if node is CanvasItem:
		(node as CanvasItem).queue_redraw()
	for child in node.get_children():
		redraw_tree(child)
