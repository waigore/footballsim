extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueCupsSheet.new()
var round_sheet := LeagueCupSheet.new()
var bracket := LeagueCupBracket.new()


class StubFilterCup extends RefCounted:
	var detail_filter := "all"


class StubCupsSheet extends RefCounted:
	var detail_filter := "all"


class StubCupsBook extends RefCounted:
	var cup := StubFilterCup.new()
	var cups := StubCupsSheet.new()


class StubCupsScreen extends Node:
	var mode := "cups"
	var sheets := StubCupsBook.new()
	var refreshes := 0

	func refresh() -> void:
		refreshes += 1


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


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
			var rect: Rect2 = (rects[i] as Dictionary)["rect"]
			assert_almost_eq(card.position.x, rect.position.x, 0.01,
				"card %d left its layout rect at %s" % [i, vp])
			assert_almost_eq(card.position.y, rect.position.y, 0.01,
				"card %d left its layout rect at %s" % [i, vp])
			assert_almost_eq(card.size.x, rect.size.x, 0.01,
				"card %d lost its layout size at %s" % [i, vp])
			assert_almost_eq(card.size.y, rect.size.y, 0.01,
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
			- band.get_theme_font("font").get_ascent(UiTypography.size(CupTieList.BAND_SIZE)),
			"the round band left its rect at %s" % vp)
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
		- head.get_theme_font("font").get_ascent(UiTypography.size(CupTieList.HEAD_SIZE)),
		"the bracket head left its rect")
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


func _grid_cups() -> Array:
	var out: Array = []
	for i in range(5):
		out.append(_cup("C%d" % i, i % 2 == 0, false))
	return out


func _grid_preseason() -> Array:
	var out: Array = []
	for i in range(4):
		out.append(_cup("P%d" % i, false, true))
	return out


func _grid_viewports() -> Array:
	return [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]


