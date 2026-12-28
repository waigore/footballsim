class_name InterestBoard
extends Control

const SEARCH_SIZE := 14
const CAPTION_SIZE := 10
const NOTE_SIZE := 11
const FIELD_RADIUS := 6
const CAPTION_H := 20.0
const NOTE_H := 22.0
const BAND_GAP := 4.0


var _back: Control = null
var _overlay: Control = null
var _popover: Control = null
var _field: Panel = null
var _search: Label = null
var _caret: ColorRect = null
var _more_fields: Array = []
var _captions: Array = []
var _notes: Array = []
var _rows := InterestRows.new()
var _results: Array = _rows.controls("result")
var _clubs: Array = _rows.controls("club")
var _players: Array = _rows.controls("player")
var _removes: Array = _rows.controls("remove")
var _chips: Array = []
var _ticks: Array = []
var _news_cards: Array = []
var _selects: Array = []
var _lists: Array = []
var _pick_list: FloorList = null


func _init() -> void:
	name = "InterestBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_back = _layer("Back")
	_overlay = _layer("Overlay")
	_popover = _layer("Popover")
	_field = Panel.new()
	_field.name = "Field"
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.visible = false
	_back.add_child(_field)
	_search = WikiText.label(_field, "Query", SEARCH_SIZE, true, UiTheme.color(&"dim"))
	_search.position = Vector2(12.0, 0.0)
	_caret = WikiText.block(_field, "Caret", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 1.0))
	_caret.visible = false


func _layer(node_name: String) -> Control:
	var layer := Control.new()
	layer.name = node_name
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(layer)
	return layer


static func band_h(design_h: float, font: Font, size: int) -> float:
	return maxf(design_h, ChromeRhythm.box_h(font, size) + ChromeRhythm.CLEAR)


static func caption_h() -> float:
	return band_h(CAPTION_H, UiTheme.bold(), CAPTION_SIZE)


static func note_h() -> float:
	return band_h(NOTE_H, UiTheme.medium(), NOTE_SIZE)


func settle(items: Array, live: bool) -> void:
	var captions := 0
	var notes := 0
	var results := 0
	var clubs := 0
	var players := 0
	var removes := 0
	var chips := 0
	var ticks := 0
	var news_cards := 0
	var fields := 0
	var selects := 0
	var lists := 0
	_pick_list = null
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"field":
				_field_at(fields, rect, str(item.get("value", "")),
					bool(item.get("live", live)), str(item.get("placeholder", "SEARCH CLUBS")))
				fields += 1
			"caption":
				captions += _caption_at(captions, rect, item)
			"note":
				notes += _note_at(notes, rect, item)
			"result":
				_rows.result_at(_back, results, rect, item["club"] as Dictionary)
				results += 1
			"player_result":
				_rows.player_result_at(_back, results, rect, item["player"] as Dictionary)
				results += 1
			"club":
				_rows.club_at(_back, clubs, rect, item["club"] as Dictionary,
					float(item.get("right_reserve", InterestRows.RESULT_DOOR_W)))
				clubs += 1
			"player":
				_rows.player_at(_back, players, rect, item["player"] as Dictionary)
				players += 1
			"remove":
				_rows.remove_at(_overlay, removes, rect)
				removes += 1
			"chip":
				var chip := _chip(chips)
				chips += 1
				chip.visible = true
				chip.position = rect.position
				chip.size = rect.size
				chip.show_text(str(item.get("label", "")), int(item.get("text_size", ChipPill.SIZE)))
			"tick":
				var tick := _tick(ticks)
				ticks += 1
				tick.visible = true
				tick.setup(str(item.get("label", "")), bool(item.get("checked", false)),
					bool(item.get("disabled", false)), str(item.get("reason", "")))
				tick.set_sub(str(item.get("sub", "")))
				tick.settle(rect)
			"interest_card":
				var card := _news_card(news_cards)
				news_cards += 1
				card.visible = true
				card.position = rect.position
				card.size = rect.size
				card.show_event(item["event"] as Dictionary)
			"floor":
				selects += _floor_at(selects, rect, item)
			"floor_list":
				lists += 1
				_pick_list = _list_at(lists - 1, rect, item)
	_field.visible = fields > 0
	_settle_fields(fields)
	BoardPool.hide_tail(_captions, captions)
	BoardPool.hide_tail(_notes, notes)
	BoardPool.hide_tail(_results, results)
	BoardPool.hide_tail(_clubs, clubs)
	BoardPool.hide_tail(_players, players)
	BoardPool.hide_tail(_removes, removes)
	BoardPool.hide_tail(_chips, chips)
	BoardPool.hide_tail(_ticks, ticks)
	BoardPool.hide_tail(_news_cards, news_cards)
	BoardPool.hide_tail(_selects, selects)
	BoardPool.hide_tail(_lists, lists)


func pick_list() -> FloorList:
	if _pick_list == null or not _pick_list.visible:
		return null
	return _pick_list


func _settle_fields(fields: int) -> void:
	for i in range(_more_fields.size()):
		var extra: Panel = (_more_fields[i] as Dictionary)["panel"]
		extra.visible = i + 1 < fields


