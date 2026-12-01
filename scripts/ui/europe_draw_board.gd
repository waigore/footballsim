class_name EuropeDrawBoard
extends Control

const POT_SIZE := 9
const POT_HEAD_SIZE := 9
const COUNTRY_SIZE := 8
const ROW_SIZE := 11
const ROW_MD_SIZE := 8
const NOTE_SIZE := 11
const BUTTON_SIZE := 15
const POT_LINE := 14.0
const POT_TOP := 32.0
const POT_INSET := 8.0
const ROW_INSET := 8.0
const RISE := 5.0

var _pots: Array = []
var _rows: Array = []
var _notes: Array = []
var _buttons: Array = []


func _init() -> void:
	name = "EuropeDrawBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := {"pot": 0, "row": 0, "note": 0, "button": 0}
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"draw_pot":
				_pot_at(used["pot"], rect, item)
				used["pot"] += 1
			"draw_row":
				_row_at(used["row"], rect, item)
				used["row"] += 1
			"note":
				_note_at(used["note"], rect, item)
				used["note"] += 1
			"button":
				_button_at(used["button"], rect, item)
				used["button"] += 1
	_hide_from(_pots, used["pot"])
	_hide_from(_rows, used["row"])
	_hide_from(_notes, used["note"])
	_hide_from(_buttons, used["button"])


func _pot_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _pot(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 6, UiTheme.color(&"border"), 1)
	var head := panel.get_node("Head") as Label
	WikiText.fill_color(head, UiTheme.color(&"gold"))
	WikiText.fill(head, "POT %d" % (int(item.get("index", 0)) + 1),
		Vector2(POT_INSET, 15.0), maxf(rect.size.x - POT_INSET * 2.0, 0.0))
	var clubs := panel.get_node("Clubs") as Control
	WikiText.clear(clubs)
	var pot: Array = item.get("pot", [])
	var line := POT_TOP
	for club in pot:
		var row: Dictionary = club
		var name := WikiText.label(clubs, "Club%d" % clubs.get_child_count(),
			ChromeDensity.read_size(POT_SIZE), false, UiTheme.color(&"soft"))
		var room := rect.size.x - 44.0
		WikiText.fill(name, LeagueColumns.fit_name(str(row.get("name", "")),
			UiTheme.medium(), POT_SIZE, room), Vector2(POT_INSET, line), room)
		var country := WikiText.label(clubs, "Country%d" % clubs.get_child_count(),
			ChromeDensity.read_size(COUNTRY_SIZE), true, UiTheme.color(&"dim"))
		WikiText.right(country, str(row.get("country", "")), rect.size.x - POT_INSET, line)
		line += POT_LINE
	panel.visible = true


func _row_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _row(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 4, UiTheme.color(&"border"), 0)
	var fixture: Dictionary = item["fixture"]
	var base := rect.size.y * 0.5 + 4.0
	var home := panel.get_node("Home") as Label
	var room := rect.size.x * 0.42
	WikiText.fill(home, LeagueColumns.fit_name(str(fixture.get("home_name", "")),
		UiTheme.bold(), ROW_SIZE, room), Vector2(ROW_INSET, base), room)
	var between := panel.get_node("Between") as Label
	WikiText.center(between, "v", rect.size.x * 0.5, base)
	var away := panel.get_node("Away") as Label
	WikiText.fill(away, LeagueColumns.fit_name(str(fixture.get("away_name", "")),
		UiTheme.bold(), ROW_SIZE, room), Vector2(rect.size.x * 0.52, base), room)
	var md := panel.get_node("MD") as Label
	md.visible = int(fixture.get("matchday", 0)) > 0
	if md.visible:
		WikiText.right(md, "MD %d" % int(fixture.get("matchday", 0)),
			rect.size.x - ROW_INSET, base)
	panel.visible = true


func _note_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _note(index)
	var med := UiTheme.medium()
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x, rect.position.y + 12.0), maxf(rect.size.x, 0.0))
	label.position = Vector2(rect.position.x, rect.position.y + 12.0 - med.get_ascent(
		ChromeDensity.read_size(NOTE_SIZE)))
	label.visible = true


func _button_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _button(index)
	panel.position = rect.position
	panel.size = rect.size
	var primary := bool(item.get("primary", false))
	WikiText.style_panel(panel,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), 7,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"border"), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color",
		UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5,
		rect.size.y * 0.5 + RISE)
	panel.visible = true


func _pot(index: int) -> Panel:
	while _pots.size() <= index:
		var panel := Panel.new()
		panel.name = "Pot%d" % _pots.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(panel, "Head", ChromeDensity.read_size(POT_HEAD_SIZE), true,
			UiTheme.color(&"gold"))
		var clubs := Control.new()
		clubs.name = "Clubs"
		clubs.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.add_child(clubs)
		add_child(panel)
		_pots.append(panel)
	return _pots[index] as Panel


func _row(index: int) -> Panel:
	while _rows.size() <= index:
		var panel := Panel.new()
		panel.name = "Row%d" % _rows.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(panel, "Home", ChromeDensity.read_size(ROW_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "Between", ChromeDensity.read_size(9), false,
			UiTheme.color(&"dim"))
		WikiText.label(panel, "Away", ChromeDensity.read_size(ROW_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "MD", ChromeDensity.read_size(ROW_MD_SIZE), true,
			UiTheme.color(&"dim"))
		add_child(panel)
		_rows.append(panel)
	return _rows[index] as Panel


func _note(index: int) -> Label:
	while _notes.size() <= index:
		_notes.append(WikiText.label(self, "Note%d" % _notes.size(),
			ChromeDensity.read_size(NOTE_SIZE), false, UiTheme.color(&"soft")))
	return _notes[index] as Label


func _button(index: int) -> Panel:
	while _buttons.size() <= index:
		var panel := Panel.new()
		panel.name = "Button%d" % _buttons.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(BUTTON_SIZE), true,
			UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_buttons.append(panel)
	return _buttons[index] as Panel


func _hide_from(pool: Array, used: int) -> void:
	for i in range(used, pool.size()):
		(pool[i] as Control).visible = false