func test_the_cup_hub_cards_and_reveal_chips_flow_on_the_grid() -> void:
	var viewports := _grid_viewports()
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var touch := vp.x < 1000.0
			var items: Array = sheet.cups_layout(vp, {"cups": _grid_cups(),
				"preseason": _grid_preseason(), "touch": touch})
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, int(expected[vi]), "cup hub columns drifted at %s" % vp)
			var cards := _of_kind(items, "cup_card")
			assert_eq(cards.size(), 9, "the cup hub lost a card at %s" % vp)
			var cup_rects: Array = cards.slice(0, 5)
			var pre_rects: Array = cards.slice(5)
			var card_h: float = _tap_h(CupCard.card_height(LeagueCupsSheet.CARD_H), touch)
			for i in range(cup_rects.size()):
				var rect: Rect2 = (cup_rects[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a cup card left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a cup card width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, card_h, 0.01,
					"a cup card height drifted at %s" % vp)
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"a cup card ran past the margin at %s" % vp)
				if i % cols > 0:
					assert_almost_eq(rect.position.y,
						((cup_rects[i - 1] as Dictionary)["rect"] as Rect2).position.y,
						0.01, "a cup card row split at %s" % vp)
				elif i > 0:
					assert_gte(rect.position.y,
						((cup_rects[i - cols] as Dictionary)["rect"] as Rect2).end.y
						+ 12.0 - 0.01, "a cup card row overlapped at %s" % vp)
			for i in range(pre_rects.size()):
				var rect: Rect2 = (pre_rects[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a pre-season card left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a pre-season card width drifted at %s" % vp)
			var caption: Dictionary = {}
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "caption" \
						and str(item.get("label", "")) == "PRE-SEASON":
					caption = item
			assert_false(caption.is_empty(),
				"the cup hub lost its PRE-SEASON caption at %s" % vp)
			var cap_rect: Rect2 = caption["rect"]
			assert_almost_eq(cap_rect.position.x, 24.0, 0.01,
				"the PRE-SEASON caption left the margin at %s" % vp)
			assert_almost_eq(cap_rect.size.x, vp.x - 48.0, 0.01,
				"the PRE-SEASON caption lost its width at %s" % vp)
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) != "chip":
					continue
				var chip: Rect2 = item["rect"]
				var index := int(str(item.get("id", "")).trim_prefix("cupdraw:")
					.trim_prefix("C"))
				var host: Rect2 = (cup_rects[index] as Dictionary)["rect"]
				assert_gte(chip.position.x, host.position.x - 0.01,
					"a REVEAL DRAW chip left its card at %s" % vp)
				assert_lte(chip.end.x, host.end.x + 0.01,
					"a REVEAL DRAW chip spilled past its card at %s" % vp)
				assert_gte(chip.position.y, host.position.y - 0.01,
					"a REVEAL DRAW chip rose above its card at %s" % vp)
				assert_lte(chip.end.y, host.end.y + 0.01,
					"a REVEAL DRAW chip crossed its card bottom at %s" % vp)
				if touch:
					assert_gte(chip.size.y, 44.0,
						"a touch REVEAL DRAW chip is under 44 tall at %s" % vp)
			var first: Rect2 = (cup_rects[0] as Dictionary)["rect"]
			row.append([cols, cell_w, first.position.x])
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the cup hub grid moved with display density")


func test_the_round_ties_and_cup_draw_pairs_flow_on_the_grid() -> void:
	var viewports := _grid_viewports()
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var touch := vp.x < 1000.0
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, int(expected[vi]), "tie columns drifted at %s" % vp)
			var round_view := {"id": "FAC", "name": "FA CUP", "rounds": [_round()],
				"ties": [_tie(0), _tie(1), _tie(2), _tie(3), _tie(4)],
				"field": "80 CLUBS IN", "inactive": false, "touch": touch}
			var items := _round_open(vp, round_view)
			var ties := _of_kind(items, "tie")
			assert_eq(ties.size(), 5, "the round lost a tie at %s" % vp)
			var tie_h: float = LeagueCupSheet.row_height(touch)
			for i in range(ties.size()):
				var rect: Rect2 = (ties[i] as Dictionary)["rect"]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a tie left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a tie width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, tie_h, 0.01,
					"a tie height drifted at %s" % vp)
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"a tie ran past the margin at %s" % vp)
			round_sheet.strip.settle(items)
			for zone in round_sheet.strip.name_zones():
				var zrect: Rect2 = zone["rect"]
				var host := Rect2()
				for raw in ties:
					var trect: Rect2 = (raw as Dictionary)["rect"]
					if trect.position.x <= zrect.position.x + 0.01 \
							and trect.end.x >= zrect.end.x - 0.01 \
							and trect.position.y <= zrect.position.y + 0.01 \
							and trect.end.y >= zrect.end.y - 0.01:
						host = trect
				assert_ne(host, Rect2(), "a tie name zone spilled past its cell at %s" % vp)
			row.append([cols, cell_w, ((ties[0] as Dictionary)["rect"] as Rect2).position.x])
			var pairs: Array = []
			for i in range(5):
				pairs.append({"pot": "NORTH" if i % 2 == 0 else "SOUTH",
					"home": "H%d" % i, "home_name": "Home %d" % i,
					"away": "A%d" % i, "away_name": "Away %d" % i})
			var draw := LeagueCupDrawSheet.new()
			var draw_items: Array = draw.draw_layout(vp, {"touch": touch, "pairs": pairs,
				"shown": 5, "round_name": "FIRST ROUND", "date": "2026-11-07",
				"regional": true, "venue": "", "name": "FA CUP"})
			var pair_rects: Array = []
			for raw in draw_items:
				if str((raw as Dictionary).get("kind", "")) == "pair":
					pair_rects.append((raw as Dictionary)["rect"])
			assert_eq(pair_rects.size(), 5, "the draw lost a pair at %s" % vp)
			var row_h: float = _tap_h(
				CupDrawBoard.pair_height(LeagueCupDrawSheet.ROW_H), touch)
			for i in range(pair_rects.size()):
				var rect: Rect2 = pair_rects[i]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a draw pair left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a draw pair width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, row_h, 0.01,
					"a draw pair height drifted at %s" % vp)
			for raw in draw_items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) != "":
					continue
				var id := str(item.get("id", ""))
				if not id.begins_with("club:"):
					continue
				var zrect: Rect2 = item["rect"]
				var host := Rect2()
				for rect in pair_rects:
					if (rect as Rect2).position.x <= zrect.position.x + 0.01 \
							and (rect as Rect2).end.x >= zrect.end.x - 0.01 \
							and (rect as Rect2).position.y <= zrect.position.y + 0.01 \
							and (rect as Rect2).end.y >= zrect.end.y - 0.01:
						host = rect
				assert_ne(host, Rect2(), "a draw club zone spilled past its cell at %s" % vp)
			var extent: Dictionary = {}
			for raw in draw_items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "extent":
					extent = item
			assert_false(extent.is_empty(), "the draw lost its extent at %s" % vp)
			var rows := int(ceil(5.0 / float(cols)))
			assert_almost_eq((extent["rect"] as Rect2).position.y,
				(pair_rects[0] as Rect2).position.y
				+ float(rows) * (row_h + LeagueCupDrawSheet.ROW_GAP) + 10.0, 0.01,
				"the draw extent ignored the grid row count at %s" % vp)
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the tie and draw grids moved with display density")


