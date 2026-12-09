class_name EuropeStageEntrantView
extends RefCounted


static func paint(root: Control, rect: Rect2, item: Dictionary) -> void:
	var row: Dictionary = item["row"]
	var tail := "P%d · %s" % [int(row.get("band", 3)), str(row.get("source", ""))]
	var tail_w := InterestNames.width(UiTheme.medium(), tail, EuropeChromeParts.ENTRANT_TAIL_SIZE)
	var room := maxf(rect.size.x - tail_w - 120.0, 120.0)
	var line := rect.size.y * 0.5 + 4.0
	var club := str(row.get("name", ""))
	var flag_box := EntityLabel.icon_size(rect.size.y)
	var name_x := rect.position.x
	var gap: float = EntityLabel.flag_at(root, 0, Vector2(name_x, rect.position.y + line
		- float(EuropeChromeParts.ENTRANT_NAME_SIZE) * 1.1), flag_box.y,
		EntityLabel.club_flag(str(row.get("club", ""))))
	EntityLabel.settle_flags(root, 1 if gap > 0.0 else 0)
	name_x += gap
	room = maxf(room - gap, 80.0)
	var name := root.get_node("Text") as Label
	WikiText.fill(name, LeagueColumns.fit_name(club, UiTheme.bold(),
		EuropeChromeParts.ENTRANT_NAME_SIZE, room), Vector2(name_x,
		rect.position.y + line), room)
	name.visible = true
	var assoc := root.get_node("Assoc") as Label
	WikiText.fill(assoc, str(row.get("association", "")),
		Vector2(name_x + room + 8.0, rect.position.y + line), 120.0)
	assoc.visible = true
	var tail_node := root.get_node("Tail") as Label
	tail_node.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if str(row.get("kind", "")) == "cup" else UiTheme.color(&"soft"))
	WikiText.right(tail_node, tail, rect.end.x, rect.position.y + line)
	tail_node.visible = true
	root.visible = true
