class_name LeagueCalendarBoard
extends Control


const WEEKDAYS := ["S", "M", "T", "W", "T", "F", "S"]

const CELL_RADIUS := 4
const CHIP_RADIUS := 4
const WEEKDAY_SIZE := &"caption"
const DAY_SIZE := &"body"
const COUNT_SIZE := &"caption"
const MARK_SIZE := &"caption"
const CHIP_SIZE := &"label"
const HEAD_SIZE := &"label"

const EDGE := 24.0
const CELL_GAP := 2.0
const WEEKDAY_BAND := 24.0
const MARK_SEP := " · "

var results := ResultEventList.new()

var _weekdays: Array = []

var _chips: Array = []

var _cells: Array = []

var _heads: Array = []

var _head_hovers: Array = []

var _head_hits: Array = []

var _sticky_hidden: Array = []


func _init() -> void:
	name = "CalendarBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(results)
	for i in range(WEEKDAYS.size()):
		var label := WikiText.label(self, "Weekday%d" % i, WEEKDAY_SIZE, false,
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
		var spare := _heads[i] as Label
		spare.visible = false
		spare.set_meta("shown", false)
	for i in range(heads, _head_hovers.size()):
		(_head_hovers[i] as Control).visible = false
	for i in range(cells, _cells.size()):
		((_cells[i] as Dictionary)["panel"] as Panel).visible = false
	var scrolled := 0.0
	if get_parent() != null and "scroll" in get_parent():
		scrolled = float(get_parent().get("scroll"))
	sync_sticky(scrolled, 0.0)


func set_mouse(p: Vector2) -> void:
	LeagueHeadHover.move(_head_hits, p)


func _weekdays_at(cell: Rect2, shown: bool) -> void:
	for i in range(_weekdays.size()):
		var label := _weekdays[i] as Label
		label.set_meta("shown", shown)
		label.visible = shown
		if not shown:
			continue
		var pitch: float = cell.size.x + CELL_GAP
		var x: float = EDGE + pitch * float(i) + pitch * 0.5
		var w: float = pitch
		var medium := UiTheme.medium()
		var box: float = ChromeRhythm.box_h(medium, WEEKDAY_SIZE)
		var base_y: float = cell.position.y - WEEKDAY_BAND \
			+ (WEEKDAY_BAND - box) * 0.5 + ChromeRhythm.ascent(medium, WEEKDAY_SIZE)
		WikiText.fill(label, WEEKDAYS[i], Vector2(x - w * 0.5, base_y), w)


func sync_sticky(_scroll: float, _hscroll: float) -> void:
	for node in _sticky_hidden:
		if is_instance_valid(node):
			node.visible = bool(node.get_meta("sticky_was", node.visible))
	_sticky_hidden.clear()
	var blockers: Array = _pin_inks()
	for raw in _board_labels():
		var label := raw as Label
		if label == null or not label.visible:
			continue
		var ink := _text_ink(label)
		if ink.size.x <= 0.0 or ink.size.y <= 0.0:
			continue
		if ink.position.y >= LeagueChrome.HEADER + WEEKDAY_BAND and not _ink_hits(ink, blockers):
			continue
		label.set_meta("sticky_was", true)
		label.visible = false
		_sticky_hidden.append(label)


func _board_labels() -> Array:
	var out: Array = []
	_collect_labels(self, out)
	return out


func _collect_labels(node: Node, out: Array) -> void:
	if node is Label:
		out.append(node)
	for child in node.get_children():
		_collect_labels(child, out)


func _pin_inks() -> Array:
	var out: Array = []
	var root: Node = self
	while root.get_parent() != null:
		root = root.get_parent()
	var pinned := root.find_child("Pinned", true, false)
	if pinned != null:
		_collect_label_inks(pinned, out)
	return out


func _collect_label_inks(node: Node, out: Array) -> void:
	if node is Label and (node as Label).visible:
		var ink := _text_ink(node as Label)
		if ink.size.x > 0.0 and ink.size.y > 0.0:
			out.append(ink)
	for child in node.get_children():
		if child is CanvasItem and not (child as CanvasItem).visible:
			continue
		_collect_label_inks(child, out)


func _ink_hits(ink: Rect2, blockers: Array) -> bool:
	for blocker in blockers:
		if ink.intersects(blocker as Rect2):
			return true
	return false


func _text_ink(label: Label) -> Rect2:
	var font := label.get_theme_font("font")
	var size := label.get_theme_font_size("font_size")
	var r := label.get_global_rect()
	var w: float = font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var x: float = r.position.x
	if label.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
		x += (r.size.x - w) * 0.5
	elif label.horizontal_alignment == HORIZONTAL_ALIGNMENT_RIGHT:
		x += r.size.x - w
	return Rect2(x, r.position.y, w, font.get_height(size))


func _cell(index: int) -> Dictionary:
	while _cells.size() <= index:
		var panel := Panel.new()
		panel.name = "Cell%d" % _cells.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(panel)
		_cells.append({
			"panel": panel,
			"day": WikiText.label(panel, "Day", DAY_SIZE, false, UiTheme.color(&"text")),
			"count": WikiText.label(panel, "Count", COUNT_SIZE, true, UiTheme.color(&"gold")),
			"marks": [],
		})
	return _cells[index] as Dictionary


func _mark(cell: Dictionary, index: int) -> Label:
	var marks: Array = cell["marks"]
	return WikiNodePool.borrow(marks, cell["panel"] as Panel, "Mark", index,
		func() -> Control: return WikiText.new_label(MARK_SIZE, false,
			UiTheme.color(&"gold"))) as Label


func _head(index: int) -> Label:
	return WikiNodePool.borrow(_heads, self, "Head", index,
		func() -> Control: return WikiText.new_label(HEAD_SIZE, true,
			UiTheme.color(&"gold"))) as Label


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
	WikiText.fill(day, str(int(item.get("day", 0))), Vector2(4.0,
		ChromeRhythm.row_baseline(rect.size.y * 0.5, UiTheme.medium(), DAY_SIZE)),
		maxf(rect.size.x - 8.0, 0.0))
	WikiText.fill_color(day, ink)
	day.set_meta("shown", true)
	var count := cell["count"] as Label
	var done := int(info.get("played", 0))
	var count_ink: Color = ink if selected else (
		UiTheme.color(&"live") if done == total else UiTheme.color(&"gold"))
	WikiText.right(count, "%d/%d" % [done, total], rect.size.x - 3.0, rect.size.y - 4.0)
	WikiText.fill_color(count, count_ink)
	count.visible = has
	count.set_meta("shown", has)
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
		var spare := marks[i] as Label
		spare.visible = false
		spare.set_meta("shown", false)


func _mark_room(cell: Dictionary, rect: Rect2) -> float:
	var count := cell["count"] as Label
	var font: Font = count.get_theme_font("font")
	var taken := WikiText.width(font, count.text, COUNT_SIZE) + 8.0
	return maxf(rect.size.x - 8.0 - taken, 0.0)


func _mark_at(cell: Dictionary, index: int, rect: Rect2, text: String, ink: Color,
		room: float) -> void:
	var label := _mark(cell, index)
	label.visible = true
	label.set_meta("shown", true)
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
	label.set_meta("shown", true)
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
	label.add_theme_font_size_override("font_size", UiTypography.size(HEAD_SIZE))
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

