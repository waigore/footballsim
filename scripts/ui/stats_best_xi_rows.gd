class_name StatsBestXiRows
extends RefCounted


const POS_SIZE := &"label"
const RATING_SIZE := &"lead"
const NAME_SIZE := &"body"
const CLUB_SIZE := &"caption"
const ROW_POS_SIZE := &"label"
const PITCH_RADIUS := 10
const CARD_PAD := 10.0
const CARD_RADIUS := 8
const ROW_POS_W := 44.0
const FLAG_LEAD := 6.0
const STACK_AIR := 3.0
const ROW_INSET := 4.0
const AIR := 4.0


static func make_frame(board: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "BestFrame%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.visible = false
	board.add_child(panel)
	return {"panel": panel}


static func frame_at(node: Dictionary, rect: Rect2) -> void:
	var panel: Panel = node["panel"] as Panel
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel_light"), PITCH_RADIUS,
			UiTheme.color(&"border")))


static func make_card(board: Control, index: int) -> Dictionary:
	var panel := Panel.new()
	panel.name = "BestCard%d" % index
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(panel)
	return {
		"panel": panel,
		"pos": WikiText.label(panel, "Pos", POS_SIZE, true, UiTheme.color(&"gold")),
		"rating": WikiText.label(panel, "Rating", RATING_SIZE, true,
			UiTheme.color(&"gold")),
		"name": WikiText.label(panel, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"club": WikiText.label(panel, "Club", CLUB_SIZE, false, UiTheme.color(&"dim")),
		"output": WikiText.label(panel, "Output", CLUB_SIZE, true, UiTheme.color(&"soft")),
	}


static func make_row(board: Control, index: int) -> Dictionary:
	var root := Control.new()
	root.name = "BestRow%d" % index
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(root)
	return {
		"root": root,
		"pos": WikiText.label(root, "Pos", ROW_POS_SIZE, true, UiTheme.color(&"gold")),
		"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
		"value": WikiText.label(root, "Value", RATING_SIZE, true, UiTheme.color(&"gold")),
		"club": WikiText.label(root, "Club", CLUB_SIZE, false, UiTheme.color(&"dim")),
	}


static func card_at(node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var panel: Panel = node["panel"] as Panel
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), CARD_RADIUS, UiTheme.color(&"border")))
	var row: Dictionary = item.get("row", {})
	var room := maxf(rect.size.x - CARD_PAD * 2.0, 0.0)
	var labels: Array = [node["pos"], node["rating"], node["name"], node["club"],
		node["output"]]
	if bool(item.get("placeholder", false)):
		for raw in labels:
			(raw as Label).visible = false
		var pos: Label = node["pos"] as Label
		pos.visible = true
		WikiText.center(pos, "—", rect.size.x * 0.5, rect.size.y * 0.5 + 4.0)
		WikiText.fill_color(pos, UiTheme.color(&"dim"))
		EntityLabel.settle_flags(panel, 0)
		return
	var pos_font: Font = UiTypography.font(POS_SIZE)
	var name_font: Font = UiTypography.font(NAME_SIZE)
	var pair := ChromeRhythm.stack_baselines(rect.size.y, CARD_PAD, name_font, NAME_SIZE,
		CLUB_SIZE, STACK_AIR)
	var first := maxf(float(pair[0]) - 15.0, CARD_PAD + ChromeRhythm.ascent(pos_font,
		POS_SIZE))
	for raw in labels:
		(raw as Label).visible = true
	WikiText.fill(node["pos"] as Label, str(row.get("position", "")),
		Vector2(CARD_PAD, first), room * 0.5)
	WikiText.right(node["rating"] as Label, str(item.get("rating", "")),
		rect.size.x - CARD_PAD, first)
	var name_label: Label = node["name"] as Label
	WikiText.fill(name_label, WikiText.fit(name_font, str(row.get("name", "")),
		NAME_SIZE, room), Vector2(CARD_PAD, float(pair[0])), room)
	WikiText.fill_color(name_label, UiTheme.color(&"gold")
		if bool(row.get("starred", false)) else UiTheme.color(&"text"))
	var third := float(pair[1]) + 14.0
	var output_text := str(item.get("output", ""))
	var output_label: Label = node["output"] as Label
	WikiText.right(output_label, output_text, rect.size.x - CARD_PAD,
		ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(CLUB_SIZE), CLUB_SIZE))
	var output_w: float = WikiText.width(output_label.get_theme_font("font"), output_text,
		CLUB_SIZE)
	var cursor := CARD_PAD
	var tex: Texture2D = EntityLabel.club_flag(str(row.get("club_id", "")))
	var flag_h: float = clampf(float(UiTypography.size(CLUB_SIZE)) + 1.0, 9.0, 14.0)
	if tex != null:
		cursor += EntityLabel.flag_at(panel, 0, Vector2(cursor, third - flag_h - 1.0),
			flag_h, tex) + FLAG_LEAD
	EntityLabel.settle_flags(panel, 1 if tex != null else 0)
	var club_room := maxf(room - (cursor - CARD_PAD) - output_w - 8.0, 20.0)
	WikiText.fill(node["club"] as Label, WikiText.fit(
		(node["club"] as Label).get_theme_font("font"), str(row.get("club_name", "")),
		CLUB_SIZE, club_room), Vector2(cursor, third), club_room)


