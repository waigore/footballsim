class_name HudPlayerCardInk
extends RefCounted


const NAME_ROLE := &"subhead"
const META_ROLE := &"caption"
const OVR_ROLE := &"section"
const OVR_LABEL_ROLE := &"caption"
const HEADER_PAD_TOP := 9.0
const META_GAP := 2.0

var ink := Color.WHITE
var dim := Color.GRAY
var gold := Color.WHITE


func _init(text_col: Color, muted: Color, accent: Color) -> void:
	ink = text_col
	dim = muted
	gold = accent


static func name_baseline() -> float:
	return HEADER_PAD_TOP + ChromeRhythm.ascent(UiTypography.font(NAME_ROLE), NAME_ROLE, &"hud")


static func meta_baseline() -> float:
	return name_baseline() + ChromeRhythm.descent(UiTypography.font(NAME_ROLE), NAME_ROLE, &"hud") \
		+ META_GAP + ChromeRhythm.ascent(UiTypography.font(META_ROLE), META_ROLE, &"hud")


func label(c: CanvasItem, pos: Vector2, s: String, role: StringName, color: Color,
		font: Font) -> void:
	var px: int = UiTypography.hud_size(role)
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	UiTypography.record(&"hud", role, px, Rect2(pos.x, pos.y - font.get_ascent(px),
		font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_height(px)))


func label_right(c: CanvasItem, right_x: float, y: float, s: String, role: StringName,
		color: Color, font: Font) -> void:
	var px: int = UiTypography.hud_size(role)
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	c.draw_string(font, Vector2(right_x - w, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	UiTypography.record(&"hud", role, px, Rect2(right_x - w, y - font.get_ascent(px), w,
		font.get_height(px)))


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
	var name_y: float = y + name_baseline()
	var meta_y: float = y + meta_baseline()
	label(c, Vector2(x + shift, name_y), p.name.to_upper(), NAME_ROLE, ink, f_bold)
	label(c, Vector2(x + lead, meta_y), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label],
		META_ROLE, dim, f_med)
	label_right(c, x + w - 14, name_y, str(p.attr["ovr"]), OVR_ROLE, ink, f_bold)
	label_right(c, x + w - 14, meta_y, "OVR", OVR_LABEL_ROLE, dim, f_bold)
