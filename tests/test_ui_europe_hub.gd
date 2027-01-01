extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet: LeagueEuropeSheet = null
var stage := LeagueEuropeStage.new()
var draw := LeagueEuropeDraw.new()


func before_all() -> void:
	sheet = LeagueEuropeSheet.new()
	add_child(stage.board)
	add_child(draw.board)


func after_all() -> void:
	if is_instance_valid(stage.board):
		stage.board.queue_free()
	if is_instance_valid(draw.board):
		draw.board.queue_free()


func _view(touch: bool = false, tonight: Array = []) -> Dictionary:
	return {
		"cards": [
			{"id": "UCL", "short": "CHAMPIONS LEAGUE", "name": "Champions League",
				"stage": "League phase", "alive": 36, "entry": "Top 4", "next": "2026-09-16"},
			{"id": "UEL", "short": "EUROPA LEAGUE", "name": "Europa League",
				"stage": "Qualifying", "alive": 12, "entry": "Cup winner", "done": true},
			{"id": "UECL", "short": "CONFERENCE LEAGUE", "name": "Conference League",
				"stage": "Qualifying", "alive": 52, "entry": "Season one"}],
		"tonight": tonight, "carried": ["IT"],
		"draws": [{"competition": "UCL", "round": "Q1", "label": "Q1"}], "draws_more": 2,
		"date": "2026-09-15", "day": "Tue 15 Sep", "touch": touch, "interests": ["A"],
	}


func _fixture(status: String = "pending") -> Dictionary:
	return {"id": "fx1", "home_club_id": "A", "away_club_id": "B", "home_name": "Alpha",
		"away_name": "Beta", "kickoff_time": "20:00", "status": status,
		"competition_id": "UCL", "matchday": 1, "home_goals": 2, "away_goals": 1}


func _open(vp: Vector2, view: Dictionary) -> Array:
	var items: Array = sheet.layout(vp, view)
	sheet.settle(items, vp)
	return items


func _all(node: Node, out: Array) -> void:
	for child in node.get_children():
		out.append(child)
		_all(child, out)


func _visible_counts() -> Dictionary:
	var body := sheet.europe_layer()
	var counts := {"card": 0, "caption": 0, "chip": 0, "note": 0}
	for node in body._cards:
		if (node as Control).visible:
			counts["card"] += 1
	for node in body._captions:
		if (node as Control).visible:
			counts["caption"] += 1
	for node in body._chips:
		if (node as Control).visible:
			counts["chip"] += 1
	for node in body._notes:
		if (node as Control).visible:
			counts["note"] += 1
	return counts


func test_the_hub_is_a_control_tree_with_no_paint_pass() -> void:
	var body := sheet.europe_layer()
	assert_not_null(body, "the Europe hub never built its Control layer")
	assert_false(sheet.has_method("draw_body"), "the Europe hub still paints a body")


func test_a_card_per_competition_settles_as_a_control() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view(vp == PHONE, [_fixture()]))
		var counts := _visible_counts()
		assert_eq(counts["card"], 3, "the hub lost a competition card at %s" % vp)
		var body := sheet.europe_layer()
		for node in body._cards:
			if not (node as Control).visible:
				continue
			var card := node as EuropeCard
			assert_lte(card.position.x + card.size.x, vp.x + 0.5,
				"a competition card runs off the sheet at %s" % vp)


func test_a_card_reads_its_stage_entry_and_night_ahead() -> void:
	_open(DESKTOP, _view())
	var body := sheet.europe_layer()
	var texts: Array = []
	for node in body._cards:
		if (node as Control).visible:
			_all(node, texts)
	var joined := "\n".join(PackedStringArray(_label_texts(texts)))
	assert_true(joined.contains("Champions League"), "a card lost its competition name")
	assert_true(joined.contains("League phase"), "a card lost its stage")
	assert_true(joined.contains("36 CLUBS STILL IN"), "a card lost its field count")
	assert_true(joined.contains("Top 4"), "a card lost its entry line")
	assert_true(joined.contains("COMPLETE"), "a finished competition does not read COMPLETE")
	assert_true(joined.contains("NEXT"), "a live competition does not name its next night")
	assert_true(joined.contains("NO NIGHT AHEAD"), "a competition with no date names no gap")


