class_name SearchOverlaySkin
extends RefCounted


const VISIBLE_CAP := EntitySearch.CAP

const TYPE_TAGS := {
	EntitySearch.CLUB: "CL", EntitySearch.PLAYER: "PL", EntitySearch.MANAGER: "MG",
	EntitySearch.LEAGUE: "LG", EntitySearch.CUP: "CU",
}


static func fill_style(colour: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	return box


static func plate(fill: Color, radius: int, edge: Color = Color(0, 0, 0, 0),
		weight: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if weight > 0:
		box.border_color = edge
		box.set_border_width_all(weight)
	return box


static func ring(colour: Color, weight: int, radius: int = 7) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.set_corner_radius_all(radius)
	box.border_color = colour
	box.set_border_width_all(weight)
	return box


static func row_h(touch_rows: bool) -> float:
	return SearchBand.row_h(touch_rows)


static func list_height(count: int, touch_rows: bool) -> float:
	var shown: int = mini(maxi(count, 1), VISIBLE_CAP)
	return SearchBand.PAD * 2.0 + SearchBand.chips_h(touch_rows) \
		+ float(shown) * row_h(touch_rows) + float(maxi(shown - 1, 0)) * SearchBand.GAP


static func type_ink(kind: String) -> Color:
	if kind == EntitySearch.CLUB:
		return UiTheme.color(&"gold")
	if kind == EntitySearch.PLAYER:
		return Color(0.82, 0.88, 0.92)
	if kind == EntitySearch.MANAGER:
		return UiTheme.color(&"live")
	if kind == EntitySearch.LEAGUE:
		return Color(0.55, 0.72, 0.92)
	return Color(0.93, 0.68, 0.34)
