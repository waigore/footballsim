class_name EuropeStageEntrantView
extends RefCounted


static func paint(root: Control, rect: Rect2, item: Dictionary) -> void:
	var row: Dictionary = item["row"]
	var tail := "P%d · %s" % [int(row.get("band", 3)), str(row.get("source", ""))]
	var tail_role: Variant = EuropeChromeParts.ENTRANT_TAIL_SIZE
	var tail_font: Font = UiTypography.font(EuropeChromeParts.ENTRANT_TAIL_SIZE)
	var tail_cap: float = maxf(rect.size.x * 0.42, 40.0)
	var fitted_tail: String = WikiText.fit(tail_font, tail, tail_role, tail_cap)
	var tail_w: float = InterestNames.width(tail_font, fitted_tail, tail_role)
	var assoc_w: float = clampf(rect.size.x * 0.08, 32.0, 48.0)
	var tail_x: float = maxf(rect.end.x - tail_w, rect.position.x)
	var assoc_x: float = maxf(tail_x - 8.0 - assoc_w, rect.position.x)
	var line := rect.size.y * 0.5 + 4.0
	var club := str(row.get("name", ""))
	var flag_box := EntityLabel.icon_size(rect.size.y)
	var name_x := rect.position.x
	var gap: float = EntityLabel.flag_at(root, 0, Vector2(name_x, rect.position.y + line
		- float(UiTypography.size(EuropeChromeParts.ENTRANT_NAME_SIZE)) * 1.1),
		flag_box.y,
		EntityLabel.club_flag(str(row.get("club", ""))))
	EntityLabel.settle_flags(root, 1 if gap > 0.0 else 0)
	name_x += gap
	var room: float = maxf(assoc_x - 8.0 - name_x, 40.0)
	var name := root.get_node("Text") as Label
	WikiText.fill(name, LeagueColumns.fit_name(club,
		UiTypography.font(EuropeChromeParts.ENTRANT_NAME_SIZE),
		EuropeChromeParts.ENTRANT_NAME_SIZE, room), Vector2(name_x,
		rect.position.y + line), room)
	name.visible = true
	var assoc := root.get_node("Assoc") as Label
	WikiText.fill(assoc, str(row.get("association", "")),
		Vector2(assoc_x, rect.position.y + line), assoc_w)
	assoc.visible = true
	var tail_node := root.get_node("Tail") as Label
	tail_node.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if str(row.get("kind", "")) == "cup" else UiTheme.color(&"soft"))
	WikiText.right(tail_node, fitted_tail, rect.end.x, rect.position.y + line)
	tail_node.visible = true
	root.visible = true
