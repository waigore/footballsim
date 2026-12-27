class_name PickerViewLayout
extends RefCounted


const ARROW := 46.0
const GAP := 12.0

var view = null


func _init(host: Control) -> void:
	view = host


func settle(vp: Vector2) -> void:
	view.size = vp
	view.position = Vector2.ZERO
	var touch := bool(view.sheet.touch)
	var head := LeagueChromePicker.picker_header(vp, touch)
	var finger := bool(head["tap"])
	_place_header(vp, head, finger)
	var cards: Array = _card_rects(vp, head, finger)
	var card_bottom: float = (cards[0] as Rect2).end.y
	_place_cards(cards, finger)
	_place_arrows(vp, cards)
	view._between.position = Vector2(vp.x * 0.5 - 20.0, cards[0].position.y + cards[0].size.y * 0.5 - 14.0)
	view._between.size = Vector2(40.0, 28.0)
	view._between.visible = not view.sheet.ids.is_empty()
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
	view._word.position = Vector2(x, hy - ascent)
	view._word.size = Vector2(head_w + 6.0, px * 1.4)
	view._word_tail.position = Vector2(x + head_w + gap, hy - ascent)
	view._word_tail.size = Vector2(tail_w + 6.0, px * 1.4)
	var rule_w := float(head["rule_w"])
	view._rule.position = Vector2(vp.x * 0.5 - rule_w * 0.5, float(head["rule_y"]))
	view._rule.size = Vector2(rule_w, 3.0)
	var show_title := bool(head["title"])
	view._title.visible = show_title
	if show_title:
		var size := int(head["title_size"])
		view._title.text = "SELECT FIXTURE"
		view._title.add_theme_font_size_override("font_size", size)
		var title_ascent: float = bold.get_ascent(size)
		view._title.position = Vector2(0.0, float(head["title_y"]) - title_ascent)
		view._title.size = Vector2(vp.x, size * 1.3)
	view._lane.visible = finger
	if finger:
		var lane_l: float = view.sheet.back_rect(vp).end.x + 16.0
		var lane_r: float = vp.x - 24.0 - 138.0 - 16.0
		var room: float = lane_r - lane_l
		view._lane.visible = room >= 80.0
		if view._lane.visible:
			view._lane.text = LeagueColumns.fit_name(
				LeagueChromePicker.picker_clubs_line(view.sheet), UiTheme.medium(), 10, room)
			view._lane.position = Vector2(lane_l, 40.0 - UiTheme.medium().get_ascent(10))
			view._lane.size = Vector2(room, 16.0)
	_place_chips(vp)


func _place_chips(vp: Vector2) -> void:
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	var count: int = rows.size()
	while view._chips.size() < count:
		var chip: PickerDoor = view._door("chip:%d" % view._chips.size())
		view._chips.append(chip)
	var touch := bool(view.sheet.touch)
	var page := LeagueChromePicker.picker_chip_page(vp, count)
	var first := LeagueChromePicker.picker_chip_first(int(view.sheet.chip_first), page, count)
	var rects: Array = LeagueChromePicker.picker_chip_rects(vp, count, touch, first)
	var show_all: bool = rows.size() >= 2
	_place_steps(vp, touch, show_all and page < count, first > 0, first + page < count)
	for i in range(view._chips.size()):
		var chip: PickerDoor = view._chips[i]
		var on: bool = i < count and show_all and (rects[i] as Rect2).size.x > 0.0
		chip.visible = on
		if not on:
			continue
		var row: Dictionary = rows[i]
		var r: Rect2 = rects[i]
		var selected: bool = str(row["id"]) == str(view.sheet.league_filter)
		chip.name = "Chip_" + str(row["id"])
		chip.position = r.position
		chip.size = r.size
		chip.setup(LeagueCompetitionLabels.competition_chip_label(row, r.size.x),
			PickerDoor.SELECTED if selected else PickerDoor.PLAIN, 10)


func _place_steps(vp: Vector2, touch: bool, paged: bool, back: bool, ahead: bool) -> void:
	var rects: Array = LeagueChromePicker.picker_step_rects(vp, touch)
	var specs: Array = [["chips_prev", "‹", paged and back], ["chips_next", "›", paged and ahead]]
	for i in range(specs.size()):
		var door: PickerDoor = view._chrome[str(specs[i][0])]
		door.visible = bool(specs[i][2])
		door.position = (rects[i] as Rect2).position
		door.size = (rects[i] as Rect2).size
		door.setup(str(specs[i][1]), PickerDoor.PLAIN, 18)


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
	var empty: bool = view.sheet.ids.is_empty()
	var bold := UiTheme.bold()
	view._empty.visible = empty
	if empty:
		view._empty.position = Vector2(0.0, view.size.y * 0.55 - bold.get_ascent(20))
		view._empty.size = Vector2(view.size.x, 28.0)
	for side in [0, 1]:
		var card: PickerCard = view._cards[side]
		card.visible = not empty
		if empty:
			continue
		var r: Rect2 = cards[side]
		card.position = r.position
		card.size = r.size
		var club: String = view.sheet.home_id() if side == 0 else view.sheet.away_id()
		var team: Dictionary = TeamData.get_team(club)
		card.show_team(team, side, view.sheet.followed.has(club), club)


