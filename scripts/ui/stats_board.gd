class_name StatsBoard
extends Control

const CHIP_SIZE := 10
const FIELD_SIZE := 12
const CAPTION_SIZE := 10
const NOTE_SIZE := 11
const DAY_TITLE_SIZE := 12
const DAY_LABEL_SIZE := 10
const DAY_MARK_SIZE := 10
const RANK_SIZE := 10
const NAME_SIZE := 11
const CLUB_SIZE := 10
const VALUE_SIZE := 11
const CHIP_RADIUS := 6
const DOOR_RADIUS := 7
const LEADER_H := 23.0

var _chips: Array = []
var _doors: Array = []
var _captions: Array = []
var _notes: Array = []
var _days: Array = []
var _leaders: Array = []
var _field: Panel = null


func _init() -> void:
	name = "StatsBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_field = Panel.new()
	_field.name = "Field"
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.visible = false
	add_child(_field)
	var typed := WikiText.label(_field, "Value", FIELD_SIZE, true, UiTheme.color(&"dim"))
	typed.position = Vector2(12.0, 0.0)


func settle(items: Array) -> void:
	var chips := 0
	var doors := 0
	var captions := 0
	var notes := 0
	var days := 0
	var leaders := 0
	var fielded := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"choice", "chip":
				BoardPool.chip_at(BoardPool.chip(_chips, self, chips, CHIP_SIZE, &"soft"), rect,
					str(item.get("label", "")), bool(item.get("selected", false)), CHIP_RADIUS)
				chips += 1
			"stepper":
				BoardPool.chip_at(BoardPool.chip(_chips, self, chips, CHIP_SIZE, &"soft"), rect,
					str(item.get("label", "")), false, CHIP_RADIUS)
				chips += 1
			"door":
				_door_at(_door(doors), rect, str(item.get("label", "")),
					bool(item.get("primary", false)))
				doors += 1
			"field":
				fielded = true
				_field_at(rect, str(item.get("value", "")))
			"caption":
				var caption := BoardPool.leaf(_captions, self, captions, "Caption",
					CAPTION_SIZE, true, &"dim")
				captions += 1
				WikiText.fill(caption, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
			"note":
				var note := BoardPool.leaf(_notes, self, notes, "Note", NOTE_SIZE, false,
					&"soft")
				notes += 1
				WikiText.fill(note, str(item.get("label", "")),
					Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
			"day":
				_day_at(_day(days), rect, item["row"] as Dictionary)
				days += 1
			"leader":
				_leader_at(_leader(leaders), rect, item["row"] as Dictionary, int(item["rank"]))
				leaders += 1
	_field.visible = fielded
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_doors, doors)
	BoardPool.hide_tail(_captions, captions)
	BoardPool.hide_tail(_notes, notes)
	for i in range(days, _days.size()):
		(_days[i] as Dictionary)["panel"].visible = false
	for i in range(leaders, _leaders.size()):
		(_leaders[i] as Dictionary)["root"].visible = false


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var panel := Panel.new()
		panel.name = "Door%d" % _doors.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", 15, true, UiTheme.color(&"ink"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(panel)
		_doors.append(panel)
	return _doors[index] as Panel


func _day(index: int) -> Dictionary:
	while _days.size() <= index:
		var panel := Panel.new()
		panel.name = "Day%d" % _days.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_theme_stylebox_override("panel",
			BoardPool.plate(UiTheme.color(&"panel"), CHIP_RADIUS, UiTheme.color(&"border")))
		add_child(panel)
		_days.append({
			"panel": panel,
			"title": WikiText.label(panel, "Title", DAY_TITLE_SIZE, true, UiTheme.color(&"text")),
			"label": WikiText.label(panel, "Label", DAY_LABEL_SIZE, false, UiTheme.color(&"dim")),
			"marks": WikiText.label(panel, "Marks", DAY_MARK_SIZE, true, UiTheme.color(&"gold")),
			"count": WikiText.label(panel, "Count", DAY_MARK_SIZE, true, UiTheme.color(&"gold")),
		})
	return _days[index] as Dictionary


func _leader(index: int) -> Dictionary:
	while _leaders.size() <= index:
		var root := Control.new()
		root.name = "Leader%d" % _leaders.size()
		root.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(root)
		_leaders.append({
			"root": root,
			"rank": WikiText.label(root, "Rank", RANK_SIZE, false, UiTheme.color(&"dim")),
			"name": WikiText.label(root, "Name", NAME_SIZE, true, UiTheme.color(&"text")),
			"club": WikiText.label(root, "Club", CLUB_SIZE, false, UiTheme.color(&"dim")),
			"value": WikiText.label(root, "Value", VALUE_SIZE, true, UiTheme.color(&"gold")),
		})
	return _leaders[index] as Dictionary


func _door_at(panel: Panel, rect: Rect2, text: String, primary: bool) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var fill: Color = UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light")
	var edge: Color = UiTheme.color(&"gold") if primary else UiTheme.color(&"border")
	panel.add_theme_stylebox_override("panel", BoardPool.plate(fill, DOOR_RADIUS, edge))
	var label := panel.get_node("Text") as Label
	label.text = text
	label.position = Vector2.ZERO
	label.size = rect.size
	var ink: Color = UiTheme.color(&"ink") if primary else UiTheme.color(&"text")
	WikiText.fill_color(label, ink)


func _field_at(rect: Rect2, value: String) -> void:
	_field.position = rect.position
	_field.size = rect.size
	_field.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), CHIP_RADIUS, UiTheme.color(&"gold")))
	var typed := _field.get_node("Value") as Label
	typed.text = value if value != "" else "FILTER TEAMS (TYPE A CLUB)"
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	WikiText.fill_color(typed, ink)
	WikiText.fill(typed, typed.text, Vector2(12.0, 25.0 + _lift(rect, LeagueExtra.FIELD_H)),
		maxf(rect.size.x - 24.0, 0.0))


