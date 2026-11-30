class_name LeagueCalendarBoard
extends Control


const WEEKDAYS := ["S", "M", "T", "W", "T", "F", "S"]

const CELL_RADIUS := 4
const CHIP_RADIUS := 4
const ROW_SIZE := 10
const MARK_SIZE := 10
const CHIP_SIZE := 10
const HEAD_SIZE := 10

const EDGE := 24.0
const CELL_GAP := 2.0
const WEEK_OFFSET := 8.0
const MARK_STEP := 12.0

var results := ResultEventList.new()

var _weekdays: Array = []

var _chips: Array = []

var _cells: Array = []

var _heads: Array = []


func _init() -> void:
	name = "CalendarBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(results)
	for i in range(WEEKDAYS.size()):
		var label := WikiText.label(self, "Weekday%d" % i, ROW_SIZE, false,
			UiTheme.color(&"dim"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_weekdays.append(label)


func settle(items: Array) -> void:
	var chips := 0
	var cells := 0
	var heads := 0
	var first := Rect2()
	var results_items: Array = []
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"cell":
				if cells == 0:
					first = rect
				_cell_at(_cell(cells), rect, item)
				cells += 1
			"cal_chip":
				_chip_at(_chip(chips), rect, item)
				chips += 1
			"league_head":
				_head_at(_head(heads), rect, item)
				heads += 1
			"fixture", "event", "note":
				results_items.append(item)
	_weekdays_at(first, cells > 0)
	results.settle(results_items)
	_hide_from(_chips, chips)
	for i in range(heads, _heads.size()):
		(_heads[i] as Label).visible = false
	for i in range(cells, _cells.size()):
		((_cells[i] as Dictionary)["panel"] as Panel).visible = false


func _weekdays_at(cell: Rect2, shown: bool) -> void:
	for i in range(_weekdays.size()):
		var label := _weekdays[i] as Label
		label.visible = shown
		if not shown:
			continue
		var pitch: float = cell.size.x + CELL_GAP
		var x: float = EDGE + pitch * float(i) + pitch * 0.5
		var w: float = pitch
		WikiText.fill(label, WEEKDAYS[i], Vector2(x - w * 0.5, cell.position.y - WEEK_OFFSET),
			w)


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false


func _chip(index: int) -> Panel:
	while _chips.size() <= index:
		var panel := Panel.new()
		panel.name = "Chip%d" % _chips.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", CHIP_SIZE, true, UiTheme.color(&"soft"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(panel)
		_chips.append(panel)
	return _chips[index] as Panel


func _cell(index: int) -> Dictionary:
	while _cells.size() <= index:
		var panel := Panel.new()
		panel.name = "Cell%d" % _cells.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)
		_cells.append({
			"panel": panel,
			"day": WikiText.label(panel, "Day", ROW_SIZE, false, UiTheme.color(&"text")),
			"count": WikiText.label(panel, "Count", ROW_SIZE, true, UiTheme.color(&"gold")),
			"marks": [],
		})
	return _cells[index] as Dictionary


func _mark(cell: Dictionary, index: int) -> Label:
	var marks: Array = cell["marks"]
	while marks.size() <= index:
		marks.append(WikiText.label(cell["panel"] as Panel, "Mark%d" % marks.size(),
			MARK_SIZE, false, UiTheme.color(&"gold")))
	return marks[index] as Label


func _head(index: int) -> Label:
	while _heads.size() <= index:
		_heads.append(WikiText.label(self, "Head%d" % _heads.size(), HEAD_SIZE, true,
			UiTheme.color(&"gold")))
	return _heads[index] as Label


func _chip_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var fill: Color = UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel")
	var edge: Color = UiTheme.color(&"gold") if on else UiTheme.color(&"border")
	panel.add_theme_stylebox_override("panel", _box(fill, CHIP_RADIUS, edge))
	var label := panel.get_node("Text") as Label
	label.text = str(item.get("label", ""))
	label.position = Vector2.ZERO
	label.size = rect.size
	var ink: Color = UiTheme.color(&"ink") if on else UiTheme.color(&"soft")
	WikiText.fill_color(label, ink)


func _cell_at(cell: Dictionary, rect: Rect2, item: Dictionary) -> void:
	var info: Dictionary = item.get("info", {})
	var total := int(info.get("n", 0))
	var has := total > 0
	var selected := bool(item.get("selected", false))
	var panel: Panel = cell["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var fill: Color = UiTheme.color(&"panel_light") if has else UiTheme.color(&"panel")
	if selected:
		fill = UiTheme.color(&"gold").darkened(0.25)
	panel.add_theme_stylebox_override("panel",
		_box(fill, CELL_RADIUS, UiTheme.color(&"border")))
	var ink: Color = UiTheme.color(&"ink") if selected else (
		UiTheme.color(&"text") if has else UiTheme.color(&"dim"))
	var day := cell["day"] as Label
	WikiText.fill(day, str(int(item.get("day", 0))), Vector2(rect.position.x + 4.0,
		rect.position.y + 12.0), maxf(rect.size.x - 8.0, 0.0))
	WikiText.fill_color(day, ink)
	var count := cell["count"] as Label
	var done := int(info.get("played", 0))
	var count_ink: Color = ink if selected else (
		UiTheme.color(&"live") if done == total else UiTheme.color(&"gold"))
	WikiText.right(count, "%d/%d" % [done, total], rect.end.x - 3.0, rect.end.y - 4.0)
	WikiText.fill_color(count, count_ink)
	count.visible = has
	_marks_at(cell, rect, info, ink, selected)


func _marks_at(cell: Dictionary, rect: Rect2, info: Dictionary, ink: Color,
		selected: bool) -> void:
	var by_league: Dictionary = info.get("by_league", {})
	var cup_only := _cup_only(by_league)
	var shown := 0
	if cup_only:
		_mark_at(cell, shown, rect, 0.0, "CUP %d" % _cup_count(by_league), ink if selected
			else UiTheme.color(&"gold"))
		shown += 1
	elif by_league.size() > 1:
		for cid in by_league:
			var short: String = PLRepository.shared().competition_name(str(cid)).substr(0, 1)
			_mark_at(cell, shown, rect, float(shown) * MARK_STEP,
				"%s%d" % [short, int((by_league[cid] as Dictionary).get("n", 0))],
				ink if selected else UiTheme.color(&"soft"))
			shown += 1
	var marks: Array = cell["marks"]
	for i in range(shown, marks.size()):
		(marks[i] as Label).visible = false


func _mark_at(cell: Dictionary, index: int, rect: Rect2, offset: float, text: String,
		ink: Color) -> void:
	var label := _mark(cell, index)
	label.visible = true
	WikiText.fill(label, text, Vector2(rect.position.x + 4.0 + offset, rect.end.y - 4.0),
		maxf(rect.size.x - 8.0 - offset, 0.0))
	WikiText.fill_color(label, ink)


func _head_at(label: Label, rect: Rect2, item: Dictionary) -> void:
	label.visible = true
	var competition := str(item.get("competition", ""))
	var stage := str(item.get("stage", ""))
	var name := PLRepository.shared().competition_name(competition)
	var line := "%s  ·  %s" % [name,
		MatchBilling.matchday_label(int(item.get("matchday", 1)))]
	if LeagueCup.is_cup(competition):
		line = "%s  ·  %s" % [name, LeagueCupView.stage_name(competition, stage)]
	if LeagueUefa.is_continental(competition):
		line = "UEFA NIGHT  ·  " + name
	WikiText.fill(label, line, Vector2(rect.position.x, rect.position.y + 12.0), rect.size.x)


static func _cup_only(by_league: Dictionary) -> bool:
	if by_league.is_empty():
		return false
	for cid in by_league:
		if not LeagueCup.is_cup(str(cid)):
			return false
	return true


static func _cup_count(by_league: Dictionary) -> int:
	var out := 0
	for cid in by_league:
		out += int((by_league[cid] as Dictionary).get("n", 0))
	return out


func _box(fill: Color, radius: int, edge: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.border_color = edge
	box.set_border_width_all(1)
	box.set_corner_radius_all(radius)
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	return box
