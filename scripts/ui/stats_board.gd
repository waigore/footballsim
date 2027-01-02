class_name StatsBoard
extends Control

const CHIP_SIZE := &"label"
const FIELD_SIZE := &"meta"
const CAPTION_SIZE := &"caption"
const NOTE_SIZE := &"caption"
const CHIP_RADIUS := 6
const DOOR_RADIUS := 7

var _chips: Array = []
var _doors: Array = []
var _captions: Array = []
var _notes: Array = []
var _days: Array = []
var _leaders: Array = []
var _hubheads: Array = []
var _hubrows: Array = []
var _cards: Array = []
var _cardrows: Array = []
var _statuses: Array = []
var _field: Panel = null
var _deck: Control = null


func _init() -> void:
	name = "StatsBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_deck = Control.new()
	_deck.name = "Deck"
	_deck.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_deck)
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
	var hubheads := 0
	var hubrows := 0
	var cards := 0
	var cardrows := 0
	var statuses := 0
	var fielded := false
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"choice", "chip":
				BoardPool.chip_at(BoardPool.chip(_chips, self, chips, CHIP_SIZE, &"soft"), rect,
					str(item.get("label", "")), bool(item.get("selected", false)), CHIP_RADIUS,
					bool(item.get("disabled", false)))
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
				_field_at(rect, str(item.get("value", "")),
					str(item.get("placeholder", "")))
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
				_note_at(note, rect, item)
			"status":
				_status_at(_status(statuses), rect, str(item.get("label", "")))
				statuses += 1
			"card":
				StatsOverviewCards.card_at(_card(cards), rect, item["card"] as Dictionary)
				cards += 1
			"cardrow":
				StatsOverviewCards.row_at(_card_row(cardrows), rect, item["row"] as Dictionary)
				cardrows += 1
			"day":
				StatsBoardRows.day_at(_day(days), rect, item["row"] as Dictionary)
				days += 1
			"leader":
				StatsBoardRows.leader_at(_leader(leaders), rect, item["row"] as Dictionary,
					int(item["rank"]))
				leaders += 1
			"hubhead":
				StatsBoardRows.hub_head_at(_hub_head(hubheads), rect, item)
				hubheads += 1
			"hubrow":
				StatsBoardRows.hub_row_at(_hub_row(hubrows), rect, item)
				hubrows += 1
	_field.visible = fielded
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_doors, doors)
	BoardPool.hide_tail(_captions, captions)
	BoardPool.hide_tail(_notes, notes)
	BoardPool.hide_tail(_statuses, statuses)
	_hide_dicts(_days, days, "panel")
	_hide_dicts(_leaders, leaders, "root")
	_hide_dicts(_hubheads, hubheads, "root")
	_hide_dicts(_hubrows, hubrows, "root")
	_hide_dicts(_cards, cards, "panel")
	_hide_dicts(_cardrows, cardrows, "root")


func _hide_dicts(pool: Array, used: int, key: String) -> void:
	for i in range(used, pool.size()):
		((pool[i] as Dictionary)[key] as Control).visible = false


func _door(index: int) -> Panel:
	return WikiNodePool.borrow(_doors, self, "Door", index, func() -> Control:
		var panel := Panel.new()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", &"lead", true, UiTheme.color(&"ink"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		return panel) as Panel


func _day(index: int) -> Dictionary:
	while _days.size() <= index:
		_days.append(StatsBoardRows.make_day(self, _days.size()))
	return _days[index] as Dictionary


func _leader(index: int) -> Dictionary:
	while _leaders.size() <= index:
		_leaders.append(StatsBoardRows.make_leader(self, _leaders.size()))
	return _leaders[index] as Dictionary


func _hub_head(index: int) -> Dictionary:
	while _hubheads.size() <= index:
		_hubheads.append(StatsBoardRows.make_hub_head(self, _hubheads.size()))
	return _hubheads[index] as Dictionary


func _hub_row(index: int) -> Dictionary:
	while _hubrows.size() <= index:
		_hubrows.append(StatsBoardRows.make_hub_row(self, _hubrows.size()))
	return _hubrows[index] as Dictionary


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


func _field_at(rect: Rect2, value: String, placeholder: String = "") -> void:
	_field.position = rect.position
	_field.size = rect.size
	_field.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), CHIP_RADIUS, UiTheme.color(&"gold")))
	var typed := _field.get_node("Value") as Label
	var hint := placeholder if placeholder != "" else "FILTER TEAMS (TYPE A CLUB)"
	typed.text = value if value != "" else hint
	var ink: Color = UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim")
	WikiText.fill_color(typed, ink)
	WikiText.fill(typed, typed.text, Vector2(12.0, 25.0 + StatsBoardRows.lift(rect,
		LeagueExtra.FIELD_H)), maxf(rect.size.x - 24.0, 0.0))


func _note_at(note: Label, rect: Rect2, item: Dictionary) -> void:
	if not bool(item.get("wrap", false)):
		note.autowrap_mode = TextServer.AUTOWRAP_OFF
		note.clip_text = true
		note.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		WikiText.fill(note, str(item.get("label", "")),
			Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
		return
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.clip_text = false
	note.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	note.position = rect.position
	note.size = rect.size
	note.text = str(item.get("label", ""))


func _status(index: int) -> Label:
	return BoardPool.leaf(_statuses, self, index, "Status", &"meta", false, &"dim")


func _status_at(label: Label, rect: Rect2, text: String) -> void:
	var base := rect.position.y + ChromeRhythm.row_baseline(rect.size.y,
		UiTypography.font(&"meta"), &"meta")
	WikiText.right(label, text, rect.end.x, base)


func _card(index: int) -> Dictionary:
	while _cards.size() <= index:
		_cards.append(StatsOverviewCards.make_card(_deck, _cards.size()))
	return _cards[index] as Dictionary


func _card_row(index: int) -> Dictionary:
	while _cardrows.size() <= index:
		_cardrows.append(StatsOverviewCards.make_row(self, _cardrows.size()))
	return _cardrows[index] as Dictionary