func test_cup_card_keeps_its_name_full_and_hint_clear_of_the_pill_and_chip() -> void:
	var card := CupCard.new()
	add_child(card)
	card.size = Vector2(240.0, 84.0)
	card.show_cup({"id": "X", "name": "A VERY LONG CUP NAME THAT KEEPS GOING",
		"full": "A Very Long Cup Name", "pending_draw": true,
		"stage_name": "FIRST ROUND", "next_date": "2026-11-07", "clubs": 80})
	var pill_left: float = card._pill.position.x
	assert_lte(card._name.position.x + card._name.size.x, pill_left - 8.0 + 0.01,
		"the cup name runs under its stage pill")
	assert_false(card._full.visible,
		"a long cup name kept the long-name caption beside it")
	var chip_w: float = minf(LeagueCupsSheet.DRAW_W, card.size.x * 0.34)
	var chip_left: float = card.size.x - chip_w - 10.0
	assert_lte(card._hint.position.x + card._hint.size.x, chip_left - 8.0 + 0.01,
		"the pending hint runs under the REVEAL DRAW chip")
	card.size = Vector2(509.33, 84.0)
	card.show_cup({"id": "X", "name": "FAC CUP", "full": "Fac Cup", "pending_draw": false,
		"stage_name": "FIRST ROUND", "next_date": "2026-11-07", "clubs": 80})
	assert_true(card._full.visible, "the wide card lost its long-name caption")
	var name_text_w: float = minf(UiTheme.bold().get_string_size(card._name.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.size(CupCard.NAME_SIZE)).x,
		card._name.size.x)
	var name_right: float = card._name.position.x + name_text_w
	assert_gte(card._full.position.x, name_right - 0.01,
		"the long-name caption overlaps the cup name")
	assert_lte(card._full.position.x + card._full.size.x,
		card._pill.position.x - 8.0 + 0.01,
		"the long-name caption overlaps the stage pill")
	card.queue_free()


func test_fast_cups_show_filter_chips_fast_notice_and_cards() -> void:
	sheet.detail_filter = "all"
	var cups: Array = [_cup("FAC"), _cup("CDR")]
	cups[1]["detail"] = "fast"
	var items: Array = sheet.cups_layout(DESKTOP, {"cups": cups, "touch": false})
	var ids: Array = []
	for item in items:
		ids.append(str((item as Dictionary).get("id", "")))
	for id in ["cups:filter:all", "cups:filter:full", "cups:filter:fast"]:
		assert_true(ids.has(id), "the mixed cup list lost %s" % id)
	var labels: Array = []
	for note in _of_kind(items, "note"):
		labels.append(str(note.get("label", "")))
	assert_true(str(labels).contains("FAST SIM ·"), "the mixed cup list lost its Fast notice")
	assert_eq(_of_kind(items, "cup_card").size(), 2, "the mixed cup list dropped a card")
	sheet.detail_filter = "fast"
	var only_fast: Array = sheet.cups_layout(DESKTOP, {"cups": cups, "touch": false})
	assert_eq(_of_kind(only_fast, "cup_card").size(), 1, "the FAST filter kept a Full cup")
	sheet.detail_filter = "full"
	var only_full: Array = sheet.cups_layout(DESKTOP, {"cups": cups, "touch": false})
	assert_eq(_of_kind(only_full, "cup_card").size(), 1, "the FULL filter kept a Fast cup")
	sheet.detail_filter = "all"


func test_fast_cup_detail_shows_caption_and_notice() -> void:
	var view := _round_view()
	view["detail"] = "fast"
	view["stage_name"] = "FIRST ROUND"
	assert_true(LeagueCupSheet.caption(view).begins_with("FAST SIM"),
		"the fast cup caption lost FAST SIM")
	var labels: Array = []
	for note in _of_kind(_round_open(DESKTOP, view), "note"):
		labels.append(str(note.get("label", "")))
	assert_true(str(labels).contains("FAST SIM ·"), "the fast cup detail lost its notice")


func test_cup_filter_doors_route_between_cups_and_cup() -> void:
	var screen := StubCupsScreen.new()
	add_child(screen)
	assert_true(LeagueCupDoors.press(screen, "cups:filter:fast"),
		"the cup filter door was not claimed")
	assert_eq(screen.sheets.cups.detail_filter, "fast", "the cups list did not take FAST")
	assert_eq(screen.refreshes, 1, "the cups list did not repaint")
	screen.mode = "cup"
	LeagueCupDoors.press(screen, "cups:filter:full")
	assert_eq(screen.sheets.cup.detail_filter, "full", "the cup detail did not take FULL")
	LeagueCupDoors.press(screen, "cups:filter:nope")
	assert_eq(screen.sheets.cup.detail_filter, "full", "an unknown filter changed the cup detail")
	assert_eq(screen.refreshes, 2, "an unknown filter should not repaint")
	screen.queue_free()
