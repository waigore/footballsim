class_name ResultLabels
extends Node

const KYLE := 20.0
const LINE_H := ResultEventLine.MARK_BOX
const EDGE := 8.0
const SMALL_SIZE := 11
const GAP := 5.0
const HEAD_GAP := 12.0


static func label(node_name: String, px: int, bold: bool, ink: Color) -> Label:
	var out := WikiText.new_label(px, bold, ink)
	out.name = node_name
	return out


static func place(label: Label, baseline: Vector2, px: int, width: float = 0.0) -> void:
	label.add_theme_font_size_override("font_size", px)
	WikiText.place(label, baseline, maxf(width, 0.0))


static func place_right(label: Label, end: Vector2, px: int) -> void:
	LeafText.place_right(label, end, px)


static func set_kind(label: Label, px: int, font: Font) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)


static func fitted(name: String, font: Font, px: int, room: float) -> String:
	return LeagueColumns.fit_name(name, font, px, maxf(room, 40.0))


static func touch_zone(rect: Rect2, box_h: float, touch: bool,
		right_aligned: bool = false) -> Rect2:
	if not touch:
		return rect
	var h: float = UiChrome.TAP_H
	if box_h > 0.0:
		h = minf(UiChrome.TAP_H, box_h)
	h = maxf(rect.size.y, h)
	var y: float = rect.position.y
	if box_h > 0.0:
		y = clampf(y, 0.0, maxf(box_h - h, 0.0))
	var w: float = maxf(rect.size.x, UiTokens.TAP_MIN_W)
	var x: float = rect.position.x - (w - rect.size.x) if right_aligned else rect.position.x
	return Rect2(maxf(x, 0.0), y, w, h)


static func name_zone(club: String, label: Label, touch: bool = false,
		box_h: float = 0.0, right_aligned: bool = false) -> Dictionary:
	if club == "" or label.text == "":
		return {}
	var px := label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var rect := Rect2(label.position.x, label.position.y, maxf(w, 12.0), float(px) + 4.0)
	return {"club_id": club, "rect": touch_zone(rect, box_h, touch, right_aligned)}
