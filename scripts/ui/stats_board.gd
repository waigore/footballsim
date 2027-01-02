class_name StatsBoard
extends Control

const CHIP_SIZE := &"label"
const FIELD_SIZE := &"meta"
const CAPTION_SIZE := &"caption"
const NOTE_SIZE := &"caption"
const CHIP_RADIUS := 6
const DOOR_RADIUS := 7
const CHROME_KINDS := ["choice", "chip", "stepper", "door", "caption", "note", "status"]

var _chips: Array = []
var _doors: Array = []
var _captions: Array = []
var _notes: Array = []
var _days: Array = []
var _leaders: Array = []
var _hubheads: Array = []
var _hubrows: Array = []
var _stableheads: Array = []
var _stablerows: Array = []
var _recordrows: Array = []
var _streakrows: Array = []
var _bestframes: Array = []
var _bestcards: Array = []
var _bestrows: Array = []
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
	var counts := {"chips": 0, "doors": 0, "captions": 0, "notes": 0, "days": 0,
		"leaders": 0, "hubheads": 0, "hubrows": 0, "stableheads": 0, "stablerows": 0,
		"recordrows": 0, "streakrows": 0, "bestframes": 0, "bestcards": 0, "bestrows": 0,
		"cards": 0, "cardrows": 0, "statuses": 0}
	var fielded := false
	for raw in items:
		if _settle_item(raw as Dictionary, counts):
			fielded = true
	_field.visible = fielded
	BoardPool.hide_tail(_chips, int(counts["chips"]))
	BoardPool.hide_tail(_doors, int(counts["doors"]))
	BoardPool.hide_tail(_captions, int(counts["captions"]))
	BoardPool.hide_tail(_notes, int(counts["notes"]))
	BoardPool.hide_tail(_statuses, int(counts["statuses"]))
	_hide_dicts(_days, int(counts["days"]), "panel")
	_hide_dicts(_leaders, int(counts["leaders"]), "root")
	_hide_dicts(_hubheads, int(counts["hubheads"]), "root")
	_hide_dicts(_hubrows, int(counts["hubrows"]), "root")
	_hide_dicts(_stableheads, int(counts["stableheads"]), "root")
	_hide_dicts(_stablerows, int(counts["stablerows"]), "root")
	_hide_dicts(_recordrows, int(counts["recordrows"]), "root")
	_hide_dicts(_streakrows, int(counts["streakrows"]), "root")
	_hide_dicts(_bestframes, int(counts["bestframes"]), "panel")
	_hide_dicts(_bestcards, int(counts["bestcards"]), "panel")
	_hide_dicts(_bestrows, int(counts["bestrows"]), "root")
	_hide_dicts(_cards, int(counts["cards"]), "panel")
	_hide_dicts(_cardrows, int(counts["cardrows"]), "root")


func _settle_item(item: Dictionary, counts: Dictionary) -> bool:
	var kind := str(item.get("kind", ""))
	var rect: Rect2 = item["rect"]
	if kind == "field":
		_field_at(rect, str(item.get("value", "")), str(item.get("placeholder", "")))
		return true
	if CHROME_KINDS.has(kind):
		_settle_chrome(kind, item, rect, counts)
	else:
		_settle_pool(kind, item, rect, counts)
	return false


func _settle_chrome(kind: String, item: Dictionary, rect: Rect2, counts: Dictionary) -> void:
	match kind:
		"choice", "chip":
			BoardPool.chip_at(BoardPool.chip(_chips, self, int(counts["chips"]), CHIP_SIZE,
				&"soft"), rect, str(item.get("label", "")),
				bool(item.get("selected", false)), CHIP_RADIUS,
				bool(item.get("disabled", false)))
			_bump(counts, "chips")
		"stepper":
			BoardPool.chip_at(BoardPool.chip(_chips, self, int(counts["chips"]), CHIP_SIZE,
				&"soft"), rect, str(item.get("label", "")), false, CHIP_RADIUS)
			_bump(counts, "chips")
		"door":
			_door_at(_door(int(counts["doors"])), rect, str(item.get("label", "")),
				bool(item.get("primary", false)))
			_bump(counts, "doors")
		"caption":
			var caption := BoardPool.leaf(_captions, self, int(counts["captions"]),
				"Caption", CAPTION_SIZE, true, &"dim")
			_bump(counts, "captions")
			WikiText.fill(caption, str(item.get("label", "")),
				Vector2(rect.position.x, rect.position.y + 14.0), rect.size.x)
		"note":
			var note := BoardPool.leaf(_notes, self, int(counts["notes"]), "Note",
				NOTE_SIZE, false, &"soft")
			_bump(counts, "notes")
			_note_at(note, rect, item)
		"status":
			_status_at(_status(int(counts["statuses"])), rect, str(item.get("label", "")))
			_bump(counts, "statuses")


