extends RefCounted
## Brand typography shared with Embers: Comfortaa for headings and navigational
## labels, EB Garamond for body copy (regular and italic). OFL license texts are
## bundled beside the font files under assets/fonts/.

const HEADING_FONT = preload("res://assets/fonts/comfortaa.ttf")
const BODY_FONT = preload("res://assets/fonts/ebgaramond.ttf")
const BODY_ITALIC_FONT = preload("res://assets/fonts/ebgaramond_italic.ttf")


static func heading() -> Font:
	return HEADING_FONT


static func body() -> Font:
	return BODY_FONT


static func body_italic() -> Font:
	return BODY_ITALIC_FONT


static func fit_size(font: Font, text: String, preferred: int, max_width: float, min_size: int = 12) -> int:
	var size: int = preferred
	while size > min_size and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x > max_width:
		size -= 1
	return size
