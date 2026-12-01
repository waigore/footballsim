class_name EuropeStageBoard
extends Control

const CHIP_SIZE := 10
const TAB_ON_SIZE := 10
const TAB_OFF_SIZE := 9
const COL_SIZE := 10
const COL_DATE_SIZE := 8
const GROUP_SIZE := 10
const NOTE_SIZE := 12
const TIE_NAME_SIZE := 11
const TIE_TAIL_SIZE := 8
const TIE_CHIP_SIZE := 8
const ENTRANT_NAME_SIZE := 11
const ENTRANT_TAIL_SIZE := 9
const TABLE_ROW_SIZE := 9
const TABLE_NAME_SIZE := 11
const TABLE_HEAD_SIZE := 8
const RISE := 5.0

var names: InterestNames = null
var view := {}

var _chips: Array = []
var _tabs: Array = []
var _cols: Array = []
var _groups: Array = []
var _notes: Array = []
var _ties: Array = []
var _entrants: Array = []
var _table: Array = []


func _init() -> void:
	name = "EuropeStageBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := {"chip": 0, "tab": 0, "col": 0, "group": 0, "note": 0, "tie": 0,
		"entrant": 0, "table": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if LeagueEuropeTable.KINDS.has(kind):
			_table_at(used["table"], rect, item)
			used["table"] += 1
			continue
		match kind:
			"chip":
				_chip_at(used["chip"], rect, item)
				used["chip"] += 1
			"tab":
				_tab_at(used["tab"], rect, item)
				used["tab"] += 1
			"eu_col":
				_col_at(used["col"], rect, item)
				used["col"] += 1
			"eu_group":
				_group_at(used["group"], rect, item)
				used["group"] += 1
			"note":
				_note_at(used["note"], rect, item)
				used["note"] += 1
			"eu_tie":
				_tie_at(used["tie"], rect, item)
				used["tie"] += 1
			"eu_entrant":
				_entrant_at(used["entrant"], rect, item)
				used["entrant"] += 1
	_hide_from(_chips, used["chip"])
	_hide_from(_tabs, used["tab"])
	_hide_from(_cols, used["col"])
	_hide_from(_groups, used["group"])
	_hide_from(_notes, used["note"])
	_hide_from(_ties, used["tie"])
	_hide_from(_entrants, used["entrant"])
	_hide_from(_table, used["table"])


func _chip_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _chip(index)
	panel.position = rect.position
	panel.size = rect.size
	var on := bool(item.get("selected", false))
	WikiText.style_panel(panel,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel"), 5,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color",
		UiTheme.color(&"ink") if on else UiTheme.color(&"soft"))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + RISE)
	panel.visible = true


func _tab_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _tab(index)
	panel.position = rect.position
	panel.size = rect.size
	var on := bool(item.get("selected", false))
	WikiText.style_panel(panel,
		UiTheme.color(&"panel_light") if on else UiTheme.color(&"panel"), 5,
		UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color",
		UiTheme.color(&"text") if on else UiTheme.color(&"dim"))
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(
		TAB_ON_SIZE if on else TAB_OFF_SIZE))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + RISE)
	panel.visible = true


