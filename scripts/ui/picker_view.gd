class_name PickerView
extends Control

const ARROW := 46.0
const GAP := 12.0

var sheet = null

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
	_build()


func _build() -> void:
	_word = _label("Word", 12, HORIZONTAL_ALIGNMENT_LEFT)
	_word.text = UiChrome.PRODUCT
	_word.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(_word)
	_word_tail = _label("WordTail", 12, HORIZONTAL_ALIGNMENT_LEFT)
	_word_tail.text = UiChrome.PRODUCT_TAIL
	_word_tail.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_word_tail)
	_rule = ColorRect.new()
	_rule.color = UiTheme.color(&"gold")
	_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rule)
	_title = _label("Title", 38, HORIZONTAL_ALIGNMENT_CENTER)
	add_child(_title)
	_lane = _label("Lane", 10, HORIZONTAL_ALIGNMENT_CENTER)
	_lane.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_lane)
	_between = _label("Between", 22, HORIZONTAL_ALIGNMENT_CENTER)
	_between.text = "v"
	_between.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_between)
	_venue = _label("Venue", 10, HORIZONTAL_ALIGNMENT_CENTER)
	_venue.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_venue)
	_empty = _label("Empty", 20, HORIZONTAL_ALIGNMENT_CENTER)
	_empty.text = "NO SQUAD DATA"
	_empty.add_theme_color_override("font_color", UiTheme.color(&"dim"))
	add_child(_empty)

	for side in [0, 1]:
		var card := PickerCard.new()
		card.name = "Card%d" % side
		add_child(card)
		_cards.append(card)

	for id in ["back", "league", "confirm", "random"]:
		_chrome[id] = _door(id)
	for id in ["home_prev", "home_next", "away_prev", "away_next"]:
		_arrows[id] = _door(id)
	for i in range(2):
		_win.append(_door("win:%d" % i))
	for i in range(3):
		_hints.append(_label("Hint%d" % i, 10, HORIZONTAL_ALIGNMENT_CENTER))
		_hints[i].add_theme_color_override("font_color", UiTheme.color(&"dim"))


func _door(id: String) -> PickerDoor:
	var door := PickerDoor.new()
	door.name = "Door_" + id
	add_child(door)
	return door


func settle(vp: Vector2) -> void:
	size = vp
	position = Vector2.ZERO
	var touch := bool(sheet.touch)
	var head := LeagueChrome.picker_header(vp, touch)
	var finger := bool(head["tap"])
	_place_header(vp, head, finger)
	var cards: Array = _card_rects(vp, head, finger)
	var card_bottom: float = (cards[0] as Rect2).end.y
	_place_cards(cards, finger)
	_place_arrows(vp, cards)
	_between.position = Vector2(vp.x * 0.5 - 20.0, cards[0].position.y + cards[0].size.y * 0.5 - 14.0)
	_between.size = Vector2(40.0, 28.0)
	_between.visible = not sheet.ids.is_empty()
	_place_venue(vp, cards, card_bottom)
	_place_winner(vp, card_bottom, finger)
	_place_doors(vp, card_bottom, finger)
	_place_chrome(vp)
	_place_hints(vp, finger)


