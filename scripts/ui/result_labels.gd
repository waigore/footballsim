class_name ResultLabels
extends Node

const KYLE := 20.0
const LINE_H := ResultEventLine.MARK_BOX
const EDGE := 8.0
const SMALL_SIZE := &"label"
const GAP := 5.0
const HEAD_GAP := 12.0


static func label(node_name: String, px: Variant, bold: bool, ink: Color) -> Label:
	var out := WikiText.new_label(px, bold, ink)
	out.name = node_name
	return out


static func place(label: Label, baseline: Vector2, px: Variant, width: float = 0.0) -> void:
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_size_override("font_size", UiTypography.resolve(int(px)))
	WikiText.place(label, baseline, maxf(width, 0.0))


static func place_right(label: Label, end: Vector2, px: Variant) -> void:
	LeafText.place_right(label, end, px)


static func set_kind(label: Label, px: Variant, font: Font) -> void:
	if px is StringName or px is String:
		UiTypography.apply(label, StringName(px))
	else:
		label.add_theme_font_size_override("font_size", UiTypography.resolve(int(px)))
	label.add_theme_font_override("font", font)


static func fitted(name: String, font: Font, px: Variant, room: float) -> String:
	return LeagueColumns.fit_name(name, font, px, maxf(room, 40.0))


static func name_zone(club: String, label: Label) -> Dictionary:
	if club == "" or label.text == "":
		return {}
	var px := label.get_theme_font_size("font_size")
	var font: Font = label.get_theme_font("font")
	var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return {"club_id": club, "rect": Rect2(label.position.x, label.position.y, maxf(w, 12.0),
		float(px) + 4.0)}
