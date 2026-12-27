class_name PickerView
extends Control

const CHROME: Array = ["back", "league", "confirm", "random", "chips_prev", "chips_next"]

var sheet = null
var layout: PickerViewLayout = null

var _word: Label = null
var _word_tail: Label = null
var _rule: ColorRect = null
var _title: Label = null
var _lane: Label = null
var _between: Label = null
var _venue: Label = null
var _empty: Label = null
var _cards: Array = []
var _arrows: Dictionary = {}
var _chrome: Dictionary = {}
var _chips: Array = []
var _win: Array = []
var _hints: Array = []


func _init(host: Control) -> void:
	sheet = host
	name = "View"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	layout = PickerViewLayout.new(self)
	_build()


func _build() -> void:
	_word = LeafText.label("Word", 12, HORIZONTAL_ALIGNMENT_LEFT, false)
	_word.text = UiChrome.PRODUCT
	_word.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_word)
	_word_tail = LeafText.label("WordTail", 12, HORIZONTAL_ALIGNMENT_LEFT, false)
	_word_tail.text = UiChrome.PRODUCT_TAIL
	_word_tail.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_word_tail)
	_rule = ColorRect.new()
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	_title = LeafText.label("Title", 38, HORIZONTAL_ALIGNMENT_CENTER, false)
	add_child(_title)
	_lane = LeafText.label("Lane", 10, HORIZONTAL_ALIGNMENT_CENTER, false)
	_lane.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_lane)
	_between = LeafText.label("Between", 22, HORIZONTAL_ALIGNMENT_CENTER, false)
	_between.text = "v"
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_between)
	_venue = LeafText.label("Venue", 10, HORIZONTAL_ALIGNMENT_CENTER, false)
	_venue.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_venue)
	_empty = LeafText.label("Empty", 20, HORIZONTAL_ALIGNMENT_CENTER, false)
	_empty.text = "NO SQUAD DATA"
	_empty.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_empty)

	for side in [0, 1]:
		var card := PickerCard.new()
		card.name = "Card%d" % side
		add_child(card)
		_cards.append(card)

	for id in CHROME:
		_chrome[id] = _door(id)
	for id in ["home_prev", "home_next", "away_prev", "away_next"]:
		_arrows[id] = _door(id)
	for i in range(2):
		_win.append(_door("win:%d" % i))
	for i in range(3):
		_hints.append(LeafText.label("Hint%d" % i, 10, HORIZONTAL_ALIGNMENT_CENTER, true))
		_hints[i].add_theme_color_override("font_color", UiTheme.color(&"dim"))


func _door(id: String) -> PickerDoor:
	var door := PickerDoor.new()
	door.name = "Door_" + id
	add_child(door)
	return door


func settle(vp: Vector2) -> void:
	if layout != null:
		layout.settle(vp)


func all_buttons() -> Array:
	var out: Array = []
	if not sheet.ids.is_empty():
		out.append({"id": "team_home", "rect": Rect2(_cards[0].position, _cards[0].size)})
		out.append({"id": "team_away", "rect": Rect2(_cards[1].position, _cards[1].size)})
		for id in _arrows:
			if (_arrows[id] as PickerDoor).visible:
				out.append({"id": id, "rect": _rect_of(_arrows[id])})
		for door in _win:
			if door.visible:
				out.append({"id": _win_id(door), "rect": _rect_of(door)})
	for sign in CHROME:
		var door: PickerDoor = _chrome[sign]
		if door.visible:
			out.append({"id": sign, "rect": _rect_of(door)})
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	for i in range(_chips.size()):
		var chip: PickerDoor = _chips[i]
		if chip.visible and i < rows.size():
			out.append({"id": "league:" + str(rows[i]["id"]), "rect": _rect_of(chip)})
	return out


func _win_id(door: Node) -> String:
	return "win:" + str(door.name).trim_prefix("Win_")


func _rect_of(door: Control) -> Rect2:
	return Rect2(door.position, door.size)


func rect_for(id: String) -> Rect2:
	for item in all_buttons():
		if str(item["id"]) == id:
			return item["rect"]
	return Rect2()


func hit(p: Vector2) -> String:
	for item in all_buttons():
		if (item["rect"] as Rect2).has_point(p):
			return str(item["id"])
	return ""


func set_mouse(p: Vector2) -> void:
	var hit_id := hit(p)
	for id in _arrows:
		(_arrows[id] as PickerDoor).set_hover(hit_id == id)
	for id in _chrome:
		(_chrome[id] as PickerDoor).set_hover(hit_id == id)
	for door in _win:
		door.set_hover(hit_id == _win_id(door))
	for i in range(_chips.size()):
		var rows: Array = LeagueCompetitionLabels.competition_rows()
		var chip_id: String = "league:" + str(rows[i]["id"]) if i < rows.size() else ""
		(_chips[i] as PickerDoor).set_hover(hit_id == chip_id)
