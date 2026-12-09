class_name EuropeStageBoard
extends Control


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
var _ranks: Array = []
var sticky: StickyBand = null
var _scroll: Control = null


func _init() -> void:
	name = "EuropeStageBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_scroll = Control.new()
	_scroll.name = "Scrolling"
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_scroll)
	sticky = StickyBand.new(self)


func sync_sticky(scroll: float, hscroll: float) -> void:
	sticky.sync(scroll, hscroll, LeagueChrome.HEADER)


func sticky_rects() -> Array:
	return sticky.rects()


func settle(items: Array) -> void:
	sticky.clear()
	var used := {"chip": 0, "tab": 0, "col": 0, "group": 0, "note": 0, "tie": 0,
		"entrant": 0, "table": 0, "rank": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if LeagueEuropeTable.KINDS.has(kind):
			if kind == "eu_legend":
				_legend_at(used["note"], rect, item)
				used["note"] += 1
				continue
			if kind == "eu_head" and bool(item.get("sticky", false)):
				var panel := sticky.place(rect, float(item.get("table_end", rect.end.y)))
				EuropeStageTableView.paint(panel, rect, item)
				continue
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
			"eu_caption", "caption":
				_caption_at(used["note"], rect, item)
				used["note"] += 1
			"note":
				_note_at(used["note"], rect, item)
				used["note"] += 1
			"eu_tie":
				_tie_at(used["tie"], rect, item)
				used["tie"] += 1
			"eu_entrant":
				_entrant_at(used["entrant"], rect, item)
				used["entrant"] += 1
			"eu_rank":
				_rank_at(used["rank"], rect, item)
				used["rank"] += 1
	WikiNodePool.hide_tail(_chips, used["chip"])
	WikiNodePool.hide_tail(_tabs, used["tab"])
	WikiNodePool.hide_tail(_cols, used["col"])
	WikiNodePool.hide_tail(_groups, used["group"])
	WikiNodePool.hide_tail(_notes, used["note"])
	WikiNodePool.hide_tail(_ties, used["tie"])
	WikiNodePool.hide_tail(_entrants, used["entrant"])
	WikiNodePool.hide_tail(_table, used["table"])
	WikiNodePool.hide_tail(_ranks, used["rank"])
	sticky.settle()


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
		rect.size.y * 0.5 + EuropeChromeParts.RISE)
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
		EuropeChromeParts.TAB_ON_SIZE if on else EuropeChromeParts.TAB_OFF_SIZE))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + EuropeChromeParts.RISE)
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


func _legend_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _note(index)
	WikiText.fill_color(label, UiTheme.color(&"dim"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	label.visible = true


func _caption_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _note(index)
	WikiText.fill_color(label, UiTheme.color(&"gold"))
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	label.visible = true


func _entrant_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var row: Dictionary = item["row"]
	var root := _entrant(index)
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


func _tie_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _tie(index)
	panel.position = rect.position
	panel.size = rect.size
	EuropeStageTieView.paint(panel, rect, item, view, names)
	panel.visible = true


func _table_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _table_row(index)
	panel.position = rect.position
	panel.size = rect.size
	EuropeStageTableView.paint(panel, rect, item)
	panel.visible = true


func _rank_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var root := _rank(index)
	root.position = rect.position
	root.size = rect.size
	var row: Dictionary = item["row"]
	var special := str(row.get("special", ""))
	var line := rect.position.y + rect.size.y * 0.5 + 3.0
	var left := rect.position.x
	var fields := [
		"%02d" % int(row.get("rank", 0)),
		str(row.get("association", "")),
		"%.2f" % float(row.get("five_year", 0.0)),
		"%.2f" % float(row.get("this_season", 0.0)),
		str(int(row.get("places_now", 0))),
		str(int(row.get("places_next", 0))),
	]
	if special != "":
		fields[1] = "%s · %s" % [str(row.get("association", "")), special]
	var widths := [34.0, 140.0, 70.0, 70.0, 60.0, 60.0]
	var x := left
	for i in range(fields.size()):
		var cell := _rank_cell(root, i)
		WikiText.fill(cell, str(fields[i]), Vector2(x, line),
			maxf(float(widths[i]) - 4.0, 10.0))
		cell.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if i == 0 else UiTheme.color(&"text"))
		cell.visible = true
		x += float(widths[i])
	root.visible = true


func _chip(index: int) -> Panel:
	return WikiNodePool.borrow(_chips, _scroll, "Chip", index, EuropeChromeParts.chip) as Panel


func _tab(index: int) -> Panel:
	return WikiNodePool.borrow(_tabs, _scroll, "Tab", index, EuropeChromeParts.tab) as Panel


func _col(index: int) -> Control:
	return WikiNodePool.borrow(_cols, _scroll, "Col", index, EuropeChromeParts.col) as Control


func _group(index: int) -> Label:
	return WikiNodePool.borrow(_groups, _scroll, "Group", index, EuropeChromeParts.group) as Label


func _note(index: int) -> Label:
	return WikiNodePool.borrow(_notes, _scroll, "Note", index, EuropeChromeParts.note) as Label


func _tie(index: int) -> Panel:
	return WikiNodePool.borrow(_ties, _scroll, "Tie", index, EuropeChromeParts.tie) as Panel


func _entrant(index: int) -> Control:
	return WikiNodePool.borrow(_entrants, _scroll, "Entrant", index,
		EuropeChromeParts.entrant) as Control


func _table_row(index: int) -> Panel:
	return WikiNodePool.borrow(_table, _scroll, "Table", index,
		EuropeChromeParts.table_row) as Panel


func _rank(index: int) -> Control:
	return WikiNodePool.borrow(_ranks, _scroll, "Rank", index, EuropeChromeParts.rank) as Control


func _rank_cell(root: Control, index: int) -> Label:
	var name := "Cell%d" % index
	var found := root.get_node_or_null(name) as Label
	if found != null:
		return found
	var label := EuropeChromeParts.rank_cell()
	label.name = name
	root.add_child(label)
	return label
