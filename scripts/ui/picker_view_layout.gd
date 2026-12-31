class_name PickerViewLayout
extends RefCounted


const ARROW := LeagueChromePicker.ARROW

var view = null


func _init(host: Control) -> void:
	view = host


func settle(vp: Vector2) -> void:
	view.size = vp
	view.position = Vector2.ZERO
	var touch := bool(view.sheet.touch)
	var ctx: Dictionary = view.context
	var save_open := bool(ctx.get("save_open", false))
	var has_ctx := str(ctx.get("date", "")) != "" or str(ctx.get("name", "")) != "" \
		or str(ctx.get("season_label", "")) != ""
	var line: String = view.sheet.header_line()
	var plan := LeagueChromePicker.picker_plan(vp, touch, line, save_open, has_ctx)
	_place_header(vp, plan["head"] as Dictionary, touch, line, plan["count"] as Dictionary)
	_place_bar(vp, ctx, save_open, plan)
	var cards: Array = plan["cards"]
	_place_cards(cards)
	_place_arrows(cards, plan["arrow_specs"] as Array)
	_place_between(cards)
	_place_venue(vp, cards)
	_place_winner(plan["winner_specs"] as Array)
	_place_doors(plan["door_specs"] as Array, touch)
	_place_chrome(vp)


func _place_header(vp: Vector2, head: Dictionary, touch: bool, line: String,
		count: Dictionary) -> void:
	var bold := UiTheme.bold()
	var px: int = UiTypography.size(&"meta")
	var hy := float(head["wordmark_y"])
	var ascent: float = ChromeRhythm.ascent(bold, &"meta")
	var head_w: float = ChromeRhythm.width(bold, UiChrome.PRODUCT, &"meta")
	var tail_w: float = ChromeRhythm.width(bold, UiChrome.PRODUCT_TAIL, &"meta")
	var gap: float = float(px) * 0.22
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
		var role: StringName = UiTypography.role_at(int(head["title_size"]))
		if role == &"":
			role = &"hero"
		var size: int = UiTypography.apply(view._title, role)
		view._title.text = "SELECT FIXTURE"
		var title_ascent: float = ChromeRhythm.ascent(bold, role)
		view._title.position = Vector2(0.0, float(head["title_y"]) - title_ascent)
		view._title.size = Vector2(vp.x, float(size) * 1.3)
	_place_count(line, count)
	_place_chips(vp, touch)


func _place_count(line: String, count: Dictionary) -> void:
	var rect: Rect2 = count["rect"]
	view._lane.visible = line != ""
	if line == "":
		return
	view._lane.text = LeagueColumns.fit_name(line, UiTheme.medium(),
		&"caption", maxf(rect.size.x, 1.0))
	view._lane.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	view._lane.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	view._lane.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	view._lane.position = rect.position
	view._lane.size = rect.size


func _place_chips(vp: Vector2, touch: bool) -> void:
	var rows: Array = LeagueCompetitionLabels.competition_rows()
	var count: int = rows.size()
	while view._chips.size() < count:
		var chip: PickerDoor = view._door("chip:%d" % view._chips.size())
		view._chips.append(chip)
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
			PickerDoor.SELECTED if selected else PickerDoor.PLAIN, &"caption")


func _place_steps(vp: Vector2, touch: bool, paged: bool, back: bool, ahead: bool) -> void:
	var rects: Array = LeagueChromePicker.picker_step_rects(vp, touch)
	var specs: Array = [["chips_prev", "‹", paged and back], ["chips_next", "›", paged and ahead]]
	for i in range(specs.size()):
		var door: PickerDoor = view._chrome[str(specs[i][0])]
		door.visible = bool(specs[i][2])
		door.position = (rects[i] as Rect2).position
		door.size = (rects[i] as Rect2).size
		door.setup(str(specs[i][1]), PickerDoor.PLAIN, &"subhead")


func _place_bar(vp: Vector2, ctx: Dictionary, save_open: bool, plan: Dictionary) -> void:
	var margins: Vector4 = DisplayCaps.safe_area_margins(vp)
	if not bool(plan["bar_shown"]):
		view.status_bar.present(false, "", "", "", "", "", vp, margins, false)
		return
	var tip: Array = plan["tip"]
	view.status_bar.present(save_open, str(ctx.get("name", "")),
		str(ctx.get("season_label", "")), str(ctx.get("date", "")), str(tip[0]),
		str(tip[1]), vp, margins, false)


