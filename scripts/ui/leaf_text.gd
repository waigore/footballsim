class_name LeafText
extends RefCounted


static func label(node_name: String, px: Variant, align: int, bold: bool) -> Label:
	var leaf := WikiText.new_label(px, bold, Color.WHITE)
	leaf.name = node_name
	leaf.horizontal_alignment = align
	return leaf


static func place(label: Label, baseline: Vector2, px: Variant, width: float) -> void:
	var is_role: bool = px is StringName or px is String
	var size: int = UiTypography.size(StringName(px)) if is_role else int(px)
	if is_role:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_size_override("font_size", size)
	label.position = Vector2(baseline.x, baseline.y - WikiText.ascent(label, size))
	label.size = Vector2(maxf(width, 0.0), float(size) * 1.4)


static func place_right(label: Label, end: Vector2, px: Variant) -> void:
	var is_role: bool = px is StringName or px is String
	var size: int = UiTypography.size(StringName(px)) if is_role else int(px)
	if is_role:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_size_override("font_size", size)
	label.clip_text = false
	var font: Font = label.get_theme_font("font")
	var text_w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	label.position = Vector2(maxf(end.x - float(text_w), 0.0),
		end.y - WikiText.ascent(label, size))
	label.size = Vector2(float(text_w) + 6.0, float(size) * 1.4)
