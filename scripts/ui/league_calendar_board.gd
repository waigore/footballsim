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
const MARK_SEP := " · "

var results := ResultEventList.new()

var _weekdays: Array = []

var _chips: Array = []

var _cells: Array = []

var _heads: Array = []

var _head_hovers: Array = []

var _head_hits: Array = []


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
	_head_hits.clear()
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"cell":
				if cells == 0:
					first = rect
				_cell_at(_cell(cells), rect, item)
				cells += 1
			"cal_chip":
				BoardPool.chip_at(BoardPool.chip(_chips, self, chips, CHIP_SIZE, &"soft"), rect,
					str(item.get("label", "")), bool(item.get("selected", false)), CHIP_RADIUS)
				chips += 1
			"league_head":
				LeagueHeadHover.place(self, _head_hovers, heads, rect,
					bool(item.get("clickable", false)), _head_hits)
				_head_at(_head(heads), rect, item)
				heads += 1
			"fixture", "event", "note":
				results_items.append(item)
	_weekdays_at(first, cells > 0)
	results.settle(results_items)
	BoardPool.hide_tail(_chips, chips)
	for i in range(heads, _heads.size()):
		(_heads[i] as Label).visible = false
	for i in range(heads, _head_hovers.size()):
		(_head_hovers[i] as Control).visible = false
	for i in range(cells, _cells.size()):
		((_cells[i] as Dictionary)["panel"] as Panel).visible = false


func set_mouse(p: Vector2) -> void:
	LeagueHeadHover.move(_head_hits, p)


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
		BoardPool.plate(fill, CELL_RADIUS, UiTheme.color(&"border")))
	var ink: Color = UiTheme.color(&"ink") if selected else (
		UiTheme.color(&"text") if has else UiTheme.color(&"dim"))
	var day := cell["day"] as Label
	day.add_theme_font_size_override("font_size", ChromeDensity.read_size(ROW_SIZE))
	WikiText.fill(day, str(int(item.get("day", 0))), Vector2(4.0,
		ChromeRhythm.row_baseline(rect.size.y * 0.5, UiTheme.medium(), ROW_SIZE)),
		maxf(rect.size.x - 8.0, 0.0))
	WikiText.fill_color(day, ink)
	var count := cell["count"] as Label
	count.add_theme_font_size_override("font_size", ChromeDensity.read_size(ROW_SIZE))
	var done := int(info.get("played", 0))
	var count_ink: Color = ink if selected else (
		UiTheme.color(&"live") if done == total else UiTheme.color(&"gold"))
	WikiText.right(count, "%d/%d" % [done, total], rect.size.x - 3.0, rect.size.y - 4.0)
	WikiText.fill_color(count, count_ink)
	count.visible = has
	_marks_at(cell, rect, info, ink, selected)


func _marks_at(cell: Dictionary, rect: Rect2, info: Dictionary, ink: Color,
		selected: bool) -> void:
	var by_league: Dictionary = info.get("by_league", {})
	var cup := _cup_only(by_league)
	var friendly_only := _friendly_only(by_league)
	var text := ""
	if friendly_only:
		var ids: Array = by_league.keys()
		ids.sort()
		var parts: Array = []
		for cid in ids:
			parts.append(mark_token(str(cid)))
		text = MARK_SEP.join(parts)
	elif cup:
		text = "CUP %d" % _cup_count(by_league)
	elif by_league.size() > 1:
		var ids: Array = by_league.keys()
		ids.sort()
		var parts: Array = []
		for cid in ids:
			if Friendlies.is_friendly(str(cid)):
				parts.append(mark_token(str(cid)))
			else:
				parts.append("%s%d" % [mark_token(str(cid)),
					int((by_league[cid] as Dictionary).get("n", 0))])
		text = MARK_SEP.join(parts)
	var shown := 0
	if text != "":
		var tone: Color = ink if selected else (
			UiTheme.color(&"gold") if cup or friendly_only else UiTheme.color(&"soft"))
		_mark_at(cell, 0, rect, text, tone, _mark_room(cell, rect))
		shown = 1
	var marks: Array = cell["marks"]
	for i in range(shown, marks.size()):
		(marks[i] as Label).visible = false


