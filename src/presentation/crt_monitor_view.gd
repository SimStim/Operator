extends Control
## Overlay drawing the final CRT monitor art over the garage section. The
## semi-transparent screen glass lets the garage vehicles and CRT scanlines
## show through; the opaque bezel frames the viewport.

const AssetArt = preload("res://src/presentation/asset_art.gd")
const BoardLayout = preload("res://src/presentation/board_layout.gd")


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)


func _draw() -> void:
	if size.x <= 1.0 or size.y <= 1.0:
		return
	var src: Rect2 = BoardLayout.garage_monitor_source_rect(Rect2(Vector2.ZERO, size))
	draw_texture_rect_region(AssetArt.CRT_MONITOR, Rect2(Vector2.ZERO, size), src)
