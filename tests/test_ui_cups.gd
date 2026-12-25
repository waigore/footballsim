extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueCupsSheet.new()
var round_sheet := LeagueCupSheet.new()
var bracket := LeagueCupBracket.new()


func before_all() -> void:
	add_child(sheet.strip)
	add_child(round_sheet.strip)
	add_child(bracket.strip)


func after_all() -> void:
	if is_instance_valid(sheet.strip):
		sheet.strip.queue_free()
	if is_instance_valid(round_sheet.strip):
		round_sheet.strip.queue_free()
	if is_instance_valid(bracket.strip):
		bracket.strip.queue_free()


func _cup(id: String, pending: bool = true, complete: bool = false) -> Dictionary:
	return {"id": id, "name": "%s CUP" % id.to_upper(), "full": "%s Cup" % id.capitalize(),
		"complete": complete, "pending_draw": pending, "stage_name": "FIRST ROUND",
		"next_date": "2026-11-07", "clubs": 80, "winner": "Arsenal"}


func _open(vp: Vector2, cups: Array, touch: bool = false) -> Array:
	sheet.strip.size = vp
	var items: Array = sheet.cups_layout(vp, {"cups": cups, "touch": touch})
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	sheet.strip.settle(content)
	return content


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_a_card_per_cup_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var content := _open(vp, [_cup("FAC"), _cup("EFLC")])
		var rects := _of_kind(content, "cup_card")
		var cards := _shown(sheet.strip._cards)
		assert_eq(cards.size(), 2, "a cup lost its card at %s" % vp)
		for i in range(2):
			var card := cards[i] as CupCard
			assert_eq(card.position, (rects[i] as Dictionary)["rect"].position,
				"card %d left its layout rect at %s" % [i, vp])
			assert_eq(card.size, (rects[i] as Dictionary)["rect"].size,
				"card %d lost its layout size at %s" % [i, vp])


func test_a_card_reads_its_cup_name_and_metadata() -> void:
	_open(DESKTOP, [_cup("FAC")])
	var card := _shown(sheet.strip._cards)[0] as CupCard
	assert_eq(card._name.text, "FAC CUP", "the card lost the cup name")
	assert_eq(card._full.text, "Fac Cup", "the card lost the long cup name")
	assert_eq(card._stage.text, "FIRST ROUND", "the card lost its stage")
	assert_true(card._line.text.contains("80 CLUBS IN"),
		"the card lost its field size: %s" % card._line.text)


func test_a_pending_draw_shows_the_reveal_chip_on_gold() -> void:
	_open(DESKTOP, [_cup("FAC", true)])
	var card := _shown(sheet.strip._cards)[0] as CupCard
	assert_eq(card._stripe.color, UiTheme.color(&"gold"), "a pending draw lost its gold stripe")
	assert_eq(card._hint.text, "THE DRAW IS READY", "a pending draw does not say the draw is ready")
	var chips := _shown(sheet.strip._chips)
	assert_eq(chips.size(), 1, "a pending draw lost its REVEAL DRAW chip")
	assert_eq((chips[0] as ChipPill).label.text, "REVEAL DRAW", "the chip lost its label")


