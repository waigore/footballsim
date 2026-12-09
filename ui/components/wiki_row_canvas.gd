class_name WikiRowCanvas
extends RefCounted

var root: Control
var size := Vector2.ZERO
var followed := {}


func _init(p_root: Control, p_size: Vector2, p_followed: Dictionary) -> void:
	root = p_root
	size = p_size
	followed = p_followed


func text(node_name: String, px: int, bold: bool, ink: Color, body: String,
		baseline: Vector2, room: float) -> void:
	var label := WikiText.label(root, node_name, px, bold, ink)
	WikiText.fill(label, body, baseline, room)


func text_right(node_name: String, px: int, bold: bool, ink: Color, body: String,
		right_x: float, baseline: float) -> void:
	var label := WikiText.label(root, node_name, px, bold, ink)
	WikiText.right(label, body, right_x, baseline)


func block(node_name: String, colour: Color, pos: Vector2, sz: Vector2) -> ColorRect:
	return WikiText.block(root, node_name, colour, pos, sz)


func panel(node_name: String, colour: Color, pos: Vector2, sz: Vector2, radius: int,
		border: Color, border_w: int) -> Panel:
	return WikiText.panel(root, node_name, colour, pos, sz, radius, border, border_w)


func segment(node_name: String, colour: Color, from: Vector2, to: Vector2,
		width: float) -> ColorRect:
	return WikiText.segment(root, node_name, colour, from, to, width)


func dot(node_name: String, colour: Color, centre: Vector2, radius: float) -> Panel:
	return WikiText.dot(root, node_name, colour, centre, radius)


static func spark_fill() -> Color:
	return UiTheme.color(&"uecl")


static func chip_bg(dim: Variant) -> Color:
	var base := UiTheme.color(&"panel_light")
	if dim is bool:
		return Color(base.r, base.g, base.b, 1.0 if dim else 0.95)
	return Color(base.r, base.g, base.b, float(dim))
