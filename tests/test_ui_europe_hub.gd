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


func test_the_drawer_tab_clears_section_captions_and_notes() -> void:
	var tab_end: float = LeaguePanel.TAB_MARGIN + LeaguePanel.TAB_W
	_open(DESKTOP, _view(false, []))
	var body := sheet.europe_layer()
	var captions := 0
	for node in body._captions:
		if not (node as Control).visible:
			continue
		var label := (node as Control).get_node("Label") as Label
		assert_gte((node as Control).position.x + label.position.x, tab_end + 8.0,
			"a section caption glyph sits under the drawer tab")
		captions += 1
	assert_gte(captions, 1, "the hub lost its caption for the tab clearance check")
	var notes := 0
	for node in body._notes:
		if not (node as Control).visible:
			continue
		assert_gte((node as Control).position.x, tab_end + 8.0,
			"a note glyph sits under the drawer tab")
		notes += 1
	assert_gte(notes, 1, "the hub lost its note for the tab clearance check")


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
			assert_eq(panel.position, rect.position, "tie %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "tie %d lost its size at %s" % [i, vp])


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
