class_name LeafText
extends RefCounted


static func label(node_name: String, px: int, align: int, bold: bool) -> Label:
	var leaf := Label.new()
	leaf.name = node_name
	leaf.horizontal_alignment = align
	leaf.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	leaf.clip_text = true
	leaf.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leaf.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	leaf.add_theme_font_size_override("font_size", px)
	return leaf


static func place(label: Label, baseline: Vector2, px: int, width: float) -> void:
	var font: Font = label.get_theme_font("font")
	label.position = Vector2(baseline.x, baseline.y - font.get_ascent(px))
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


static func place_right(label: Label, end: Vector2, px: int) -> void:
	var font: Font = label.get_theme_font("font")
	var text_w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var ascent: float = font.get_ascent(px)
	label.position = Vector2(maxf(end.x - float(text_w), 0.0), end.y - ascent)
	label.size = Vector2(float(text_w) + 2.0, float(px) * 1.4)
