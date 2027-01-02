class_name WikiText
extends RefCounted


static func width(font: Font, s: String, size: Variant) -> float:
	var px := UiTypography.size(StringName(size)) \
		if (size is StringName or size is String) else UiTypography.legacy_size(int(size))
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


static func fit(font: Font, s: String, size: Variant, room: float) -> String:
	return WikiChrome.fit(font, s, size, room)


static func new_label(px: Variant, bold: bool, ink: Color) -> Label:
	var out := Label.new()
	out.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	out.clip_text = true
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	style(out, px, bold, ink)
	return out


static func label(parent: Node, node_name: String, px: Variant, bold: bool, ink: Color) -> Label:
	var out := new_label(px, bold, ink)
	out.name = node_name
	parent.add_child(out)
	return out


static func wrapped(parent: Node, node_name: String, px: Variant, bold: bool, ink: Color,
		text: String, at: Vector2, extent: Vector2) -> Label:
	var out := label(parent, node_name, px, bold, ink)
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	out.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	out.clip_text = false
	out.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	out.position = at
	out.size = extent
	out.text = text
	return out


static func ascent(label: Label, px: Variant) -> float:
	var font: Font = label.get_theme_font("font")
	var size := UiTypography.size(StringName(px)) \
		if (px is StringName or px is String) else int(px)
	return font.get_ascent(size) if font != null else float(size)


static func style(label: Label, px: Variant, bold: bool, ink: Color) -> void:
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
		label.add_theme_font_size_override("font_size", int(px))
	label.add_theme_color_override("font_color", ink)


static func line_box(label: Label) -> float:
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	if font == null:
		return float(px) * 1.4
	return maxf(font.get_height(px), font.get_ascent(px) + font.get_descent(px))


static func grow_pad(role: StringName, cap: float = 4.0) -> float:
	return minf(cap, maxf(0.0,
		float(UiTypography.size(role)) - float(UiTypography.base_size(role))))


static func top_baseline(design_baseline: float, font: Font, role: StringName,
		pad: float = 2.0) -> float:
	var base_asc: float = font.get_ascent(UiTypography.base_size(role))
	var rt_asc: float = ChromeRhythm.ascent(font, role)
	var inset: float = maxf(design_baseline - base_asc, minf(pad, rt_asc - base_asc))
	return rt_asc + inset


static func bottom_baseline(design_baseline: float, row_h: float, font: Font,
		role: StringName, pad: float = 4.0) -> float:
	var asc: float = ChromeRhythm.ascent(font, role)
	var max_ink: float = row_h - pad - ChromeRhythm.box_h(font, role) + asc
	var max_box: float = row_h - ChromeRhythm.box_h(font, role) + asc
	return minf(design_baseline, minf(max_ink, max_box))


static func place(label: Label, baseline: Vector2, room: float = 2000.0) -> void:
	var px: int = label.get_theme_font_size("font_size")
	label.position = Vector2(baseline.x, baseline.y - ascent(label, px))
	label.size = Vector2(maxf(room, 0.0), line_box(label))


static func fill(label: Label, text: String, baseline: Vector2, room: float) -> void:
	label.text = text
	place(label, baseline, room)


static func right(label: Label, text: String, right_x: float, baseline_y: float) -> void:
	label.text = text
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if font != null else 0.0
	label.position = Vector2(right_x - w, baseline_y - ascent(label, px))
	label.size = Vector2(maxf(w, 0.0), line_box(label))


static func center(label: Label, text: String, cx: float, baseline_y: float) -> void:
	label.text = text
	var px: int = label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x if font != null else 0.0
	place(label, Vector2(cx - w * 0.5, baseline_y))


static func fill_color(label: Label, ink: Color) -> void:
	label.add_theme_color_override("font_color", ink)


static func block(parent: Node, node_name: String, colour: Color, pos: Vector2,
		sz: Vector2) -> ColorRect:
	var out := ColorRect.new()
	out.name = node_name
	out.color = colour
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.position = pos
	out.size = sz
	parent.add_child(out)
	return out


static func panel(parent: Node, node_name: String, colour: Color, pos: Vector2, sz: Vector2,
		radius: int = 0, border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> Panel:
	var out := Panel.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.position = pos
	out.size = sz
	style_panel(out, colour, radius, border, border_w)
	parent.add_child(out)
	return out


static func style_panel(node: Panel, colour: Color, radius: int = 0,
		border: Color = Color(0, 0, 0, 0), border_w: int = 0) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	if border_w > 0:
		box.border_color = border
		box.set_border_width_all(border_w)
	node.add_theme_stylebox_override("panel", box)


static func dot(parent: Node, node_name: String, colour: Color, centre: Vector2,
		radius: float) -> Panel:
	var out := Panel.new()
	out.name = node_name
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size = Vector2(radius * 2.0, radius * 2.0)
	out.position = centre - Vector2(radius, radius)
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(int(radius))
	out.add_theme_stylebox_override("panel", box)
	parent.add_child(out)
	return out


static func segment(parent: Node, node_name: String, colour: Color, a: Vector2,
		b: Vector2, width: float) -> ColorRect:
	var span := b - a
	var length := span.length()
	var out := ColorRect.new()
	out.name = node_name
	out.color = colour
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.size = Vector2(maxf(length, 1.0), width)
	out.pivot_offset = out.size * 0.5
	out.position = (a + b) * 0.5 - out.size * 0.5
	out.rotation = span.angle()
	parent.add_child(out)
	return out


static func clear(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.free()