func _caption_at(index: int, rect: Rect2, item: Dictionary) -> int:
	var caption := BoardPool.leaf(_captions, _back, index, "Caption", CAPTION_SIZE, true, &"dim")
	caption.add_theme_font_size_override("font_size",
		ChromeDensity.read_size(CAPTION_SIZE))
	var font := UiTheme.bold()
	var label := ChromeRhythm.fit(str(item.get("label", "")), font, CAPTION_SIZE, rect.size.x)
	WikiText.fill(caption, label,
		Vector2(rect.position.x,
			rect.position.y + ChromeRhythm.row_baseline(rect.size.y, font, CAPTION_SIZE)),
		rect.size.x)
	return 1


func _note_at(index: int, rect: Rect2, item: Dictionary) -> int:
	var tone: StringName = item.get("tone", &"soft")
	var note := BoardPool.leaf(_notes, _back, index, "Note", NOTE_SIZE, false, tone)
	WikiText.fill_color(note, UiTheme.color(tone))
	note.add_theme_font_size_override("font_size", ChromeDensity.read_size(NOTE_SIZE))
	var font := UiTheme.medium()
	var label := ChromeRhythm.fit(str(item.get("label", "")), font, NOTE_SIZE, rect.size.x)
	WikiText.fill(note, label,
		Vector2(rect.position.x,
			rect.position.y + ChromeRhythm.row_baseline(rect.size.y, font, NOTE_SIZE)),
		rect.size.x)
	return 1


func _floor_at(index: int, rect: Rect2, item: Dictionary) -> int:
	var select := _select_control(index)
	select.visible = true
	select.set_options([str(item.get("label", ""))], 0, item.get("flag", null) as Texture2D)
	select.set_open(bool(item.get("open", false)))
	select.set_disabled(bool(item.get("disabled", false)))
	select.set_hover(bool(item.get("hover", false)))
	select.settle(rect)
	return 1


func _list_at(index: int, rect: Rect2, item: Dictionary) -> FloorList:
	var list := _list_control(index)
	list.visible = true
	list.touch = bool(item.get("touch", false))
	list.visible_cap = maxi(int(item.get("visible_cap", FloorList.VISIBLE_CAP)), 0)
	list.set_options(item.get("entries", []), int(item.get("chosen", 0)), [],
		int(item.get("marked", -1)))
	list.settle(rect)
	list.move_to_front()
	return list


func _select_control(index: int) -> FloorSelect:
	while _selects.size() <= index:
		var select := FloorSelect.new()
		select.name = "Select%d" % _selects.size()
		_back.add_child(select)
		_selects.append(select)
	return _selects[index] as FloorSelect


func _list_control(index: int) -> FloorList:
	while _lists.size() <= index:
		var list := FloorList.new()
		list.name = "FloorList%d" % _lists.size()
		_popover.add_child(list)
		_lists.append(list)
	return _lists[index] as FloorList


func _chip(index: int) -> ChipPill:
	while _chips.size() <= index:
		var chip := ChipPill.new()
		chip.name = "Chip%d" % _chips.size()
		_overlay.add_child(chip)
		_chips.append(chip)
	return _chips[index] as ChipPill


func _tick(index: int) -> TickButton:
	while _ticks.size() <= index:
		var tick := TickButton.new()
		tick.name = "Tick%d" % _ticks.size()
		_back.add_child(tick)
		_ticks.append(tick)
	return _ticks[index] as TickButton


func _news_card(index: int) -> InterestNewsCard:
	while _news_cards.size() <= index:
		var card := InterestNewsCard.new()
		card.name = "NewsCard%d" % _news_cards.size()
		_back.add_child(card)
		_news_cards.append(card)
	return _news_cards[index] as InterestNewsCard


func _field_slot(index: int) -> Dictionary:
	if index == 0:
		return {"panel": _field, "label": _search, "caret": _caret}
	while _more_fields.size() < index:
		var panel := Panel.new()
		panel.name = "Field%d" % (_more_fields.size() + 1)
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		panel.visible = false
		_back.add_child(panel)
		var label := WikiText.label(panel, "Query", SEARCH_SIZE, true, UiTheme.color(&"dim"))
		label.position = Vector2(12.0, 0.0)
		var caret := WikiText.block(panel, "Caret", UiTheme.color(&"gold"), Vector2.ZERO,
			Vector2(2.0, 1.0))
		caret.visible = false
		_more_fields.append({"panel": panel, "label": label, "caret": caret})
	return _more_fields[index - 1] as Dictionary


func _field_at(index: int, rect: Rect2, value: String, live: bool,
		placeholder: String = "SEARCH CLUBS") -> void:
	var slot := _field_slot(index)
	var panel: Panel = slot["panel"]
	var label: Label = slot["label"]
	var caret: ColorRect = slot["caret"]
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), FIELD_RADIUS,
			UiTheme.color(&"gold") if live else UiTheme.color(&"border")))
	label.text = value if value != "" else placeholder
	label.position = Vector2(12.0, 0.0)
	label.size = Vector2(maxf(rect.size.x - 24.0, 0.0), rect.size.y)
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SEARCH_SIZE))
	WikiText.fill_color(label,
		UiTheme.color(&"text") if value != "" else UiTheme.color(&"dim"))
	caret.visible = live
	if live:
		var px: int = ChromeDensity.read_size(SEARCH_SIZE)
		var typed_w: float = UiTheme.bold().get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT,
			-1, px).x
		caret.position = Vector2(minf(12.0 + typed_w, maxf(rect.size.x - 8.0, 0.0)), 9.0)
		caret.size = Vector2(2.0, maxf(rect.size.y - 18.0, 0.0))