static func row_at(node: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var root: Control = node["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item.get("row", {})
	var labels: Array = [node["pos"], node["name"], node["value"], node["club"]]
	if bool(item.get("placeholder", false)):
		for raw in labels:
			(raw as Label).visible = false
		var pos: Label = node["pos"] as Label
		pos.visible = true
		WikiText.fill(pos, "—", Vector2(0.0, rect.size.y * 0.5 + 4.0), ROW_POS_W)
		WikiText.fill_color(pos, UiTheme.color(&"dim"))
		EntityLabel.settle_flags(root, 0)
		return
	for raw in labels:
		(raw as Label).visible = true
	var value_text := str(item.get("value", ""))
	var value_label: Label = node["value"] as Label
	var value_w: float = WikiText.width(value_label.get_theme_font("font"), value_text,
		RATING_SIZE)
	var two := ChromeRhythm.stack_baselines(rect.size.y, ROW_INSET,
		UiTypography.font(NAME_SIZE), NAME_SIZE, CLUB_SIZE, STACK_AIR)
	var line1 := float(two[0])
	var line2 := float(two[1])
	WikiText.fill(node["pos"] as Label, str(row.get("position", "")),
		Vector2(0.0, line1), ROW_POS_W - 4.0)
	WikiText.right(value_label, value_text, rect.size.x, line1)
	var name_label: Label = node["name"] as Label
	var name_room := maxf(rect.size.x - ROW_POS_W - value_w - 8.0, 40.0)
	WikiText.fill(name_label, WikiText.fit(name_label.get_theme_font("font"),
		str(row.get("name", "")), NAME_SIZE, name_room), Vector2(ROW_POS_W, line1),
		name_room)
	WikiText.fill_color(name_label, UiTheme.color(&"gold")
		if bool(row.get("starred", false)) else UiTheme.color(&"text"))
	var cursor := ROW_POS_W
	var tex: Texture2D = EntityLabel.club_flag(str(row.get("club_id", "")))
	var flag_h: float = clampf(float(UiTypography.size(CLUB_SIZE)) + 1.0, 9.0, 14.0)
	if tex != null:
		cursor += EntityLabel.flag_at(root, 0, Vector2(cursor, line2 - flag_h - 1.0),
			flag_h, tex) + FLAG_LEAD
	EntityLabel.settle_flags(root, 1 if tex != null else 0)
	var club_room := maxf(rect.size.x - cursor, 24.0)
	WikiText.fill(node["club"] as Label, WikiText.fit(
		(node["club"] as Label).get_theme_font("font"), str(row.get("club_name", "")),
		CLUB_SIZE, club_room), Vector2(cursor, line2), club_room)