func _col_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var root := _col(index)
	var round: Dictionary = item["round"]
	var title := root.get_node("Title") as Label
	WikiText.fill_color(title, UiTheme.color(&"gold"))
	WikiText.fill(title, str(round.get("title", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	var date := root.get_node("Date") as Label
	var label := FixtureCalendar.day_label(str(round.get("date", "")))
	date.visible = label != ""
	if label != "":
		WikiText.fill_color(date, UiTheme.color(&"dim"))
		WikiText.fill(date, label, Vector2(rect.position.x, rect.position.y + 22.0),
			maxf(rect.size.x, 0.0))
	root.visible = true


func _group_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _group(index)
	WikiText.fill_color(label, UiTheme.color(&"gold"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	label.visible = true


func _note_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _note(index)
	WikiText.fill_color(label, UiTheme.color(&"soft"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	label.visible = true


func _entrant_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var row: Dictionary = item["row"]
	var name := _entrant(index)
	var tail := "P%d · %s" % [int(row.get("band", 3)), str(row.get("source", ""))]
	var tail_w := InterestNames.width(UiTheme.medium(), tail, ENTRANT_TAIL_SIZE)
	var room := maxf(rect.size.x - tail_w - 120.0, 120.0)
	var line := rect.size.y * 0.5 + 4.0
	var club := str(row.get("name", ""))
	WikiText.fill(name, LeagueColumns.fit_name(club, UiTheme.bold(), ENTRANT_NAME_SIZE, room),
		Vector2(rect.position.x, rect.position.y + line), room)
	name.visible = true
	var assoc := name.get_node("Assoc") as Label
	WikiText.fill(assoc, str(row.get("association", "")),
		Vector2(rect.position.x + room + 8.0, rect.position.y + line), 120.0)
	assoc.visible = true
	var tail_node := name.get_node("Tail") as Label
	tail_node.add_theme_color_override("font_color",
		UiTheme.color(&"gold") if str(row.get("kind", "")) == "cup" else UiTheme.color(&"soft"))
	WikiText.right(tail_node, tail, rect.end.x, rect.position.y + line)
	tail_node.visible = true


func _tie_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _tie(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var tie: Dictionary = item["tie"]
	var touch := bool(view.get("touch", false))
	var line := 18.0 if touch else 16.0
	var step := 20.0 if touch else 16.0
	for i in range(2):
		var side := "home" if i == 0 else "away"
		var club := str(tie.get(side, ""))
		var club_name := str(tie.get(side + "_name", club))
		var winner := str(tie.get("winner", "")) == club and club != ""
		var label := panel.get_node("Side%d" % i) as Label
		label.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if winner else UiTheme.color(&"text"))
		WikiText.fill(label, LeagueColumns.fit_name(club_name, UiTheme.bold(),
			TIE_NAME_SIZE, rect.size.x - 80.0), Vector2(8.0, line), maxf(rect.size.x - 80.0, 0.0))
		line += step
		if names != null and club != "":
			names.add(Rect2(rect.position.x + 8.0, rect.position.y + line - step - 11.0,
				maxf(rect.size.x - 80.0, 0.0), 13.0), club)
	var bottom := rect.size.y - 8.0
	var tail := panel.get_node("Tail") as Label
	var followed := not bool(tie.get("played", false)) and bool(tie.get("followed", false))
	var badge_text := LeagueEuropeTies.drop_label(tie.get("drop", {}))
	var badge_ink := UiTheme.color(&"danger")
	if badge_text == "":
		badge_text = LeagueEuropeTies.arrival_label(tie.get("arrival", {}))
		badge_ink = UiTheme.color(&"uecl")
	if followed:
		tail.add_theme_color_override("font_color", UiTheme.color(&"ink"))
		WikiText.right(tail, "FOLLOWED", rect.size.x - 8.0, bottom)
	elif badge_text != "":
		tail.add_theme_color_override("font_color", badge_ink)
		WikiText.right(tail, badge_text, rect.size.x - 8.0, bottom)
	else:
		var status := LeagueEuropeStage._status(tie)
		tail.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if status == "▶" else UiTheme.color(&"dim"))
		WikiText.right(tail, status, rect.size.x - 8.0, bottom)
	var agg := panel.get_node("Agg") as Label
	agg.visible = not followed
	if agg.visible:
		var legs := LeagueEuropeStage._legs(tie)
		var total := str(tie.get("agg", "—"))
		WikiText.fill(agg, ("AGG " + total + "  ·  " + legs) if legs != "" else "AGG " + total,
			Vector2(8.0, bottom), maxf(rect.size.x - 90.0, 0.0))
	panel.visible = true


func _table_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _table_row(index)
	panel.position = rect.position
	panel.size = rect.size
	var kind := str(item.get("kind", ""))
	panel.get_node("Accent").visible = kind == "eu_row"
	if kind == "eu_row":
		var row: Dictionary = item["row"]
		var accent := panel.get_node("Accent") as ColorRect
		accent.position = Vector2(0.0, 2.0)
		accent.size = Vector2(3.0, maxf(rect.size.y - 4.0, 0.0))
		accent.color = LeagueChrome.zone_color(str(item.get("zone", "")))
		var rig := LeagueColumns.of(rect, LeagueColumns.COMPACT_COLS,
			LeagueEuropeTable.MIN_CLUB_W)
		var y := rect.size.y * 0.5 + 4.0
		var pos := panel.get_node("Pos") as Label
		WikiText.fill(pos, "%d" % int(row.get("position", 0)),
			Vector2(float(rig["pos_x"]), y), 40.0)
		var club := panel.get_node("Club") as Label
		var club_name := LeagueColumns.club_label(row)
		WikiText.fill(club, LeagueColumns.fit_name(club_name, UiTheme.bold(),
			TABLE_NAME_SIZE, float(rig["club_w"])), Vector2(float(rig["club_x"]), y),
			float(rig["club_w"]))
		club.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if bool(item.get("interested", false)) else UiTheme.color(&"text"))
		_hide_columns(panel, "Col", rig["cols"].size())
		for j in range((rig["cols"] as Array).size()):
			var col: Dictionary = (rig["cols"] as Array)[j]
			var cell := panel.get_node("Col%d" % j) as Label
			var key := str(col["key"])
			var points := key == "points"
			cell.add_theme_color_override("font_color",
				UiTheme.color(&"text") if points else UiTheme.color(&"soft"))
			WikiText.right(cell, LeagueColumns.text(row, key), float(col["right"]), y)
			cell.visible = true
	elif kind == "eu_head":
		var rig := LeagueColumns.of(rect, LeagueColumns.COMPACT_COLS,
			LeagueEuropeTable.MIN_CLUB_W)
		var y := rect.size.y * 0.5 + 4.0
		WikiText.fill(panel.get_node("Pos") as Label, "#", Vector2(float(rig["pos_x"]), y),
			40.0)
		WikiText.fill(panel.get_node("Club") as Label, "CLUB",
			Vector2(float(rig["club_x"]), y), float(rig["club_w"]))
		_hide_columns(panel, "Col", rig["cols"].size())
		for j in range((rig["cols"] as Array).size()):
			var col: Dictionary = (rig["cols"] as Array)[j]
			var cell := panel.get_node("Col%d" % j) as Label
			WikiText.right(cell, str(col["label"]), float(col["right"]), y)
			cell.visible = true
	_hide_columns(panel, "Col", _shown_columns(panel))
	panel.visible = true


func _shown_columns(panel: Panel) -> int:
	var count := 0
	for child in panel.get_children():
		if str(child.name).begins_with("Col") and (child as Control).visible:
			count += 1
	return count


func _hide_columns(panel: Panel, prefix: String, keep: int) -> void:
	var i := 0
	for child in panel.get_children():
		if not str(child.name).begins_with(prefix):
			continue
		(child as Control).visible = i < keep
		i += 1


func _chip(index: int) -> Panel:
	return _pill(_chips, "Chip", index, CHIP_SIZE)


func _tab(index: int) -> Panel:
	return _pill(_tabs, "Tab", index, TAB_ON_SIZE)


func _pill(pool: Array, prefix: String, index: int, size: int) -> Panel:
	while pool.size() <= index:
		var panel := Panel.new()
		panel.name = "%s%d" % [prefix, pool.size()]
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(size), true,
			UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		pool.append(panel)
	return pool[index] as Panel


func _col(index: int) -> Control:
	while _cols.size() <= index:
		var root := Control.new()
		root.name = "Col%d" % _cols.size()
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(root, "Title", ChromeDensity.read_size(COL_SIZE), true,
			UiTheme.color(&"gold"))
		WikiText.label(root, "Date", ChromeDensity.read_size(COL_DATE_SIZE), false,
			UiTheme.color(&"dim"))
		add_child(root)
		_cols.append(root)
	return _cols[index] as Control


func _group(index: int) -> Label:
	while _groups.size() <= index:
		_groups.append(WikiText.label(self, "Group%d" % _groups.size(),
			ChromeDensity.read_size(GROUP_SIZE), true, UiTheme.color(&"gold")))
	return _groups[index] as Label


func _note(index: int) -> Label:
	while _notes.size() <= index:
		_notes.append(WikiText.label(self, "Note%d" % _notes.size(),
			ChromeDensity.read_size(NOTE_SIZE), false, UiTheme.color(&"soft")))
	return _notes[index] as Label


func _tie(index: int) -> Panel:
	while _ties.size() <= index:
		var panel := Panel.new()
		panel.name = "Tie%d" % _ties.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		for i in range(2):
			WikiText.label(panel, "Side%d" % i, ChromeDensity.read_size(TIE_NAME_SIZE), true,
				UiTheme.color(&"text"))
		WikiText.label(panel, "Agg", ChromeDensity.read_size(TIE_TAIL_SIZE), false,
			UiTheme.color(&"soft"))
		WikiText.label(panel, "Tail", ChromeDensity.read_size(TIE_TAIL_SIZE), true,
			UiTheme.color(&"dim"))
		add_child(panel)
		_ties.append(panel)
	return _ties[index] as Panel


func _entrant(index: int) -> Label:
	while _entrants.size() <= index:
		var label := WikiText.label(self, "Entrant%d" % _entrants.size(),
			ChromeDensity.read_size(ENTRANT_NAME_SIZE), true, UiTheme.color(&"text"))
		WikiText.label(label, "Assoc", ChromeDensity.read_size(ENTRANT_TAIL_SIZE), false,
			UiTheme.color(&"dim"))
		WikiText.label(label, "Tail", ChromeDensity.read_size(ENTRANT_TAIL_SIZE), false,
			UiTheme.color(&"soft"))
		_entrants.append(label)
	return _entrants[index] as Label


func _table_row(index: int) -> Panel:
	while _table.size() <= index:
		var panel := Panel.new()
		panel.name = "Table%d" % _table.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var accent := ColorRect.new()
		accent.name = "Accent"
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(accent)
		WikiText.label(panel, "Pos", ChromeDensity.read_size(TABLE_ROW_SIZE), false,
			UiTheme.color(&"dim"))
		WikiText.label(panel, "Club", ChromeDensity.read_size(TABLE_NAME_SIZE), true,
			UiTheme.color(&"text"))
		for j in range(10):
			WikiText.label(panel, "Col%d" % j, ChromeDensity.read_size(TABLE_ROW_SIZE), false,
				UiTheme.color(&"soft"))
		add_child(panel)
		_table.append(panel)
	return _table[index] as Panel


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false