func _settle_pool(kind: String, item: Dictionary, rect: Rect2, counts: Dictionary) -> void:
	match kind:
		"card":
			StatsOverviewCards.card_at(_card(int(counts["cards"])), rect,
				item["card"] as Dictionary)
			_bump(counts, "cards")
		"cardrow":
			StatsOverviewCards.row_at(_card_row(int(counts["cardrows"])), rect,
				item["row"] as Dictionary)
			_bump(counts, "cardrows")
		"day":
			StatsBoardRows.day_at(_day(int(counts["days"])), rect,
				item["row"] as Dictionary)
			_bump(counts, "days")
		"leader":
			StatsBoardRows.leader_at(_leader(int(counts["leaders"])), rect,
				item["row"] as Dictionary, int(item["rank"]))
			_bump(counts, "leaders")
		"hubhead":
			StatsBoardRows.hub_head_at(_hub_head(int(counts["hubheads"])), rect, item)
			_bump(counts, "hubheads")
		"hubrow":
			StatsBoardRows.hub_row_at(_hub_row(int(counts["hubrows"])), rect, item)
			_bump(counts, "hubrows")
		"statstablehead":
			StatsTableRows.head_at(_stable_head(int(counts["stableheads"])), rect, item)
			_bump(counts, "stableheads")
		"statstablerow":
			StatsTableRows.row_at(_stable_row(int(counts["stablerows"])), rect, item)
			_bump(counts, "stablerows")
		"recordrow":
			var record_node := _pooled(_recordrows, int(counts["recordrows"]),
				func(index: int) -> Dictionary:
					return StatsRecordRows.make_record(self, index))
			StatsRecordRows.record_at(record_node, rect, item)
			_bump(counts, "recordrows")
		"streakrow":
			var streak_node := _pooled(_streakrows, int(counts["streakrows"]),
				func(index: int) -> Dictionary:
					return StatsRecordRows.make_streak(self, index))
			StatsRecordRows.streak_at(streak_node, rect, item)
			_bump(counts, "streakrows")
		"bestxiframe":
			var frame := _pooled(_bestframes, int(counts["bestframes"]),
				func(index: int) -> Dictionary:
					return StatsBestXiRows.make_frame(self, index))
			StatsBestXiRows.frame_at(frame, rect)
			_bump(counts, "bestframes")
		"bestxicard":
			var card := _pooled(_bestcards, int(counts["bestcards"]),
				func(index: int) -> Dictionary:
					return StatsBestXiRows.make_card(self, index))
			StatsBestXiRows.card_at(card, rect, item)
			_bump(counts, "bestcards")
		"bestxirow":
			var line := _pooled(_bestrows, int(counts["bestrows"]),
				func(index: int) -> Dictionary:
					return StatsBestXiRows.make_row(self, index))
			StatsBestXiRows.row_at(line, rect, item)
			_bump(counts, "bestrows")


func _bump(counts: Dictionary, key: String) -> void:
	counts[key] = int(counts[key]) + 1


func _pooled(pool: Array, index: int, maker: Callable) -> Dictionary:
	while pool.size() <= index:
		pool.append(maker.call(pool.size()))
	return pool[index] as Dictionary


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


func _stable_head(index: int) -> Dictionary:
	while _stableheads.size() <= index:
		_stableheads.append(StatsTableRows.make_head(self, _stableheads.size()))
	return _stableheads[index] as Dictionary


func _stable_row(index: int) -> Dictionary:
	while _stablerows.size() <= index:
		_stablerows.append(StatsTableRows.make_row(self, _stablerows.size()))
	return _stablerows[index] as Dictionary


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