func _place_header(vp: Vector2, head: Dictionary, finger: bool) -> void:
	var bold := UiTheme.bold()
	var px := 12
	var hy := float(head["wordmark_y"])
	var ascent: float = bold.get_ascent(px)
	var head_w: float = bold.get_string_size(UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var tail_w: float = bold.get_string_size(UiChrome.PRODUCT_TAIL, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var gap: float = px * 0.22
	var total: float = head_w + gap + tail_w
	var x: float = vp.x * 0.5 - total * 0.5
	_word.position = Vector2(x, hy - ascent)
	_word.size = Vector2(head_w + 6.0, px * 1.4)
	_word_tail.position = Vector2(x + head_w + gap, hy - ascent)
	_word_tail.size = Vector2(tail_w + 6.0, px * 1.4)
	var rule_w := float(head["rule_w"])
	_rule.position = Vector2(vp.x * 0.5 - rule_w * 0.5, float(head["rule_y"]))
	_rule.size = Vector2(rule_w, 3.0)
	var show_title := bool(head["title"])
	_title.visible = show_title
	if show_title:
		var size := int(head["title_size"])
		_title.text = "SELECT FIXTURE"
		_title.add_theme_font_size_override("font_size", size)
		var title_ascent: float = bold.get_ascent(size)
		_title.position = Vector2(0.0, float(head["title_y"]) - title_ascent)
		_title.size = Vector2(vp.x, size * 1.3)
	_lane.visible = finger
	if finger:
		var lane_l: float = sheet.back_rect(vp).end.x + 16.0
		var lane_r: float = vp.x - 24.0 - 138.0 - 16.0
		var room: float = lane_r - lane_l
		_lane.visible = room >= 80.0
		if _lane.visible:
			_lane.text = LeagueColumns.fit_name(
				LeagueChrome.picker_clubs_line(sheet), UiTheme.medium(), 10, room)
			_lane.position = Vector2(lane_l, 40.0 - UiTheme.medium().get_ascent(10))
			_lane.size = Vector2(room, 16.0)
	_place_chips(vp)


func _place_chips(vp: Vector2) -> void:
	var rows: Array = LeagueChrome.competition_rows()
	var count: int = rows.size()
	while _chips.size() < count:
		var chip := _door("chip:%d" % _chips.size())
		_chips.append(chip)
	var rects: Array = LeagueChrome.picker_chip_rects(vp, count, bool(sheet.touch))
	var show_all: bool = rows.size() >= 2
	for i in range(_chips.size()):
		var chip: PickerDoor = _chips[i]
		var on: bool = i < count and show_all
		chip.visible = on
		if not on:
			continue
		var row: Dictionary = rows[i]
		var r: Rect2 = rects[i]
		var selected: bool = str(row["id"]) == str(sheet.league_filter)
		chip.name = "Chip_" + str(row["id"])
		chip.position = r.position
		chip.size = r.size
		chip.setup(LeagueChrome.competition_chip_label(row, r.size.x),
			PickerDoor.SELECTED if selected else PickerDoor.PLAIN, 10)


func _card_rects(vp: Vector2, head: Dictionary, finger: bool) -> Array:
	var card_w: float = minf(vp.x * 0.30, 460.0)
	var card_h: float = minf(vp.y * 0.32, 250.0)
	var gap: float = clampf(vp.x * 0.14, 130.0, 220.0)
	var card_y: float = vp.y * 0.42 - card_h * 0.5
	if finger:
		card_y = maxf(card_y, float(head["rule_y"]) + 6.0)
	return [
		Rect2(vp.x * 0.5 - gap * 0.5 - card_w, card_y, card_w, card_h),
		Rect2(vp.x * 0.5 + gap * 0.5, card_y, card_w, card_h),
	]


func _place_cards(cards: Array, finger: bool) -> void:
	var empty: bool = sheet.ids.is_empty()
	var bold := UiTheme.bold()
	_empty.visible = empty
	if empty:
		_empty.position = Vector2(0.0, size.y * 0.55 - bold.get_ascent(20))
		_empty.size = Vector2(size.x, 28.0)
	for side in [0, 1]:
		var card: PickerCard = _cards[side]
		card.visible = not empty
		if empty:
			continue
		var r: Rect2 = cards[side]
		card.position = r.position
		card.size = r.size
		var club: String = sheet.home_id() if side == 0 else sheet.away_id()
		var team: Dictionary = TeamData.get_team(club)
		card.show_team(team, side, sheet.followed.has(club))


func _place_arrows(vp: Vector2, cards: Array) -> void:
	var empty: bool = sheet.ids.is_empty()
	var ay: float = cards[0].position.y + cards[0].size.y * 0.5 - ARROW * 0.5
	var spans := {
		"home_prev": cards[0].position.x - ARROW - GAP,
		"home_next": cards[0].end.x + GAP,
		"away_prev": cards[1].position.x - ARROW - GAP,
		"away_next": cards[1].end.x + GAP,
	}
	for id in _arrows:
		var door: PickerDoor = _arrows[id]
		door.visible = not empty
		if empty:
			continue
		door.position = Vector2(float(spans[id]), ay)
		door.size = Vector2(ARROW, ARROW)
		door.setup("‹" if id.ends_with("prev") else "›", PickerDoor.PLAIN, 24)


func _place_venue(vp: Vector2, cards: Array, card_bottom: float) -> void:
	var empty: bool = sheet.ids.is_empty()
	var home: Dictionary = TeamData.get_team(sheet.home_id())
	var gap: float = clampf(vp.x * 0.14, 130.0, 220.0)
	var text: String = LeagueColumns.fit_caption(
		str(home.get("stadium", "")).to_upper(), UiTheme.medium(), 10, gap - 24.0) if not empty else ""
	_venue.text = text
	_venue.visible = text != ""
	var ay: float = cards[0].position.y + cards[0].size.y * 0.5 - ARROW * 0.5
	_venue.position = Vector2(0.0, ay + ARROW + 14.0)
	_venue.size = Vector2(vp.x, 16.0)


func _place_winner(vp: Vector2, card_bottom: float, finger: bool) -> void:
	var rects: Array = LeagueChrome.winner_rects(vp, card_bottom, finger)
	for i in range(_win.size()):
		var door: PickerDoor = _win[i]
		var spec: Dictionary = rects[i]
		var r: Rect2 = spec["rect"]
		var on: bool = str(spec["id"]) == str(sheet.winner_mode)
		door.position = r.position
		door.size = r.size
		door.name = "Win_" + str(spec["id"])
		door.setup(str(spec["label"]), PickerDoor.SELECTED if on else PickerDoor.PLAIN, 10)


func _place_doors(vp: Vector2, card_bottom: float, finger: bool) -> void:
	var specs: Array = LeagueChrome.picker_doors(vp, card_bottom, finger)
	for spec in specs:
		var id := str(spec["id"])
		var door: PickerDoor = _chrome[id]
		var r: Rect2 = spec["rect"]
		door.position = r.position
		door.size = r.size
		if id == "confirm":
			door.setup("KICK OFF", PickerDoor.PRIMARY, 16, "" if bool(sheet.touch) else "ENTER")
		else:
			door.setup("RANDOM", PickerDoor.PLAIN, 16, "" if bool(sheet.touch) else "TAB")


func _place_chrome(vp: Vector2) -> void:
	_chrome["back"].position = sheet.back_rect(vp).position
	_chrome["back"].size = sheet.back_rect(vp).size
	_chrome["back"].setup("‹  MENU" if bool(sheet.back_to_menu) else "‹  BACK", PickerDoor.PLAIN, 13)
	var league := Rect2(vp.x - 24.0 - 138.0, 12.0, 138.0, 44.0)
	_chrome["league"].position = league.position
	_chrome["league"].size = league.size
	_chrome["league"].setup("◈  LEAGUE", PickerDoor.PLAIN, 13)


func _place_hints(vp: Vector2, finger: bool) -> void:
	var specs: Array = LeagueChrome.picker_hints(sheet, bool(sheet.touch), bool(sheet.back_to_menu))
	for i in range(_hints.size()):
		var hint: Label = _hints[i]
		var on := i < specs.size()
		hint.visible = on
		if not on:
			continue
		var spec: Array = specs[i]
		hint.text = str(spec[1])
		hint.add_theme_font_size_override("font_size", int(spec[2]))
		hint.add_theme_color_override("font_color", spec[3] as Color)
		hint.position = Vector2(0.0, vp.y + float(spec[0]))
		hint.size = Vector2(vp.x, 16.0)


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
	for sign in ["back", "league", "confirm", "random"]:
		var door: PickerDoor = _chrome[sign]
		if door.visible:
			out.append({"id": sign, "rect": _rect_of(door)})
	var rows: Array = LeagueChrome.competition_rows()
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
		var rows: Array = LeagueChrome.competition_rows()
		var chip_id: String = "league:" + str(rows[i]["id"]) if i < rows.size() else ""
		(_chips[i] as PickerDoor).set_hover(hit_id == chip_id)


func _label(node_name: String, px: int, align: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.horizontal_alignment = align
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", px)
	return label
