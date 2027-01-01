class_name StatsBoardRows
extends RefCounted


const DAY_TITLE_SIZE := &"meta"
const DAY_LABEL_SIZE := &"caption"
const DAY_MARK_SIZE := &"caption"
const RANK_SIZE := &"caption"
const NAME_SIZE := &"body"
const CLUB_SIZE := &"caption"
const VALUE_SIZE := &"lead"
const HUB_HEAD_SIZE := &"label"
const DAY_RADIUS := 6
const LEADER_H := 23.0


static func make_day(board: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "Day%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), DAY_RADIUS, UiTheme.color(&"border")))
	board.add_child(panel)
	return {
		"panel": panel,
		"title": WikiText.label(panel, "Title", DAY_TITLE_SIZE, true, UiTheme.color(&"text")),
		"label": WikiText.label(panel, "Label", DAY_LABEL_SIZE, false, UiTheme.color(&"dim")),
		"marks": WikiText.label(panel, "Marks", DAY_MARK_SIZE, true, UiTheme.color(&"gold")),
		"count": WikiText.label(panel, "Count", DAY_MARK_SIZE, true, UiTheme.color(&"gold")),
	}


static func make_leader(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "Leader%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	return {
		"root": root,
		"rank": WikiText.label(root, "Rank", RANK_SIZE, false, UiTheme.color(&"dim")),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"club": WikiText.label(root, "Club", CLUB_SIZE, false, UiTheme.color(&"dim")),
		"value": WikiText.label(root, "Value", VALUE_SIZE, true, UiTheme.color(&"gold")),
	}


static func make_hub_head(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "HubHead%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	var rule := ColorRect.new()
	rule.name = "Rule"
	rule.color = UiTheme.color(&"border")
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(rule)
	return {
		"root": root, "rule": rule,
		"rank": WikiText.label(root, "Rank", HUB_HEAD_SIZE, true, UiTheme.color(&"dim")),
		"name": WikiText.label(root, "Name", HUB_HEAD_SIZE, true, UiTheme.color(&"dim")),
		"value": WikiText.label(root, "Value", HUB_HEAD_SIZE, true, UiTheme.color(&"dim")),
		"pct": WikiText.label(root, "Pct", HUB_HEAD_SIZE, true, UiTheme.color(&"dim")),
	}


static func make_hub_row(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "HubRow%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	return {
		"root": root, "mark": BoardPool.make_mark(root, "Focus"),
		"rank": WikiText.label(root, "Rank", RANK_SIZE, false, UiTheme.color(&"dim")),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"sub": WikiText.label(root, "Sub", CLUB_SIZE, false, UiTheme.color(&"dim")),
		"value": WikiText.label(root, "Value", VALUE_SIZE, true, UiTheme.color(&"gold")),
		"pct": WikiText.label(root, "Pct", RANK_SIZE, false, UiTheme.color(&"soft")),
	}


static func day_at(day: Dictionary, rect: Rect2, row: Dictionary) -> void:
	var panel: Panel = day["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var base := 16.0 + lift(rect, LeagueExtra.ROW_H)
	var title: Label = day["title"]
	WikiText.fill(title, "MATCHDAY %d" % int(row.get("matchday", 1)), Vector2(12.0, base), 112.0)
	var label: Label = day["label"]
	WikiText.fill(label, str(row.get("label", row.get("date", ""))), Vector2(132.0, base), 110.0)
	var count: Label = day["count"]
	var count_text := "%d RESULTS" % int(row.get("played", 0))
	var count_font: Font = count.get_theme_font("font")
	var count_px: int = count.get_theme_font_size("font_size")
	var count_w: float = maxf(76.0, count_font.get_string_size(count_text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, count_px).x + 8.0)
	WikiText.right(count, count_text, rect.size.x - 10.0, base)
	var marks: Label = day["marks"]
	var leagues: Array = row.get("leagues", [])
	var marks_room: float = maxf(rect.size.x - 10.0 - count_w - 250.0, 0.0)
	if leagues.is_empty() or marks_room < 24.0:
		marks.visible = false
		return
	marks.visible = true
	var marks_font: Font = marks.get_theme_font("font")
	WikiText.fill(marks, WikiText.fit(marks_font, _league_marks(leagues), DAY_MARK_SIZE,
		marks_room), Vector2(250.0, base), marks_room)


static func leader_at(leader: Dictionary, rect: Rect2, row: Dictionary, rank: int) -> void:
	var root: Control = leader["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var base := 15.0 + lift(rect, LEADER_H)
	var bands := leader_bands(rect.size.x)
	var name_x := float(bands["name_x"])
	var name_w := float(bands["name_w"])
	var rank_label: Label = leader["rank"]
	WikiText.fill(rank_label, "%d" % rank, Vector2(0.0, base), float(bands["rank_w"]))
	var name_label: Label = leader["name"]
	var name_text := str(row.get("name", ""))
	var name_font: Font = name_label.get_theme_font("font")
	WikiText.fill(name_label, WikiText.fit(name_font, name_text, NAME_SIZE, name_w),
		Vector2(name_x, base), name_w)
	WikiText.fill_color(name_label,
		UiTheme.color(&"gold") if bool(row.get("starred", false)) else UiTheme.color(&"text"))
	var club_line := "%s  ·  %s" % [str(row.get("club_name", row.get("abbr", ""))),
		competition_short(str(row.get("competition_id", "")))]
	var club_x := float(bands["club_x"])
	var club_room := float(bands["club_w"])
	var flag: Texture2D = EntityLabel.club_flag(str(row.get("club_id", "")))
	var flag_gap: float = EntityLabel.flag_at(root, 0, Vector2(club_x, base
		- float(CLUB_SIZE) * 1.2), float(CLUB_SIZE), flag)
	EntityLabel.settle_flags(root, 1 if flag != null else 0)
	club_x += flag_gap
	club_room = maxf(club_room - flag_gap, 40.0)
	var club: Label = leader["club"]
	WikiText.fill(club, WikiText.fit(club.get_theme_font("font"), club_line, CLUB_SIZE,
		club_room), Vector2(club_x, base), maxf(club_room, 0.0))
	WikiText.right(leader["value"] as Label,
		str(int(row.get("stat_value", row.get("goals", 0)))),
		float(bands["value_right"]), base)


static func hub_head_at(head: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = head["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var rule: ColorRect = head["rule"]
	rule.position = Vector2(0.0, rect.size.y - 1.0)
	rule.size = Vector2(rect.size.x, 1.0)
	var player := str(item.get("name_label", "")) == "PLAYER"
	var bands := _hub_bands(rect.size.x, player)
	var base: float = rect.size.y * 0.5 + 4.0
	WikiText.fill(head["rank"] as Label, "#", Vector2(0.0, base), 22.0)
	WikiText.fill(head["name"] as Label, str(item.get("name_label", "")),
		Vector2(float(bands["name_x"]), base), float(bands["name_w"]))
	WikiText.right(head["value"] as Label, str(item.get("value_label", "")),
		float(bands["value_right"]), base)
	WikiText.right(head["pct"] as Label, "PCT", float(bands["pct_right"]), base)


static func hub_row_at(row_node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = row_node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item["row"]
	var player := bool(item.get("player", false))
	var bands := _hub_bands(rect.size.x, player)
	var focus := bool(row.get("focus", false))
	var mark: Panel = row_node["mark"] as Panel
	mark.visible = focus
	if focus:
		BoardPool.mark_at(mark, Vector2(float(bands["dot_cx"]), rect.size.y * 0.5), true)
	var flag: Texture2D = item.get("flag", null) as Texture2D
	if player:
		EntityLabel.settle_flags(root, 0)
	else:
		var flag_h := float(UiTypography.size(CLUB_SIZE))
		EntityLabel.flag_at(root, 0,
			Vector2(float(bands["flag_x"]), rect.size.y * 0.5 - flag_h * 0.5), flag_h, flag)
		EntityLabel.settle_flags(root, 1 if flag != null else 0)
	var value_label: Label = row_node["value"] as Label
	var value_text := str(row.get("value_text", ""))
	var value_w: float = WikiText.width(value_label.get_theme_font("font"), value_text,
		VALUE_SIZE)
	var name_x := float(bands["name_x"])
	var name_w: float = maxf(float(bands["value_right"]) - value_w - 8.0 - name_x, 40.0)
	var center: float = rect.size.y * 0.5 + 4.0
	WikiText.fill(row_node["rank"] as Label, "%d" % int(row.get("rank", 0)),
		Vector2(0.0, center), float(bands["rank_w"]))
	WikiText.fill_color(row_node["rank"] as Label,
		UiTheme.color(&"gold") if focus else UiTheme.color(&"dim"))
	var name_label: Label = row_node["name"] as Label
	var name_text := str(row.get("name", ""))
	var sub: Label = row_node["sub"] as Label
	if player:
		var line1: float = rect.size.y * 0.44
		var line2: float = line1 + (15.0 if rect.size.y >= 40.0 else 14.0)
		WikiText.fill(name_label, WikiText.fit(name_label.get_theme_font("font"), name_text,
			NAME_SIZE, name_w), Vector2(name_x, line1), name_w)
		sub.visible = true
		var club_line := str(row.get("club_name", ""))
		if club_line == "":
			club_line = str(row.get("abbr", ""))
		WikiText.fill(sub, WikiText.fit(sub.get_theme_font("font"), club_line, CLUB_SIZE,
			name_w), Vector2(name_x, line2), name_w)
	else:
		sub.visible = false
		WikiText.fill(name_label, WikiText.fit(name_label.get_theme_font("font"), name_text,
			NAME_SIZE, name_w), Vector2(name_x, center), name_w)
	WikiText.fill_color(name_label,
		UiTheme.color(&"gold") if focus else UiTheme.color(&"text"))
	WikiText.right(value_label, value_text, float(bands["value_right"]), center)
	WikiText.right(row_node["pct"] as Label, str(row.get("pct_text", "")),
		float(bands["pct_right"]), center)


static func leader_bands(cell_w: float) -> Dictionary:
	var name_w: float = clampf(cell_w * 0.44, 140.0, 236.0)
	var club_x: float = 24.0 + name_w + 8.0
	return {"rank_w": 24.0, "name_x": 24.0, "name_w": name_w, "club_x": club_x,
		"club_w": maxf(cell_w - club_x - 40.0, 40.0), "value_right": cell_w - 10.0}


static func lift(rect: Rect2, base_h: float) -> float:
	return maxf(rect.size.y - base_h, 0.0) * 0.5


static func competition_short(competition_id: String) -> String:
	var row := PLRepository.shared().competition(competition_id)
	return str(row.get("short_name", competition_id))


static func _league_marks(leagues: Array) -> String:
	var out: Array = []
	for cid in leagues:
		out.append(competition_short(str(cid)))
	return "  ·  ".join(PackedStringArray(out))


static func _hub_bands(width: float, player: bool) -> Dictionary:
	var pct_right := width - 8.0
	var value_right := pct_right - 44.0
	var name_x := 44.0 if player else 66.0
	return {"rank_w": 22.0, "dot_cx": 34.0, "flag_x": 44.0, "name_x": name_x,
		"name_w": maxf(value_right - 80.0 - 8.0 - name_x, 40.0),
		"value_right": value_right, "pct_right": pct_right}