func _label_texts(nodes: Array) -> Array:
	var out: Array = []
	for node in nodes:
		if node is Label:
			out.append((node as Label).text)
	return out


func test_a_section_caption_marks_its_stripe() -> void:
	_open(DESKTOP, _view())
	var body := sheet.europe_layer()
	var captions := 0
	for node in body._captions:
		if (node as Control).visible:
			captions += 1
	assert_gte(captions, 2, "the hub lost the DRAW CEREMONY or TONIGHT caption")


func test_the_header_drawer_door_clears_section_captions_and_notes() -> void:
	_open(DESKTOP, _view(false, []))
	var door: Rect2 = LeaguePanel.new().tab_rect(DESKTOP)
	assert_lte(door.end.y, LeagueChrome.HEADER, "the desktop drawer door left the header band")
	var body := sheet.europe_layer()
	var captions := 0
	for node in body._captions:
		if not (node as Control).visible:
			continue
		var label := (node as Control).get_node("Label") as Label
		assert_gte((node as Control).position.x + label.position.x, 24.0,
			"a section caption glyph left the hub margin")
		assert_gte((node as Control).position.y, door.end.y,
			"a section caption glyph sits in the drawer door band")
		captions += 1
	assert_gte(captions, 1, "the hub lost its caption for the door clearance check")
	var notes := 0
	for node in body._notes:
		if not (node as Control).visible:
			continue
		assert_gte((node as Control).position.x, 24.0, "a note glyph left the hub margin")
		assert_gte((node as Control).position.y, door.end.y,
			"a note glyph sits in the drawer door band")
		notes += 1
	assert_gte(notes, 1, "the hub lost its note for the door clearance check")


func test_a_draw_chip_reads_run_the_draw() -> void:
	_open(DESKTOP, _view())
	var body := sheet.europe_layer()
	var found := false
	for node in body._chips:
		if (node as Control).visible and (node as AccentChip).text.begins_with("RUN THE DRAW"):
			found = true
	assert_true(found, "the pending draw has no RUN THE DRAW chip")


func test_a_draw_chip_keeps_its_gold_outline() -> void:
	_open(DESKTOP, _view())
	var body := sheet.europe_layer()
	for node in body._chips:
		if not (node as Control).visible:
			continue
		var chip := node as AccentChip
		var box := chip.get_theme_stylebox("panel") as StyleBoxFlat
		assert_not_null(box, "the draw chip has no panel")
		if box == null:
			continue
		assert_eq(box.border_color, UiTheme.color(&"gold"), "the draw chip lost its gold outline")
		assert_eq(box.get_border_width(SIDE_LEFT), 1, "the draw chip lost its border width")


func test_the_carried_line_and_the_more_draws_note_settle() -> void:
	_open(DESKTOP, _view())
	var body := sheet.europe_layer()
	var notes: Array = []
	for node in body._notes:
		if (node as Control).visible:
			notes.append((node as Label).text)
	var joined := "\n".join(PackedStringArray(notes))
	assert_true(joined.contains("CARRIED OVER"), "the hub lost the carried-over line")
	assert_true(joined.contains("MORE DRAW"), "the hub lost the more-draws count")


func test_the_tonight_rows_are_controls_that_reach_the_name_map() -> void:
	_open(DESKTOP, _view(false, [_fixture()]))
	var body := sheet.europe_layer()
	var rows := 0
	for node in body.strip._rows:
		if (node as Control).visible:
			rows += 1
	assert_eq(rows, 1, "a UEFA night lost its Control row")
	assert_gt(sheet.names.zones.size(), 0, "the hub published no club name zones")
	assert_eq(sheet.names.at(Vector2(40.0, 0.0)), "", "a name zone answers off its strip")


func test_an_empty_tonight_names_the_clock_move() -> void:
	_open(DESKTOP, _view(false, []))
	var body := sheet.europe_layer()
	var notes: Array = []
	for node in body._notes:
		if (node as Control).visible:
			notes.append((node as Label).text)
	var joined := "\n".join(PackedStringArray(notes))
	assert_true(joined.contains("CONTINUE moves the clock"),
		"an empty UEFA night does not explain CONTINUE")