func test_a_settled_cup_reads_its_winner_without_a_chip() -> void:
	_open(DESKTOP, [_cup("FAC", false, true)])
	var card := _shown(sheet.strip._cards)[0] as CupCard
	assert_eq(card._stripe.color, UiTheme.color(&"panel_light"),
		"a settled cup kept the gold stripe")
	assert_true(card._line.text.contains("WINNER"),
		"a settled cup lost its winner: %s" % card._line.text)
	assert_eq(card._line.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the winner line is not gold")
	assert_eq(_shown(sheet.strip._chips).size(), 0, "a settled cup kept a reveal chip")


func test_an_empty_save_reads_the_no_cups_note() -> void:
	_open(DESKTOP, [])
	assert_true(sheet.strip._note.visible, "the no-cups note was left hidden")
	assert_true(sheet.strip._note.text.contains("no domestic cups"),
		"the note does not explain the empty save: %s" % sheet.strip._note.text)
	assert_eq(_shown(sheet.strip._cards).size(), 0, "an empty save left a card on screen")


func test_the_pool_shrinks_back_when_cups_leave() -> void:
	_open(DESKTOP, [_cup("FAC"), _cup("EFLC"), _cup("CS")])
	var pooled := sheet.strip._cards.size()
	_open(DESKTOP, [_cup("FAC")])
	assert_eq(sheet.strip._cards.size(), pooled, "the card pool was rebuilt instead of reused")
	var cards := _shown(sheet.strip._cards)
	assert_eq(cards.size(), 1, "a dropped cup kept its card")
	assert_true((cards[0] as CupCard)._name.text.begins_with("FAC"),
		"the surviving card is the wrong cup")


func _tie(index: int, played: bool = false) -> Dictionary:
	var data := {
		"index": index, "home": "ARS", "away": "CFC",
		"home_name": "Arsenal", "away_name": "Chelsea",
		"played": played, "home_goals": 0, "away_goals": 0, "winner": "",
		"pens_home": -1, "pens_away": -1, "extra_time": false, "legs": 1,
		"played_fixture": "" if not played else "fx%d" % index,
	}
	if played:
		data["home_goals"] = 2
		data["away_goals"] = 1
		data["winner"] = "ARS"
	return data


func _round(selected: bool = true, ties: Array = []) -> Dictionary:
	return {"id": "R1", "name": "FIRST ROUND", "date": "2026-11-07", "count": 2,
		"complete": false, "selected": selected, "drawn": true, "legs": 1, "ties": ties}


func _round_view(played: bool = false) -> Dictionary:
	return {"id": "FAC", "name": "FA CUP", "rounds": [_round()],
		"ties": [_tie(0, played), _tie(1, played)], "field": "80 CLUBS IN",
		"inactive": false, "touch": false}


func _round_open(vp: Vector2, view: Dictionary) -> Array:
	round_sheet.strip.size = vp
	var items: Array = round_sheet.cup_layout(vp, view)
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	return content


func _band_named(text: String) -> Label:
	for node in round_sheet.strip._bands:
		var label := node as Label
		if label.visible and label.text.begins_with(text):
			return label
	return null


func test_the_round_band_and_its_draw_chip_land_on_their_rects() -> void:
	for vp in VIEWPORTS:
		var content := _round_open(vp, _round_view())
		var rounds := _of_kind(content, "round")
		var bands := _shown(round_sheet.strip._bands)
		assert_eq(bands.size(), 2, "the round band and the field line lost a row at %s" % vp)
		var band := _band_named("FIRST ROUND")
		assert_eq(band.text, LeagueCupSheet.round_caption(_round()),
			"the selected round lost its caption at %s" % vp)
		assert_eq(band.get_theme_color("font_color"), UiTheme.color(&"gold"),
			"the selected round is not gold at %s" % vp)
		assert_eq(band.position.y, (rounds[0] as Dictionary)["rect"].position.y + 13.0
			- band.get_theme_font("font").get_ascent(10), "the round band left its rect at %s" % vp)
		var chips := _shown(round_sheet.strip._chips)
		assert_eq(chips.size(), 1, "the drawn round lost its DRAW chip at %s" % vp)
		assert_eq((chips[0] as ChipPill).label.text, "REVEAL DRAW",
			"the selected round chip is not a reveal at %s" % vp)


func test_a_played_tie_reads_its_teams_and_score() -> void:
	var content := _round_open(DESKTOP, _round_view(true))
	var ties := _of_kind(content, "tie")
	var cards := _shown(round_sheet.strip._ties)
	assert_eq(cards.size(), 2, "a played round lost a tie")
	var card := cards[0] as CupTieCard
	assert_eq(card.position, (ties[0] as Dictionary)["rect"].position, "a tie left its rect")
	assert_eq(card._home.text, "Arsenal", "the tie lost its home club")
	assert_eq(card._away.text, "Chelsea", "the tie lost its away club")
	assert_eq(card._home_score.text, "2", "the tie lost the home score")
	assert_eq(card._away_score.text, "1", "the tie lost the away score")
	assert_eq(card._home.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the winner is not gold")
	assert_eq(card._away.get_theme_color("font_color"), UiTheme.color(&"text"),
		"the loser was painted as the winner")
	assert_false(card._to_play.visible, "a played tie still reads TO PLAY")


func test_an_unplayed_tie_reads_to_play() -> void:
	_round_open(DESKTOP, _round_view(false))
	var card := _shown(round_sheet.strip._ties)[0] as CupTieCard
	assert_true(card._to_play.visible, "an unplayed tie lost its TO PLAY tag")
	assert_false(card._home_score.visible, "an unplayed tie shows a score")
	assert_eq(card._to_play.text, "TO PLAY", "the tag text changed")


func test_a_shootout_tie_reads_its_pens() -> void:
	var view := _round_view(true)
	var tie: Dictionary = (view["ties"] as Array)[0]
	tie["pens_home"] = 4
	tie["pens_away"] = 3
	_round_open(DESKTOP, view)
	var card := _shown(round_sheet.strip._ties)[0] as CupTieCard
	assert_true(card._detail.visible, "a shootout lost its detail line")
	assert_eq(card._detail.text, "PENS 4–3", "the shootout score is wrong: %s" % card._detail.text)


func test_the_bracket_heads_and_ties_land_on_their_rects() -> void:
	var view := {"name": "FA CUP", "rounds": [_round(true, [_tie(0), _tie(1)])], "ties": [],
		"clubs": 80, "touch": false, "winner": ""}
	bracket.strip.size = DESKTOP
	var items: Array = bracket.bracket_layout(DESKTOP, view)
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	var heads := _of_kind(content, "col_head")
	var head := _shown(bracket.strip._heads)[0] as Label
	assert_eq(head.text, "FIRST ROUND", "the bracket lost its round head")
	assert_eq(head.position.y, (heads[0] as Dictionary)["rect"].position.y + 12.0
		- head.get_theme_font("font").get_ascent(10), "the bracket head left its rect")
	assert_true((_shown(bracket.strip._head_subs)[0] as Label).text.contains("2 TIES"),
		"the bracket head lost its tie count")
	var cards := _shown(bracket.strip._ties)
	assert_eq(cards.size(), 2, "the bracket lost its ties")
	var first_tie: Dictionary = _of_kind(content, "tie")[0]
	assert_eq((cards[0] as Control).position, (first_tie["rect"] as Rect2).position,
		"a bracket tie left its rect")
	assert_false((_shown(bracket.strip._head_subs)[0] as Label).text.contains("NEUTRAL"),
		"a drawn round reads as neutral")
	var neutral := _round(true, [_tie(0)])
	neutral["venue"] = "AAMI Park, Melbourne"
	bracket.bracket_layout(DESKTOP, {"name": "AUSTRALIA CUP", "rounds": [neutral], "ties": [],
		"clubs": 2, "touch": false, "winner": ""})
	assert_true((_shown(bracket.strip._head_subs)[0] as Label).text
		.ends_with("NEUTRAL AAMI PARK"), "the neutral final lost its venue")


func test_the_pools_shrink_back_when_a_round_closes() -> void:
	_round_open(DESKTOP, _round_view(true))
	var pooled := round_sheet.strip._ties.size()
	var closed := _round_view(true)
	(closed["rounds"] as Array)[0]["selected"] = false
	_round_open(DESKTOP, closed)
	assert_eq(round_sheet.strip._ties.size(), pooled, "the tie pool was rebuilt instead of reused")
	assert_eq(_shown(round_sheet.strip._ties).size(), 0, "a closed round kept its ties on screen")


func test_the_column_bracket_extent_ends_at_the_last_tie_without_trailing_gaps() -> void:
	var view := {"name": "FA CUP", "rounds": [_round(true, [_tie(0), _tie(1)]),
		_round(true, [_tie(0)])], "ties": [], "clubs": 80, "touch": false, "winner": ""}
	var items: Array = bracket.bracket_layout(DESKTOP, view)
	var extent := {}
	var right := 0.0
	var bottom := 0.0
	for item in items:
		var rect: Rect2 = item["rect"]
		var kind := str(item.get("kind", ""))
		if kind == "extent":
			extent = item
		elif kind == "col_head" or kind == "tie":
			right = maxf(right, rect.end.x)
			bottom = maxf(bottom, rect.end.y)
	assert_false(extent.is_empty(), "the column bracket lost its extent marker")
	var box: Rect2 = extent["rect"]
	assert_almost_eq(box.end.x, right, 0.01,
		"the column extent kept a trailing column gap")
	assert_almost_eq(box.end.y, bottom, 0.01,
		"the column extent kept a trailing tie gap")
