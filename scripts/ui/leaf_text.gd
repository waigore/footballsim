class_name LeafText
extends RefCounted


static func label(node_name: String, px: int, align: int, bold: bool) -> Label:
	var leaf := WikiText.new_label(px, bold, Color.WHITE)
	leaf.name = node_name
	leaf.horizontal_alignment = align
	return leaf


static func place(label: Label, baseline: Vector2, px: int, width: float) -> void:
	label.add_theme_font_size_override("font_size", px)
	label.position = Vector2(baseline.x, baseline.y - WikiText.ascent(label, px))
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


static func place_right(label: Label, end: Vector2, px: int) -> void:
	label.add_theme_font_size_override("font_size", px)
	label.clip_text = false
	var font: Font = label.get_theme_font("font")
	var text_w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	label.position = Vector2(maxf(end.x - float(text_w), 0.0), end.y - WikiText.ascent(label, px))
	label.size = Vector2(float(text_w) + 6.0, float(px) * 1.4)