func test_an_unknown_competition_falls_back_to_the_top_band() -> void:
	var view := _view()
	view["cards"] = [{"id": "XXX", "short": "SOMEWHERE CUP", "name": "Somewhere Cup",
		"stage": "Round one", "alive": 8, "entry": "Invited"}]
	_open(DESKTOP, view)
	var body := sheet.europe_layer()
	var shown := false
	for node in body._cards:
		if not (node as Control).visible:
			continue
		shown = true
		var accent := (node as EuropeCard).get_node("Accent") as ColorRect
		assert_eq(accent.color, LeagueChrome.zone_color("ucl"),
			"an unknown competition did not fall back to the top band")
	assert_true(shown, "an unknown competition drew no card")


func test_a_save_without_europe_names_the_gap() -> void:
	var view := _view()
	view["cards"] = []
	view["draws"] = []
	_open(DESKTOP, view)
	var body := sheet.europe_layer()
	var notes: Array = []
	for node in body._notes:
		if (node as Control).visible:
			notes.append((node as Label).text)
	assert_true("\n".join(PackedStringArray(notes)).contains("DOES NOT RUN"),
		"a domestic-only save does not name its missing Europe")


func test_every_pooled_row_hides_when_it_is_not_used() -> void:
	_open(DESKTOP, _view(false, [_fixture(), _fixture("played")]))
	_open(DESKTOP, _view(false, [_fixture()]))
	var body := sheet.europe_layer()
	var rows := 0
	for node in body.strip._rows:
		if (node as Control).visible:
			rows += 1
	assert_eq(rows, 1, "the strip kept a row from the previous page")


func test_the_hub_keeps_the_back_and_continue_doors() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view(vp == PHONE, [_fixture()]))
		var ids: Array = []
		for item in items:
			ids.append(str(item.get("id", "")))
		assert_true(ids.has("back"), "the hub lost BACK at %s" % vp)
		assert_true(ids.has("continue"), "the hub lost CONTINUE at %s" % vp)


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func _stage_view(touch: bool = false) -> Dictionary:
	return {"touch": touch, "comp": "UCL", "short": "UCL", "stage": "Knockout play-off",
		"comps": [{"id": "UCL", "short": "UCL"}], "tabs": [{"id": "qualifying",
		"label": "QUALIFYING"}, {"id": "bracket", "label": "BRACKET"}],
		"tab": "qualifying", "qualifying": [
			{"id": "KOPO", "title": "KNOCKOUT PLAY-OFF", "date": "2026-09-01", "ties": [
				{"home": "A", "away": "B", "home_name": "Alpha", "away_name": "Beta",
					"agg": "1–0", "played": false, "watched": 0, "legs": []},
			]}], "draw_round": "", "interests": []}


func _draw_view(touch: bool = false) -> Dictionary:
	return {"touch": touch, "short": "UCL", "stage": "Q1", "title": "DRAW",
		"date": "2026-09-01", "revealed": 1, "done": false,
		"pots": [[{"name": "Alpha", "country": "EN"}, {"name": "Beta", "country": "ES"}]],
		"fixtures": [{"home_name": "Alpha", "away_name": "Beta", "matchday": 1},
			{"home_name": "Gamma", "away_name": "Delta", "matchday": 1}]}


func test_every_qualifying_tie_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items: Array = stage.layout(vp, _stage_view(vp == PHONE))
		var ties: Array = []
		for item in items:
			if str(item.get("kind", "")) == "eu_tie":
				ties.append(item)
		var shown := _shown(stage.board._ties)
		assert_eq(shown.size(), ties.size(), "a tie lost its Control at %s" % vp)
		for i in range(ties.size()):
			var rect: Rect2 = (ties[i] as Dictionary)["rect"]
			var panel := shown[i] as Control
			assert_almost_eq(panel.position.x, rect.position.x, 0.01,
				"tie %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.position.y, rect.position.y, 0.01,
				"tie %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.size.x, rect.size.x, 0.01,
				"tie %d lost its size at %s" % [i, vp])
			assert_almost_eq(panel.size.y, rect.size.y, 0.01,
				"tie %d lost its size at %s" % [i, vp])


