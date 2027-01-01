class_name EuropeDrawBoard
extends Control

const POT_SIZE := &"caption"
const POT_HEAD_SIZE := &"caption"
const COUNTRY_SIZE := &"caption"
const ROW_SIZE := &"body"
const ROW_MD_SIZE := &"caption"
const NOTE_SIZE := &"caption"
const BUTTON_SIZE := &"lead"
const POT_LINE := 14.0
const POT_TOP := 32.0
const POT_INSET := 8.0
const ROW_INSET := 8.0
const RISE := EuropeChromeParts.RISE


static func pot_line() -> float:
	return maxf(POT_LINE,
		ChromeRhythm.box_h(UiTypography.font(POT_SIZE), POT_SIZE) + 2.0)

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
	WikiNodePool.hide_tail(_pots, used["pot"])
	WikiNodePool.hide_tail(_rows, used["row"])
	WikiNodePool.hide_tail(_notes, used["note"])
	WikiNodePool.hide_tail(_buttons, used["button"])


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
	var flag_i := 0
	var pot_font: Font = UiTypography.font(POT_SIZE)
	var pot_px: float = float(UiTypography.size(POT_SIZE))
	for club in pot:
		var row: Dictionary = club
		var name := WikiText.label(clubs, "Club%d" % clubs.get_child_count(),
			POT_SIZE, false, UiTheme.color(&"soft"))
		var room := rect.size.x - 48.0
		var lead: float = EntityLabel.flag_at(clubs, flag_i, Vector2(POT_INSET,
			line - pot_px * 1.1), pot_px,
			EntityLabel.club_flag(str(row.get("id", ""))))
		flag_i += 1
		WikiText.fill(name, LeagueColumns.fit_name(str(row.get("name", "")),
			pot_font, POT_SIZE, room - lead), Vector2(POT_INSET + lead, line),
			room - lead)
		var country := WikiText.label(clubs, "Country%d" % clubs.get_child_count(),
			COUNTRY_SIZE, true, UiTheme.color(&"dim"))
		WikiText.right(country, str(row.get("country", "")), rect.size.x - POT_INSET, line)
		line += pot_line()
	EntityLabel.settle_flags(clubs, flag_i)
	panel.visible = true


func _row_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _row(index)
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, UiTheme.color(&"panel"), 4, UiTheme.color(&"border"), 0)
	var fixture: Dictionary = item["fixture"]
	var row_font: Font = UiTypography.font(ROW_SIZE)
	var row_px: float = float(UiTypography.size(ROW_SIZE))
	var base: float = ChromeRhythm.row_baseline(rect.size.y, row_font, ROW_SIZE)
	var home := panel.get_node("Home") as Label
	var room := rect.size.x * 0.42
	var flag_h := row_px
	var home_lead: float = EntityLabel.flag_at(panel, 0, Vector2(ROW_INSET,
		base - row_px * 1.1), flag_h, EntityLabel.club_flag(str(fixture.get("home", ""))))
	WikiText.fill(home, LeagueColumns.fit_name(str(fixture.get("home_name", "")),
		row_font, ROW_SIZE, room - home_lead), Vector2(ROW_INSET + home_lead, base),
		room - home_lead)
	var between := panel.get_node("Between") as Label
	WikiText.center(between, "v", rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(&"caption"), &"caption"))
	var away := panel.get_node("Away") as Label
	var away_x := rect.size.x * 0.52
	var away_lead: float = EntityLabel.flag_at(panel, 1, Vector2(away_x,
		base - row_px * 1.1), flag_h,
		EntityLabel.club_flag(str(fixture.get("away", ""))))
	WikiText.fill(away, LeagueColumns.fit_name(str(fixture.get("away_name", "")),
		row_font, ROW_SIZE, room - away_lead), Vector2(away_x + away_lead, base),
		room - away_lead)
	EntityLabel.settle_flags(panel, 2)
	var md := panel.get_node("MD") as Label
	md.visible = int(fixture.get("matchday", 0)) > 0
	if md.visible:
		WikiText.right(md, "MD %d" % int(fixture.get("matchday", 0)),
			rect.size.x - ROW_INSET,
			ChromeRhythm.row_baseline(rect.size.y, UiTypography.font(ROW_MD_SIZE), ROW_MD_SIZE))
	panel.visible = true


func _note_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var label := _note(index)
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(rect.position.x,
			rect.position.y + ChromeRhythm.row_baseline(rect.size.y,
				UiTypography.font(NOTE_SIZE), NOTE_SIZE)),
		maxf(rect.size.x, 0.0))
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
	return WikiNodePool.borrow(_pots, self, "Pot", index, _make_pot) as Panel


func _make_pot() -> Control:
	return EuropeChromeParts.pot(POT_HEAD_SIZE)


func _row(index: int) -> Panel:
	return WikiNodePool.borrow(_rows, self, "Row", index, _make_row) as Panel


func _make_row() -> Control:
	return EuropeChromeParts.draw_row(ROW_SIZE, ROW_MD_SIZE)


func _note(index: int) -> Label:
	return WikiNodePool.borrow(_notes, self, "Note", index, _make_note) as Label


func _make_note() -> Control:
	return EuropeChromeParts.note(NOTE_SIZE)


func _button(index: int) -> Panel:
	return WikiNodePool.borrow(_buttons, self, "Button", index, _make_button) as Panel


func _make_button() -> Control:
	return EuropeChromeParts.pill(BUTTON_SIZE)
