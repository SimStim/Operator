extends RefCounted
## Default grey-box theme: logical colour IDs map to ink colours and distinct
## non-hue shapes. Art stays neutral; only ink masks get the logical colour.

const INK: Dictionary = {
	"red": Color("#d9534f"),
	"blue": Color("#3d7dd8"),
	"green": Color("#3fae6a"),
	"yellow": Color("#d8b83c"),
	"purple": Color("#9b6fd3"),
	"orange": Color("#e08a3c"),
}

const SHAPES: Dictionary = {
	"red": "circle",
	"blue": "square",
	"green": "triangle",
	"yellow": "diamond",
	"purple": "hexagon",
	"orange": "cross",
}

const NEUTRAL_BODY: Color = Color("#dfe2e6")
const NEUTRAL_DARK: Color = Color("#2b333d")
const NEUTRAL_MID: Color = Color("#9aa4b0")
const SKIN: Color = Color("#e7c3a0")
const HAIR: Color = Color("#5a3f2d")
const BACKGROUND: Color = Color("#141a20")
const PANEL: Color = Color("#1d252e")
const PANEL_LIGHT: Color = Color("#26313d")
const BORDER: Color = Color("#3a4857")
const WHITE: Color = Color("#ffffff")
const BODY_FONT_SIZE: int = 22


static func ink(color_id: String) -> Color:
	return INK.get(color_id, NEUTRAL_MID)


static func shape(color_id: String) -> String:
	return str(SHAPES.get(color_id, "circle"))