func test_a_tie_names_both_clubs_for_the_interest_zones() -> void:
	stage.layout(DESKTOP, _stage_view(false))
	var clubs: Array = []
	for zone in stage.names.zones:
		clubs.append(str(zone["club_id"]))
	assert_true(clubs.has("A"), "the home club has no name zone")
	assert_true(clubs.has("B"), "the away club has no name zone")


func test_the_competition_and_tab_chips_are_controls() -> void:
	stage.layout(DESKTOP, _stage_view(false))
	assert_gte(_shown(stage.board._chips).size(), 1, "the competition chip has no Control")
	assert_gte(_shown(stage.board._tabs).size(), 2, "the tabs have no Controls")


func test_a_draw_pot_and_row_land_as_controls() -> void:
	for vp in VIEWPORTS:
		var items: Array = draw.layout(vp, _draw_view(vp == PHONE))
		var pots: Array = []
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "draw_pot":
				pots.append(item)
			elif str(item.get("kind", "")) == "draw_row":
				rows.append(item)
		assert_eq(_shown(draw.board._pots).size(), pots.size(),
			"a draw pot lost its Control at %s" % vp)
		assert_eq(_shown(draw.board._rows).size(), rows.size(),
			"a draw row lost its Control at %s" % vp)
		for i in range(pots.size()):
			var rect: Rect2 = (pots[i] as Dictionary)["rect"]
			var panel := _shown(draw.board._pots)[i] as Control
			assert_eq(panel.position, rect.position, "pot %d left its rect at %s" % [i, vp])


func test_the_draw_lists_its_pot_clubs() -> void:
	draw.layout(DESKTOP, _draw_view(false))
	var pot := _shown(draw.board._pots)[0] as Panel
	var clubs := pot.get_node("Clubs") as Control
	assert_eq(clubs.get_child_count(), 4, "the pot lost its club and country labels")


func test_the_hub_cards_and_draw_chips_flow_on_the_grid() -> void:
	var viewports := [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720),
		Vector2(1024, 600), Vector2(913, 411), Vector2(411, 914)]
	var expected := [3, 3, 2, 2, 1, 1]
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestPanelGrid.sync(density)
		var row: Array = []
		for vi in range(viewports.size()):
			var vp: Vector2 = viewports[vi]
			var touch := vp.x < 1000.0
			var view := _view(touch, [_fixture()])
			view["draws"] = [
				{"competition": "UCL", "round": "Q1", "label": "Q1"},
				{"competition": "UEL", "round": "Q1", "label": "Q1"},
				{"competition": "UECL", "round": "Q1", "label": "Q1"},
				{"competition": "UCL", "round": "Q2", "label": "Q2"},
			]
			var items := _open(vp, view)
			var grid := TestPanelGrid.layout(vp)
			var cols := int(grid["cols"])
			var cell_w := float(grid["cell_w"])
			assert_eq(cols, int(expected[vi]), "hub columns drifted at %s" % vp)
			var cards: Array = []
			var chips: Array = []
			for raw in items:
				var item: Dictionary = raw
				var kind := str(item.get("kind", ""))
				if kind == "europe_card":
					cards.append(item["rect"])
				elif kind == "draw_chip":
					chips.append(item["rect"])
				if kind == "caption" or kind == "note":
					var strip: Rect2 = item["rect"]
					assert_almost_eq(strip.position.x, 24.0, 0.01,
						"a hub %s left the margin at %s" % [kind, vp])
					assert_almost_eq(strip.size.x, vp.x - 48.0, 0.01,
						"a hub %s lost its width at %s" % [kind, vp])
			assert_eq(cards.size(), 3, "the hub lost a competition card at %s" % vp)
			assert_eq(chips.size(), 4, "the hub lost a draw chip at %s" % vp)
			var card_h: float = LeagueEuropeSheet.card_h(touch)
			for i in range(cards.size()):
				var rect: Rect2 = cards[i]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a competition card left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a competition card width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, card_h, 0.01,
					"a competition card height drifted at %s" % vp)
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"a competition card ran past the margin at %s" % vp)
				if i % cols > 0:
					assert_almost_eq(rect.position.y, (cards[i - 1] as Rect2).position.y, 0.01,
						"a competition card row split at %s" % vp)
				elif i > 0:
					assert_gte(rect.position.y, (cards[i - cols] as Rect2).end.y + 12.0 - 0.01,
						"a competition card row overlapped at %s" % vp)
			var chip_h: float = LeagueEuropeSheet.chip_h(touch)
			for i in range(chips.size()):
				var rect: Rect2 = chips[i]
				assert_almost_eq(rect.position.x,
					TestPanelGrid.cell_x(i % cols, cols, cell_w), 0.01,
					"a draw chip left its column at %s" % vp)
				assert_almost_eq(rect.size.x, cell_w, 0.01,
					"a draw chip width drifted at %s" % vp)
				assert_almost_eq(rect.size.y, chip_h, 0.01,
					"a draw chip height drifted at %s" % vp)
				if touch:
					assert_gte(rect.size.y, 44.0,
						"a touch draw chip is under 44 tall at %s" % vp)
			row.append([cols, cell_w, (cards[0] as Rect2).position.x])
		seen.append(row)
	TestPanelGrid.sync(1.0)
	assert_eq(seen[0], seen[1], "the Europe hub grid moved with display density")


