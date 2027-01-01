class_name NewsBoard
extends Control


const TITLE_ROLE := &"title"
const DECK_ROLE := &"meta"
const PARAGRAPH_ROLE := &"meta"
const FACT_STACK := 520.0

var note_size := &"caption"
var touch := false
var screen: Object = null

var _rows: Array = []
var _labels: Array = []
var _doors: Array = []
var _fields: Array = []
var _chips: Array = []
var _cards: Array[NewsHeroCard] = []
var _words: Array = []


func _init() -> void:
	name = "NewsBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array, vp: Vector2) -> void:
	size = Vector2(maxf(vp.x, 1.0), maxf(vp.y, 1.0))
	var used := {"row": 0, "label": 0, "door": 0, "field": 0, "chip": 0, "card": 0, "word": 0}
	for raw in items:
		var item: Dictionary = raw
		var rect: Rect2 = item.get("rect", Rect2())
		var kind := str(item.get("kind", ""))
		match kind:
			"caption", "note", "title":
				MarketBoardChrome.text_at(_label(used["label"]), rect, kind, item, note_size)
				used["label"] += 1
			"button":
				MarketBoardChrome.door_at(_door(used["door"]), rect, item)
				used["door"] += 1
			"field":
				MarketBoardChrome.field_at(_field(used["field"]), rect, item)
				used["field"] += 1
			"chip":
				var chip := _chip(used["chip"])
				var chip_text := chip.get_node_or_null("Text") as Label
				if chip_text != null:
					UiTypography.apply(chip_text, EuropeChromeParts.CHIP_SIZE)
				EuropeStagePillView.paint_chip(chip, rect, item)
				if chip_text != null:
					if not bool(item.get("selected", false)):
						chip_text.add_theme_color_override("font_color", UiTheme.color(&"text"))
				used["chip"] += 1
			"news_hero", "news_card", "news_reader":
				_card_at(_card(used["card"]), rect, item)
				used["card"] += 1
			"news_title", "news_deck", "news_para":
				_word_at(_word(used["word"]), rect, kind, item)
				used["word"] += 1
			"news_row", "news_fact", "news_stage", "step":
				_news_row_at(_row(used["row"]), rect, kind, item)
				used["row"] += 1
	BoardPool.hide_tail(_labels, used["label"])
	BoardPool.hide_tail(_rows, used["row"])
	BoardPool.hide_tail(_doors, used["door"])
	BoardPool.hide_tail(_chips, used["chip"])
	BoardPool.hide_tail(_words, used["word"])
	for i in range(used["card"], _cards.size()):
		(_cards[i] as NewsHeroCard).visible = false
	for i in range(used["field"], _fields.size()):
		var panel: Control = (_fields[i] as Dictionary).get("panel") as Control
		if panel != null:
			panel.visible = false


func _on_card_pressed(article_id: int) -> void:
	if screen == null or article_id <= 0:
		return
	if str(screen.mode) == LeagueScreen.MODE_NEWS_ARTICLE:
		return
	LeagueDoors.press(screen, "news:open:%d" % article_id)


func _card(index: int) -> NewsHeroCard:
	if _cards.size() <= index:
		var card := NewsHeroCard.new()
		card.name = "Card%d" % index
		add_child(card)
		card.card_pressed.connect(_on_card_pressed)
		_cards.append(card)
	return _cards[index]


func _card_at(card: NewsHeroCard, rect: Rect2, item: Dictionary) -> void:
	var entry: Dictionary = item.get("entry", {})
	var article: Dictionary = entry.get("article", {})
	var facts: Dictionary = entry.get("facts", {})
	var copy: Dictionary = entry.get("copy", {})
	var variant := str(item.get("variant", "card"))
	var reader := NewsHeroCard.resolve_variant(variant) == NewsHeroCard.VARIANT_BANNER
	card.position = rect.position
	card.size = rect.size
	card.visible = true
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE if reader else Control.MOUSE_FILTER_STOP
	card.focus_mode = Control.FOCUS_NONE if reader else Control.FOCUS_ALL
	card.mouse_default_cursor_shape = Control.CURSOR_ARROW if reader \
		else Control.CURSOR_POINTING_HAND
	card.show_article(article, facts, copy, variant, "", bool(entry.get("unread", false)), touch)


