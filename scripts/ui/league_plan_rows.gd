class_name LeaguePlanRows
extends RefCounted


static func clubs_x(rect: Rect2, kickoff: String, font: Font) -> float:
	if kickoff == "":
		return rect.position.x + LeagueBlock.INSET
	return rect.position.x + 8.0 + InterestNames.width(font, kickoff, 10) + 8.0


static func paint_table_row(c: CanvasItem, rect: Rect2, row: Dictionary, zone: String,
		places: Dictionary, interested: bool, fonts: Dictionary, names: InterestNames) -> void:
	if zone != "":
		c.draw_rect(Rect2(rect.position.x, rect.position.y + 2.0, 3.0, rect.size.y - 4.0),
			LeagueChrome.zone_color(zone))
	var bold: Font = fonts["bold"]
	var med: Font = fonts["med"]
	var y := rect.position.y + 14.0
	UiChrome.text(c, Vector2(float(places["pos_x"]), y), "%d" % int(row["position"]), 10,
		UiChrome.C_DIM, med)
	var label: String = LeagueColumns.fit_name(LeagueColumns.club_label(row), bold, 12,
		float(places["club_w"]))
	InterestNames.run(c, names, str(row["club_id"]), label, Vector2(float(places["club_x"]), y), 12,
		UiChrome.C_GOLD if interested else UiChrome.C_TEXT, bold)
	for col in places["cols"]:
		var key := str(col["key"])
		var points := key == "points"
		UiChrome.text_r(c, float(col["right"]), y, LeagueColumns.text(row, key),
			11 if points else 10, UiChrome.C_TEXT if points else UiChrome.C_SOFT,
			bold if points else med)