func test_europe_card_text_stays_clear_at_cell_widths() -> void:
	for width in [363.0, 482.0, 509.33, 610.0, 865.0]:
		var card := EuropeCard.new()
		add_child(card)
		card.show_card(Rect2(0.0, 0.0, width, LeagueEuropeSheet.card_h(false)), {
			"id": "UCL", "short": "CHAMPIONS LEAGUE",
			"name": "A Very Long Competition Name That Keeps Going And Going",
			"stage": "A Very Long Stage Label That Keeps Going And Going",
			"alive": 36, "entry": "Top four finishers from the previous season",
			"next": "2026-09-16"})
		var name := card.get_node("Name") as Label
		var stage := card.get_node("Stage") as Label
		var next := card.get_node("Next") as Label
		var alive := card.get_node("Alive") as Label
		assert_true(name.visible and stage.visible and next.visible and alive.visible,
			"a competition card hid a text band at width %s" % width)
		assert_lte(name.position.x + name.size.x, next.position.x - 8.0 + 0.01,
			"the competition name runs into the next-night label at width %s" % width)
		assert_lte(stage.position.x + stage.size.x, alive.position.x - 8.0 + 0.01,
			"the competition stage runs into the clubs-left label at width %s" % width)
		assert_almost_eq(next.position.x + next.size.x, width - 12.0, 0.01,
			"the next-night label is not flush with its right inset at width %s" % width)
		assert_almost_eq(alive.position.x + alive.size.x, width - 12.0, 0.01,
			"the clubs-left label is not flush with its right inset at width %s" % width)
		assert_lte(next.size.x, width * 0.44 + 0.01,
			"the next-night label passed its share cap at width %s" % width)
		assert_lte(alive.size.x, width * 0.44 + 0.01,
			"the clubs-left label passed its share cap at width %s" % width)
		assert_gte(next.position.x, 16.0 - 0.01,
			"the next-night label left its card at width %s" % width)
		assert_gte(alive.position.x, 16.0 - 0.01,
			"the clubs-left label left its card at width %s" % width)
		card.queue_free()


func test_fast_europe_hub_and_stage_show_the_fast_notice() -> void:
	var view := _view()
	view["fast_notice"] = true
	(view["cards"] as Array)[0]["detail"] = "fast"
	var labels: Array = []
	for item in _open(DESKTOP, view):
		if str((item as Dictionary).get("kind", "")) == "note":
			labels.append(str((item as Dictionary).get("label", "")))
	assert_true(str(labels).contains("FAST SIM ·"), "the fast Europe hub lost its notice")
	var card := sheet.europe_layer()._cards[0] as EuropeCard
	assert_true(card._stage.text.begins_with("FAST"), "a fast Europe card lost its FAST badge")
	var stage_view := _stage_view(false)
	stage_view["detail"] = "fast"
	stage_view["fast_notice"] = true
	var stage_labels: Array = []
	for item in stage.layout(DESKTOP, stage_view):
		if str((item as Dictionary).get("kind", "")) == "note":
			stage_labels.append(str((item as Dictionary).get("label", "")))
	assert_true(str(stage_labels).contains("FAST SIM ·"), "the fast Europe stage lost its notice")
