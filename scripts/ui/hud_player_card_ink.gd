class_name HudPlayerCardInk
extends RefCounted


var ink := Color.WHITE
var dim := Color.GRAY
var gold := Color.WHITE


func _init(text_col: Color, muted: Color, accent: Color) -> void:
	ink = text_col
	dim = muted
	gold = accent


func label(c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color,
		font: Font) -> void:
	var px: int = UiTypography.resolve(size, &"hud")
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


func label_right(c: CanvasItem, right_x: float, y: float, s: String, size: Variant,
		color: Color, font: Font) -> void:
	var px: int = UiTypography.resolve(size, &"hud")
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	c.draw_string(font, Vector2(right_x - w, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


static func value(p: Object, key: String) -> float:
	return float(p.gk[key]) if p.is_gk else float(p.attr[key])


func chevron(c: CanvasItem, at: Vector2, open: bool) -> void:
	var tri: PackedVector2Array
	if open:
		tri = PackedVector2Array([
			Vector2(at.x - 4.5, at.y - 1.0), Vector2(at.x + 4.5, at.y - 1.0),
			Vector2(at.x, at.y + 4.0),
		])
	else:
		tri = PackedVector2Array([
			Vector2(at.x - 1.0, at.y - 4.0), Vector2(at.x - 1.0, at.y + 4.5),
			Vector2(at.x + 4.0, at.y),
		])
	c.draw_colored_polygon(tri, gold)


func header(c: CanvasItem, x: float, y: float, w: float, compact: bool, p: Object,
		team: Dictionary, f_bold: Font, f_med: Font) -> void:
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 4), team["color"])
	if compact:
		c.draw_rect(Rect2(x + 22.0, y + 11, 3, 20), gold)
	var lead: float = 22.0 if compact else 14.0
	var shift: float = 30.0 if compact else 44.0
	label(c, Vector2(x + shift, y + 26), p.name.to_upper(), &"subhead", ink, f_bold)
	label(c, Vector2(x + lead, y + 41), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label],
		&"caption", dim, f_med)
	label_right(c, x + w - 14, y + 27, str(p.attr["ovr"]), &"section", ink, f_bold)
	label_right(c, x + w - 14, y + 41, "OVR", &"caption", dim, f_bold)
