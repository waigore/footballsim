class_name EuropeStageTableView
extends RefCounted


static func paint(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.position = rect.position
	panel.size = rect.size
	panel.visible = true
	var kind := str(item.get("kind", ""))
	panel.get_node("Accent").visible = kind == "eu_row"
	if kind == "eu_row":
		_row(panel, rect, item)
	elif kind == "eu_head":
		_head(panel, rect)
	_hide_columns(panel, "Col", _shown_columns(panel))


static func _row(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	var row: Dictionary = item["row"]
	var accent := panel.get_node("Accent") as ColorRect
	accent.position = Vector2(0.0, 2.0)
	accent.size = Vector2(3.0, maxf(rect.size.y - 4.0, 0.0))
	accent.color = LeagueChrome.zone_color(str(item.get("zone", "")))
	var rig := LeagueColumns.of(Rect2(Vector2.ZERO, rect.size), LeagueColumns.COMPACT_COLS,
		LeagueEuropeTable.MIN_CLUB_W)
	var y: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(),
		EuropeChromeParts.TABLE_ROW_SIZE)
	var name_y: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(),
		EuropeChromeParts.TABLE_NAME_SIZE)
	var pos := panel.get_node("Pos") as Label
	pos.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(EuropeChromeParts.TABLE_ROW_SIZE))
	WikiText.fill(pos, "%d" % int(row.get("position", 0)), Vector2(float(rig["pos_x"]), y), 40.0)
	var club := panel.get_node("Club") as Label
	club.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(EuropeChromeParts.TABLE_NAME_SIZE))
	var club_name := LeagueColumns.club_label(row)
	var club_x := float(rig["club_x"])
	var club_w := float(rig["club_w"])
	var flag_box := EntityLabel.icon_size(rect.size.y)
	var gap: float = EntityLabel.flag_at(panel, 0, Vector2(club_x, name_y
		- float(EuropeChromeParts.TABLE_NAME_SIZE) * 1.1), flag_box.y,
		EntityLabel.club_flag(str(row.get("club_id", ""))))
	EntityLabel.settle_flags(panel, 1 if gap > 0.0 else 0)
	club_x += gap
	club_w = maxf(club_w - gap, 40.0)
	WikiText.fill(club, LeagueColumns.fit_name(club_name, UiTheme.bold(),
		EuropeChromeParts.TABLE_NAME_SIZE, club_w),
		Vector2(club_x, name_y), club_w)
	club.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if bool(item.get("interested", false)) else UiTheme.color(&"text"))
	_hide_columns(panel, "Col", rig["cols"].size())
	for j in range((rig["cols"] as Array).size()):
		var col: Dictionary = (rig["cols"] as Array)[j]
		var cell := panel.get_node("Col%d" % j) as Label
		cell.add_theme_font_size_override("font_size",
			ChromeDensity.read_size(EuropeChromeParts.TABLE_ROW_SIZE))
		var key := str(col["key"])
		cell.add_theme_color_override("font_color",
			UiTheme.color(&"text") if key == "points" else UiTheme.color(&"soft"))
		WikiText.right(cell, LeagueColumns.text(row, key), float(col["right"]), y)
		cell.visible = true


static func _head(panel: Panel, rect: Rect2) -> void:
	var rig := LeagueColumns.of(Rect2(Vector2.ZERO, rect.size), LeagueColumns.COMPACT_COLS,
		LeagueEuropeTable.MIN_CLUB_W)
	var y: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.medium(),
		EuropeChromeParts.TABLE_ROW_SIZE)
	var name_y: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(),
		EuropeChromeParts.TABLE_NAME_SIZE)
	var pos := panel.get_node("Pos") as Label
	pos.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(EuropeChromeParts.TABLE_ROW_SIZE))
	WikiText.fill(pos, "#", Vector2(float(rig["pos_x"]), y), 40.0)
	var club := panel.get_node("Club") as Label
	club.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(EuropeChromeParts.TABLE_NAME_SIZE))
	WikiText.fill(club, "CLUB",
		Vector2(float(rig["club_x"]), name_y), float(rig["club_w"]))
	_hide_columns(panel, "Col", rig["cols"].size())
	for j in range((rig["cols"] as Array).size()):
		var col: Dictionary = (rig["cols"] as Array)[j]
		var cell := panel.get_node("Col%d" % j) as Label
		cell.add_theme_font_size_override("font_size",
			ChromeDensity.read_size(EuropeChromeParts.TABLE_ROW_SIZE))
		WikiText.right(cell, str(col["label"]), float(col["right"]), y)
		cell.visible = true


static func _shown_columns(panel: Panel) -> int:
	var count := 0
	for child in panel.get_children():
		if str(child.name).begins_with("Col") and (child as Control).visible:
			count += 1
	return count


static func _hide_columns(panel: Panel, prefix: String, keep: int) -> void:
	var i := 0
	for child in panel.get_children():
		if not str(child.name).begins_with(prefix):
			continue
		(child as Control).visible = i < keep
		i += 1