func _place_arrows(vp: Vector2, cards: Array) -> void:
	var empty: bool = view.sheet.ids.is_empty()
	var ay: float = cards[0].position.y + cards[0].size.y * 0.5 - ARROW * 0.5
	var spans := {
		"home_prev": cards[0].position.x - ARROW - GAP,
		"home_next": cards[0].end.x + GAP,
		"away_prev": cards[1].position.x - ARROW - GAP,
		"away_next": cards[1].end.x + GAP,
	}
	for id in view._arrows:
		var door: PickerDoor = view._arrows[id]
		door.visible = not empty
		if empty:
			continue
		door.position = Vector2(float(spans[id]), ay)
		door.size = Vector2(ARROW, ARROW)
		door.setup("‹" if id.ends_with("prev") else "›", PickerDoor.PLAIN, 24)


func _place_venue(vp: Vector2, cards: Array, card_bottom: float) -> void:
	var empty: bool = view.sheet.ids.is_empty()
	var home: Dictionary = TeamData.get_team(view.sheet.home_id())
	var gap: float = clampf(vp.x * 0.14, 130.0, 220.0)
	var text: String = LeagueColumns.fit_caption(
		str(home.get("stadium", "")).to_upper(), UiTheme.medium(), 10, gap - 24.0) if not empty else ""
	view._venue.text = text
	view._venue.visible = text != ""
	var ay: float = cards[0].position.y + cards[0].size.y * 0.5 - ARROW * 0.5
	view._venue.position = Vector2(0.0, ay + ARROW + 14.0)
	view._venue.size = Vector2(vp.x, 16.0)


func _place_winner(vp: Vector2, card_bottom: float, finger: bool) -> void:
	var rects: Array = LeagueChromePicker.winner_rects(vp, card_bottom, finger)
	for i in range(view._win.size()):
		var door: PickerDoor = view._win[i]
		var spec: Dictionary = rects[i]
		var r: Rect2 = spec["rect"]
		var on: bool = str(spec["id"]) == str(view.sheet.winner_mode)
		door.position = r.position
		door.size = r.size
		door.name = "Win_" + str(spec["id"])
		door.setup(str(spec["label"]), PickerDoor.SELECTED if on else PickerDoor.PLAIN, 10)


func _place_doors(vp: Vector2, card_bottom: float, finger: bool) -> void:
	var specs: Array = LeagueChromePicker.picker_doors(vp, card_bottom, finger)
	for spec in specs:
		var id := str(spec["id"])
		var door: PickerDoor = view._chrome[id]
		var r: Rect2 = spec["rect"]
		door.position = r.position
		door.size = r.size
		if id == "confirm":
			door.setup("KICK OFF", PickerDoor.PRIMARY, 16, "" if bool(view.sheet.touch) else "ENTER")
		else:
			door.setup("RANDOM", PickerDoor.PLAIN, 16, "" if bool(view.sheet.touch) else "TAB")


func _place_chrome(vp: Vector2) -> void:
	view._chrome["back"].position = view.sheet.back_rect(vp).position
	view._chrome["back"].size = view.sheet.back_rect(vp).size
	view._chrome["back"].setup("‹  MENU" if bool(view.sheet.back_to_menu) else "‹  BACK", PickerDoor.PLAIN, 13)
	var league := Rect2(vp.x - 24.0 - 138.0, 12.0, 138.0, 44.0)
	view._chrome["league"].position = league.position
	view._chrome["league"].size = league.size
	view._chrome["league"].setup("◈  LEAGUE", PickerDoor.PLAIN, 13)


static func hints_floor(vp: Vector2) -> float:
	return ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))


func _place_hints(vp: Vector2, finger: bool) -> void:
	var specs: Array = LeagueChromePicker.picker_hints(view.sheet, bool(view.sheet.touch), bool(view.sheet.back_to_menu))
	for i in range(view._hints.size()):
		var hint: Label = view._hints[i]
		var on := i < specs.size()
		hint.visible = on
		if not on:
			continue
		var spec: Array = specs[i]
		hint.text = str(spec[1])
		hint.add_theme_font_size_override("font_size", int(spec[2]))
		hint.add_theme_color_override("font_color", spec[3] as Color)
		hint.position = Vector2(0.0, hints_floor(vp) + float(spec[0]))
		hint.size = Vector2(vp.x, 16.0)
