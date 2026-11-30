class_name WikiChromeView
extends Control


var _fills: Array = []
var _panels: Array = []
var _labels: Array = []
var _f := 0
var _p := 0
var _l := 0
var _strip: WikiStripRow = null


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_next_rect(0)
	_strip = WikiStripRow.new()
	_strip.name = "Strip"
	add_child(_strip)


func begin() -> void:
	_f = 0
	_p = 0
	_l = 0
	_strip.visible = false


func end() -> void:
	_hide_from(_fills, _f)
	_hide_from(_panels, _p)
	_hide_from(_labels, _l)


func fill(rect: Rect2, colour: Color) -> void:
	var node := _next_rect(_f)
	_f += 1
	node.color = colour
	node.position = rect.position
	node.size = rect.size
	node.visible = true


func panel(rect: Rect2, colour: Color, radius: int = 0, border: Color = Color(0, 0, 0, 0),
		bw: int = 0) -> Panel:
	var node := _next_panel(_p)
	_p += 1
	node.position = rect.position
	node.size = rect.size
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	if bw > 0:
		box.border_color = border
		box.set_border_width_all(bw)
	node.add_theme_stylebox_override("panel", box)
	node.visible = true
	return node


func label(baseline: Vector2, text: String, size: int, bold: bool, colour: Color) -> void:
	var node := _next_label(_l)
	_l += 1
	_set_label(node, text, bold, colour, ChromeDensity.read_size(size))
	_place(node, baseline)


func text_right(right_x: float, baseline_y: float, text: String, size: int, bold: bool,
		colour: Color) -> void:
	var node := _next_label(_l)
	_l += 1
	var px := ChromeDensity.read_size(size)
	_set_label(node, text, bold, colour, px)
	var font: Font = node.get_theme_font("font")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_place(node, Vector2(right_x - w, baseline_y))


func text_center(cx: float, baseline_y: float, text: String, size: int, bold: bool,
		colour: Color) -> void:
	var node := _next_label(_l)
	_l += 1
	var px := ChromeDensity.read_size(size)
	_set_label(node, text, bold, colour, px)
	var font: Font = node.get_theme_font("font")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	_place(node, Vector2(cx - w * 0.5, baseline_y))


func line(a: Vector2, b: Vector2, colour: Color, width: float) -> void:
	var span := b - a
	var length := span.length()
	var node := _next_rect(_f)
	_f += 1
	node.color = colour
	node.size = Vector2(maxf(length, 1.0), width)
	node.pivot_offset = node.size * 0.5
	node.position = (a + b) * 0.5 - node.size * 0.5
	node.rotation = span.angle()
	node.visible = true


func button(rect: Rect2, text: String, size: int, hover: bool, primary: bool) -> void:
	var base: Color = UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light")
	var box := StyleBoxFlat.new()
	box.bg_color = base.lightened(0.06) if hover else base
	box.set_corner_radius_all(7)
	var node := _next_panel(_p)
	_p += 1
	node.position = rect.position
	node.size = rect.size
	node.add_theme_stylebox_override("panel", box)
	node.visible = true
	var ink: Color = UiTheme.color(&"ink") if primary else (
		UiTheme.color(&"text") if hover else UiTheme.color(&"dim"))
	text_center(rect.get_center().x, rect.position.y + rect.size.y * 0.5 + float(size) * 0.36,
		text, size, true, ink)


func strip(origin: Vector2, rects: Array, chips: Array, short: bool, scroll: float,
		view_w: float, followed: Dictionary, mouse: Vector2) -> void:
	_strip.visible = true
	_strip.position = origin
	_strip.settle(rects, chips, short, scroll, view_w, followed, mouse)
	move_child(_strip, mini(1, get_child_count() - 1))


func _set_label(node: Label, text: String, bold: bool, colour: Color, px: int) -> void:
	node.text = text
	node.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	node.add_theme_font_size_override("font_size", px)
	node.add_theme_color_override("font_color", colour)
	node.visible = true


func _place(node: Label, baseline: Vector2) -> void:
	var px: int = node.get_theme_font_size("font_size")
	var font: Font = node.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	node.position = Vector2(baseline.x, baseline.y - ascent)
	node.size = Vector2(2000.0, float(px) * 1.4)


func _next_rect(index: int) -> ColorRect:
	while index >= _fills.size():
		var node := ColorRect.new()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(node)
		_fills.append(node)
	return _fills[index]


func _next_panel(index: int) -> Panel:
	while index >= _panels.size():
		var node := Panel.new()
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(node)
		_panels.append(node)
	return _panels[index]


func _next_label(index: int) -> Label:
	while index >= _labels.size():
		var node := Label.new()
		node.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		node.clip_text = true
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(node)
		_labels.append(node)
	return _labels[index]


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false