func _mark_room(cell: Dictionary, rect: Rect2) -> float:
	var count := cell["count"] as Label
	var font: Font = count.get_theme_font("font")
	var taken := WikiText.width(font, count.text, ROW_SIZE) + 8.0
	return maxf(rect.size.x - 8.0 - taken, 0.0)


func _mark_at(cell: Dictionary, index: int, rect: Rect2, text: String, ink: Color,
		room: float) -> void:
	var label := _mark(cell, index)
	label.visible = true
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(MARK_SIZE))
	var fitted := WikiText.fit(label.get_theme_font("font"), text, MARK_SIZE, room)
	WikiText.fill(label, fitted, Vector2(4.0, rect.size.y - 4.0), room)
	WikiText.fill_color(label, ink)


static func mark_token(competition_id: String) -> String:
	if Friendlies.is_friendly(competition_id):
		var friendly_name := PLRepository.shared().competition_name(competition_id).to_upper()
		return friendly_name if friendly_name != "" else "FRIENDLY"
	var id := competition_id.strip_edges().to_upper()
	if id.length() > 0 and id.length() <= 5:
		return id
	var name := PLRepository.shared().competition_name(competition_id).to_upper()
	var token := ""
	for word in name.split(" ", false):
		token += word.substr(0, 1)
		if token.length() >= 4:
			break
	var out: String = token if token != "" else id
	return out


static func mark_legend(days: Dictionary) -> String:
	var seen := {}
	for date in days:
		var by: Dictionary = (days[date] as Dictionary).get("by_league", {})
		if by.size() > 1 and not _cup_only(by):
			for cid in by:
				seen[str(cid)] = true
	var ids: Array = seen.keys()
	ids.sort()
	var parts: Array = []
	for cid in ids:
		var token := mark_token(str(cid))
		var name := PLRepository.shared().competition_name(str(cid)).to_upper()
		if name == token or name == "":
			parts.append(token)
		else:
			parts.append("%s %s" % [token, name])
	return MARK_SEP.join(parts)


func _head_at(label: Label, rect: Rect2, item: Dictionary) -> void:
	label.visible = true
	var competition := str(item.get("competition", ""))
	var stage := str(item.get("stage", ""))
	var name := PLRepository.shared().competition_name(competition)
	var line := "%s  ·  %s" % [name,
		MatchBilling.matchday_label(int(item.get("matchday", 1)))]
	if Friendlies.is_friendly(competition):
		var round := Friendlies.round_name(competition, stage)
		line = name if round == "" else "%s  ·  %s" % [name, round.to_upper()]
	elif LeagueCup.is_cup(competition):
		line = "%s  ·  %s" % [name, LeagueCupView.stage_name(competition, stage)]
	if LeagueUefa.is_continental(competition):
		line = LeagueContinental.night_label(competition) + "  ·  " + name
	if bool(item.get("clickable", false)):
		line += "  ›"
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(HEAD_SIZE))
	var base_y: float = rect.position.y + ChromeRhythm.row_baseline(rect.size.y,
		UiTheme.bold(), HEAD_SIZE)
	WikiText.fill(label, line, Vector2(rect.position.x, base_y), rect.size.x)


static func _cup_only(by_league: Dictionary) -> bool:
	if by_league.is_empty():
		return false
	for cid in by_league:
		if not LeagueCup.is_cup(str(cid)):
			return false
	return true


static func _friendly_only(by_league: Dictionary) -> bool:
	if by_league.is_empty():
		return false
	for cid in by_league:
		if not Friendlies.is_friendly(str(cid)):
			return false
	return true


static func _cup_count(by_league: Dictionary) -> int:
	var out := 0
	for cid in by_league:
		out += int((by_league[cid] as Dictionary).get("n", 0))
	return out

