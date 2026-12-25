extends Control
## Transient tourist visual used for boarding animation. Presentation-only.

const TokenArt = preload("res://src/presentation/token_art.gd")

var color_id: String = ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	if color_id == "" or size.x <= 0.0 or size.y <= 0.0:
		return
	TokenArt.draw_tourist(self, size * 0.5, min(size.x, size.y), color_id)