func _day_at(day: Dictionary, rect: Rect2, row: Dictionary) -> void:
	var panel: Panel = day["panel"]
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var base := 16.0 + _lift(rect, LeagueExtra.ROW_H)
	var title: Label = day["title"]
	WikiText.fill(title, "MATCHDAY %d" % int(row.get("matchday", 1)), Vector2(12.0, base), 112.0)
	var label: Label = day["label"]
	WikiText.fill(label, str(row.get("label", row.get("date", ""))), Vector2(132.0, base), 110.0)
	var marks: Label = day["marks"]
	var leagues: Array = row.get("leagues", [])
	marks.visible = not leagues.is_empty()
	WikiText.fill(marks, league_marks(leagues), Vector2(250.0, base),
		maxf(rect.size.x - 10.0 - 250.0, 0.0))
	var count: Label = day["count"]
	WikiText.right(count, "%d RESULTS" % int(row.get("played", 0)), rect.size.x - 10.0, base)


func _leader_at(leader: Dictionary, rect: Rect2, row: Dictionary, rank: int) -> void:
	var root: Control = leader["root"]
	root.visible = true
	root.position = rect.position
	root.size = rect.size
	var base := 15.0 + _lift(rect, LEADER_H)
	var rank_label: Label = leader["rank"]
	WikiText.fill(rank_label, "%d" % rank, Vector2(0.0, base), 24.0)
	var name_label: Label = leader["name"]
	WikiText.fill(name_label, str(row.get("name", "")), Vector2(24.0, base), 236.0)
	WikiText.fill_color(name_label,
		UiTheme.color(&"gold") if bool(row.get("starred", false)) else UiTheme.color(&"text"))
	var club_line := "%s  ·  %s" % [str(row.get("club_name", row.get("abbr", ""))),
		competition_short(str(row.get("competition_id", "")))]
	var club_x := 260.0
	var club_room: float = rect.size.x - club_x - 40.0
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
		str(int(row.get("stat_value", row.get("goals", 0)))), rect.size.x - 10.0, base)


static func _lift(rect: Rect2, base_h: float) -> float:
	return maxf(rect.size.y - base_h, 0.0) * 0.5


static func league_marks(leagues: Array) -> String:
	var out: Array = []
	for cid in leagues:
		out.append(competition_short(str(cid)))
	return "  ·  ".join(PackedStringArray(out))


static func competition_short(competition_id: String) -> String:
	var row := PLRepository.shared().competition(competition_id)
	return str(row.get("short_name", competition_id))