func _word_at(label: Label, rect: Rect2, kind: String, item: Dictionary) -> void:
	var text := str(item.get("text", ""))
	label.visible = text != ""
	if text == "":
		return
	var role: StringName = PARAGRAPH_ROLE
	var ink: Color = UiTheme.color(&"text")
	if kind == "news_title":
		role = TITLE_ROLE
	elif kind == "news_deck":
		role = DECK_ROLE
		ink = UiTheme.color(&"soft")
	label.position = rect.position
	label.size = rect.size
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.clip_text = false
	label.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	WikiText.style(label, role, true, ink)
	label.text = text


func _news_row_at(row: SheetRow, rect: Rect2, kind: String, item: Dictionary) -> void:
	if kind == "step":
		MarketBoardRows.paint(row, rect, "step", item)
		return
	var data: Dictionary = item.get("row", {})
	match kind:
		"news_row":
			var fresh := bool(data.get("new", false))
			var date_label := str(data.get("date_label", ""))
			var right := "NEW · %s" % date_label if date_label != "" else ("NEW" if fresh else "")
			row.show_row(rect, str(data.get("headline", "")), right, {
				"body": true, "left_size": &"label", "left_bold": true,
				"left_ink": UiTheme.color(&"text"), "right_size": &"caption", "right_bold": fresh,
				"right_ink": UiTheme.color(&"gold") if fresh else UiTheme.color(&"dim")})
		"news_fact":
			var label := str(data.get("label", ""))
			var value := str(data.get("value", ""))
			if rect.size.x < FACT_STACK:
				row.show_row(rect, label, "", {"body": true, "left_size": &"caption",
					"left_bold": true, "left_ink": UiTheme.color(&"gold"), "sub_left": value,
					"sub_size": &"meta", "sub_bold": true, "sub_left_ink": UiTheme.color(&"text"),
					"sub_wrap": true})
			else:
				row.show_row(rect, label, value, {"body": true, "left_size": &"caption",
					"left_bold": true, "left_ink": UiTheme.color(&"gold"), "right_size": &"meta",
					"right_bold": true, "right_ink": UiTheme.color(&"text")})
		"news_stage":
			var current := bool(data.get("current", false))
			row.show_row(rect, str(data.get("date_label", "")), "", {
				"body": true, "left_size": &"caption", "left_bold": current,
				"left_ink": UiTheme.color(&"gold") if current else UiTheme.color(&"dim"),
				"pickable": current, "selected": current,
				"sub_left": str(data.get("text", "")), "sub_size": &"label", "sub_bold": false,
				"sub_left_ink": UiTheme.color(&"text"), "sub_wrap": true})


func _label(index: int) -> Label:
	return WikiNodePool.borrow(_labels, self, "Text", index, func() -> Control:
		var label := WikiText.new_label(note_size, false, UiTheme.color(&"soft"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return label) as Label


func _row(index: int) -> SheetRow:
	return WikiNodePool.borrow(_rows, self, "Row", index,
		func() -> Control: return SheetRow.new()) as SheetRow


func _field(index: int) -> Dictionary:
	while _fields.size() <= index:
		_fields.append(MarketBoardChrome.make_field(self, _fields.size()))
	return _fields[index] as Dictionary


func _door(index: int) -> Panel:
	return WikiNodePool.borrow(_doors, self, "Door", index, func() -> Control:
		var door := Panel.new()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(door, "Text", &"label", true, UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return door) as Panel


func _chip(index: int) -> Panel:
	return WikiNodePool.borrow(_chips, self, "Chip", index,
		func() -> Control: return EuropeChromeParts.chip()) as Panel


func _word(index: int) -> Label:
	return WikiNodePool.borrow(_words, self, "Word", index, func() -> Control:
		var label := WikiText.new_label(PARAGRAPH_ROLE, false, UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		return label) as Label