func _place_cards(cards: Array) -> void:
	var empty: bool = view.sheet.ids.is_empty()
	var bold := UiTheme.bold()
	view._empty.visible = empty
	if empty:
		view._empty.position = Vector2(0.0, view.size.y * 0.55
			- ChromeRhythm.ascent(bold, &"section"))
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


func _place_arrows(cards: Array, specs: Array) -> void:
	var empty: bool = view.sheet.ids.is_empty()
	var by_id := {}
	for spec in specs:
		by_id[str((spec as Dictionary)["id"])] = spec["rect"]
	for id in view._arrows:
		var door: PickerDoor = view._arrows[id]
		var on: bool = not empty and by_id.has(str(id))
		door.visible = on
		if not on:
			continue
		var r: Rect2 = by_id[str(id)]
		door.position = r.position
		door.size = r.size
		door.setup("‹" if str(id).ends_with("prev") else "›", PickerDoor.PLAIN, &"title")


func _place_between(cards: Array) -> void:
	var card0: Rect2 = cards[0]
	view._between.position = Vector2(view.size.x * 0.5 - 20.0,
		card0.position.y + card0.size.y * 0.5 - 14.0)
	view._between.size = Vector2(40.0, 28.0)
	view._between.visible = not view.sheet.ids.is_empty()


func _place_venue(vp: Vector2, cards: Array) -> void:
	var empty: bool = view.sheet.ids.is_empty()
	var home: Dictionary = TeamData.get_team(view.sheet.home_id())
	var gap: float = LeagueChromePicker.card_gap(vp)
	var card0: Rect2 = cards[0]
	var text: String = LeagueColumns.fit_caption(
		str(home.get("stadium", "")).to_upper(), UiTheme.medium(), &"caption", gap - 24.0) \
		if not empty else ""
	view._venue.text = text
	view._venue.visible = text != ""
	var y: float = card0.position.y + card0.size.y * 0.5 - ARROW * 0.5 + ARROW + 14.0
	view._venue.position = Vector2(0.0, minf(y, card0.end.y - 18.0))
	view._venue.size = Vector2(vp.x, 16.0)


func _place_winner(specs: Array) -> void:
	for i in range(view._win.size()):
		var door: PickerDoor = view._win[i]
		if i >= specs.size():
			door.visible = false
			continue
		var spec: Dictionary = specs[i]
		var r: Rect2 = spec["rect"]
		var on: bool = str(spec["id"]) == str(view.sheet.winner_mode)
		door.visible = true
		door.position = r.position
		door.size = r.size
		door.name = "Win_" + str(spec["id"])
		door.setup(str(spec["label"]), PickerDoor.SELECTED if on else PickerDoor.PLAIN,
			&"caption")


func _place_doors(specs: Array, touch: bool) -> void:
	for id in ["confirm", "random"]:
		(view._chrome[id] as PickerDoor).visible = false
	for spec in specs:
		var id := str((spec as Dictionary)["id"])
		var door: PickerDoor = view._chrome[id]
		var r: Rect2 = spec["rect"]
		door.visible = true
		door.position = r.position
		door.size = r.size
		if id == "confirm":
			door.setup("KICK OFF", PickerDoor.PRIMARY, &"lead", "" if touch else "ENTER")
		else:
			door.setup("RANDOM", PickerDoor.PLAIN, &"lead", "" if touch else "TAB")


func _place_chrome(vp: Vector2) -> void:
	view._chrome["back"].position = view.sheet.back_rect(vp).position
	view._chrome["back"].size = view.sheet.back_rect(vp).size
	view._chrome["back"].setup("‹  MENU" if bool(view.sheet.back_to_menu) else "‹  BACK",
		PickerDoor.PLAIN, &"body")
	var league := Rect2(vp.x - 24.0 - 138.0, 12.0, 138.0, 44.0)
	view._chrome["league"].position = league.position
	view._chrome["league"].size = league.size
	view._chrome["league"].setup("◈  LEAGUE", PickerDoor.PLAIN, &"body")
