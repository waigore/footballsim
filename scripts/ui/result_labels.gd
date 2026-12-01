class_name ResultLabels
extends Node

const KYLE := 20.0
const LINE_H := ResultEventLine.MARK_BOX
const EDGE := 8.0
const SMALL_SIZE := 11
const GAP := 5.0
const HEAD_GAP := 12.0


static func label(node_name: String, px: int, bold: bool, ink: Color) -> Label:
	var out := Label.new()
	out.name = node_name
	out.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	out.clip_text = true
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	out.add_theme_font_size_override("font_size", px)
	out.add_theme_color_override("font_color", ink)
	return out


static func place(label: Label, baseline: Vector2, px: int, width: float = 0.0) -> void:
	var font: Font = label.get_theme_font("font")
	var ascent: float = font.get_ascent(px) if font != null else float(px)
	label.position = Vector2(baseline.x, baseline.y - ascent)
	label.size = Vector2(maxf(width, 0.0), float(px) * 1.4)


static func set_kind(label: Label, px: int, font: Font) -> void:
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", px)


static func fitted(name: String, font: Font, px: int, room: float) -> String:
	return LeagueColumns.fit_name(name, font, px, maxf(room, 40.0))


static func name_zone(club: String, label: Label) -> Dictionary:
	if club == "" or label.text == "":
		return {}
	var px := label.get_theme_font_size("font_size")
	var w: float = InterestNames.width(label.get_theme_font("font"), label.text, px)
	return {"club_id": club, "rect": Rect2(label.position.x, label.position.y, maxf(w, 12.0),
		float(px) + 4.0)}