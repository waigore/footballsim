extends GdToolsTest


const ROW := Rect2(24.0, 300.0, 700.0, 18.0)

var board: EuropeStageBoard = null


func before_all() -> void:
	board = EuropeStageBoard.new()
	add_child(board)


func after_all() -> void:
	if is_instance_valid(board):
		board.queue_free()


func _items() -> Array:
	return [
		{"kind": "chip", "label": "LEAGUE PHASE", "selected": true,
			"rect": Rect2(24.0, 0.0, 120.0, 24.0)},
		{"kind": "tab", "label": "TABLE", "selected": false,
			"rect": Rect2(24.0, 30.0, 80.0, 24.0)},
		{"kind": "eu_col", "round": {"title": "ROUND OF 16", "date": "2026-03-10"},
			"rect": Rect2(24.0, 60.0, 300.0, 40.0)},
		{"kind": "eu_group", "label": "GROUP A", "rect": Rect2(24.0, 110.0, 300.0, 16.0)},
		{"kind": "note", "label": "A NOTE", "rect": Rect2(24.0, 130.0, 300.0, 16.0)},
		{"kind": "eu_caption", "label": "REBUILT PATH",
			"rect": Rect2(24.0, 150.0, 300.0, 16.0)},
		{"kind": "eu_legend", "label": "PTS · GD", "rect": Rect2(24.0, 170.0, 300.0, 16.0)},
		{"kind": "eu_head", "rect": Rect2(24.0, 190.0, 600.0, 18.0)},
		{"kind": "eu_tie", "tie": {"home": "A", "home_name": "Alpha", "away": "B",
			"away_name": "Beta", "played": true, "agg": "2-1", "legs": []},
			"rect": Rect2(24.0, 210.0, 300.0, 62.0)},
		{"kind": "eu_entrant", "row": {"club": "ENG-ARS1", "name": "Arsenal",
			"association": "ENG", "band": 1, "source": "League", "kind": "cup"},
			"rect": Rect2(24.0, 280.0, 700.0, 22.0)},
		{"kind": "eu_rank", "row": {"rank": 1, "association": "ENG", "five_year": 100.0,
			"this_season": 20.0, "places_now": 4, "places_next": 3}, "rect": ROW},
	]


func _visible(pool: Array) -> int:
	var shown := 0
	for node in pool:
		if (node as Control).visible:
			shown += 1
	return shown


func _label(node: Node, node_name: String) -> String:
	var found := node.get_node_or_null(node_name) as Label
	return found.text if found != null else ""


func test_the_board_pools_one_control_per_kind_it_settles() -> void:
	board.settle(_items())
	assert_eq(_visible(board._chips), 1, "the board lost its competition chip")
	assert_eq(_visible(board._tabs), 1, "the board lost its tab")
	assert_eq(_visible(board._cols), 1, "the board lost its round column")
	assert_eq(_visible(board._groups), 1, "the board lost its group caption")
	assert_eq(_visible(board._notes), 3, "the board lost a note, caption or legend")
	assert_eq(_visible(board._ties), 1, "the board lost its tie")
	assert_eq(_visible(board._entrants), 1, "the board lost its entrant")
	assert_eq(_visible(board._table), 1, "the board lost its table header")
	assert_eq(_visible(board._ranks), 1, "the board lost its coefficient row")


func test_an_empty_settle_hides_every_pooled_control() -> void:
	board.settle(_items())
	board.settle([])
	for pool in [board._chips, board._tabs, board._cols, board._groups, board._notes,
			board._ties, board._entrants, board._table, board._ranks]:
		assert_eq(_visible(pool), 0, "a pooled control survived an empty settle")


func test_the_chip_and_tab_follow_their_selected_state() -> void:
	var chip := EuropeChromeParts.chip()
	add_child(chip)
	EuropeStagePillView.paint_chip(chip, Rect2(10.0, 20.0, 90.0, 24.0),
		{"label": "GROUP", "selected": true})
	var box := chip.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, UiTheme.color(&"gold").darkened(0.1),
		"the chosen chip lost its gold fill")
	assert_eq(box.border_color, UiTheme.color(&"gold"), "the chosen chip lost its outline")
	assert_eq(_label(chip, "Text"), "GROUP", "the chip lost its label")
	assert_true(chip.visible, "the chip never showed")
	EuropeStagePillView.paint_tab(chip, Rect2(10.0, 20.0, 90.0, 24.0),
		{"label": "TABLE", "selected": false})
	box = chip.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(box.bg_color, UiTheme.color(&"panel"), "a resting tab lost its panel fill")
	assert_eq(box.border_color, UiTheme.color(&"border"), "a resting tab lost its border")
	var tab_label := chip.get_node("Text") as Label
	assert_eq(tab_label.text, "TABLE", "the tab lost its label")
	assert_eq(tab_label.get_theme_font_size("font_size"),
		ChromeDensity.read_size(EuropeChromeParts.TAB_OFF_SIZE),
		"a resting tab kept the chosen size")
	chip.queue_free()


func test_each_text_kind_carries_its_own_ink() -> void:
	var group := EuropeChromeParts.group()
	var note := EuropeChromeParts.note()
	var legend := EuropeChromeParts.note()
	for label in [group, note, legend]:
		add_child(label)
	EuropeStageTextView.paint_group(group, Rect2(24.0, 10.0, 200.0, 16.0), {"label": "GROUP A"})
	EuropeStageTextView.paint_note(note, Rect2(24.0, 30.0, 200.0, 16.0), {"label": "NOTE"})
	EuropeStageTextView.paint_legend(legend, Rect2(24.0, 50.0, 200.0, 16.0), {"label": "LEGEND"})
	assert_eq(group.text, "GROUP A", "the group caption lost its label")
	assert_eq(group.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the group caption lost its gold ink")
	assert_eq(note.text, "NOTE", "the note lost its label")
	assert_eq(note.get_theme_color("font_color"), UiTheme.color(&"soft"),
		"the note lost its soft ink")
	assert_eq(legend.get_theme_color("font_color"), UiTheme.color(&"dim"),
		"the legend lost its dim ink")
	assert_true(group.visible and note.visible and legend.visible, "a text kind stayed hidden")
	group.queue_free()
	note.queue_free()
	legend.queue_free()


func test_a_column_titles_its_round_and_its_date() -> void:
	var col := EuropeChromeParts.col()
	add_child(col)
	EuropeStageTextView.paint_column(col, Rect2(24.0, 10.0, 300.0, 40.0),
		{"round": {"title": "ROUND OF 16", "date": "2026-03-10"}})
	var date := col.get_node("Date") as Label
	assert_eq(_label(col, "Title"), "ROUND OF 16", "the column lost its round title")
	assert_true(date.visible, "a dated round lost its date line")
	assert_eq(date.text, FixtureCalendar.day_label("2026-03-10"), "the date line misnames the day")
	EuropeStageTextView.paint_column(col, Rect2(24.0, 10.0, 300.0, 40.0),
		{"round": {"title": "SEMI-FINALS", "date": ""}})
	assert_false(date.visible, "an undated round kept a date line")
	col.queue_free()


func test_an_entrant_reads_its_club_association_and_source() -> void:
	var entrant := EuropeChromeParts.entrant()
	add_child(entrant)
	EuropeStageEntrantView.paint(entrant, Rect2(24.0, 200.0, 800.0, 22.0),
		{"row": {"club": "ENG-ARS1", "name": "Arsenal", "association": "ENG",
			"band": 1, "source": "League", "kind": "cup"}})
	var tail := entrant.get_node("Tail") as Label
	assert_eq(_label(entrant, "Text"), "Arsenal", "the entrant lost its club name")
	assert_eq(_label(entrant, "Assoc"), "ENG", "the entrant lost its association")
	assert_eq(tail.text, "P1 · League", "the entrant lost its band and source")
	assert_eq(tail.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"a cup entrant lost its gold tail")
	assert_true(entrant.visible, "the entrant never showed")
	entrant.queue_free()


func test_a_rank_row_names_both_horizons_and_a_special_case() -> void:
	var root := EuropeChromeParts.rank()
	add_child(root)
	EuropeStageRankView.paint(root, ROW, {"row": {"rank": 1, "association": "ENG",
		"five_year": 100.0, "this_season": 20.0, "places_now": 4, "places_next": 3}})
	assert_eq(_label(root, "Cell0"), "01", "the rank row lost its place")
	assert_eq(_label(root, "Cell1"), "ENG", "the rank row lost its association")
	assert_eq(_label(root, "Cell2"), "100.00", "the rank row lost its five-season total")
	assert_eq(_label(root, "Cell3"), "20.00", "the rank row lost its season total")
	assert_eq(_label(root, "Cell4"), "4", "the rank row lost its current places")
	assert_eq(_label(root, "Cell5"), "3", "the rank row lost its next places")
	var place := root.get_node("Cell0") as Label
	assert_eq(place.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the place column lost its gold ink")
	assert_almost_eq(place.position.x, 0.0, 0.01,
		"the place cell doubled the row origin")
	assert_gte(place.position.y, 0.0, "the place cell left its row")
	for i in range(6):
		var cell := root.get_node("Cell%d" % i) as Label
		assert_lte(cell.position.y + cell.size.y, ROW.size.y + 2.0,
			"ranking cell %d dropped below its row" % i)
	var last := root.get_node("Cell5") as Label
	assert_lte(last.position.x + last.size.x, ROW.size.x + 0.01,
		"the last ranking cell ran past its row")
	var width := root.get_child_count()
	EuropeStageRankView.paint(root, ROW, {"row": {"rank": 2, "association": "LIE",
		"five_year": 4.5, "this_season": 1.0, "places_now": 1, "places_next": 1,
		"special": "CUP ONLY"}})
	assert_eq(root.get_child_count(), width, "a second rank row rebuilt its cells")
	assert_eq(_label(root, "Cell1"), "LIE · CUP ONLY", "the special case lost its note")
	root.queue_free()


func test_the_entrant_paint_keeps_its_bands_apart() -> void:
	for width in [363.0, 482.0, 509.33, 865.0]:
		var entrant := EuropeChromeParts.entrant()
		add_child(entrant)
		var rect := Rect2(24.0, 200.0, width, 22.0)
		EuropeStageEntrantView.paint(entrant, rect, {"row": {
			"club": "ENG-ARS1",
			"name": "A Very Long Club Name That Keeps Going And Going",
			"association": "ENG", "band": 1,
			"source": "A Very Long Source Line That Keeps Going", "kind": "cup"}})
		var name := entrant.get_node("Text") as Label
		var assoc := entrant.get_node("Assoc") as Label
		var tail := entrant.get_node("Tail") as Label
		assert_true(name.visible and assoc.visible and tail.visible,
			"an entrant hid a text band at width %s" % width)
		assert_lte(name.position.x + name.size.x, assoc.position.x - 8.0 + 0.01,
			"the entrant name runs into its association at width %s" % width)
		assert_gte(assoc.position.x, name.position.x - 0.01,
			"the association left its card at width %s" % width)
		assert_lte(assoc.position.x + assoc.size.x, tail.position.x - 8.0 + 0.01,
			"the association runs into the source tail at width %s" % width)
		assert_gte(assoc.size.x, 32.0 - 0.01,
			"the association narrowed below 32 at width %s" % width)
		assert_lte(assoc.size.x, 48.0 + 0.01,
			"the association grew past 48 at width %s" % width)
		assert_lte(tail.position.x + tail.size.x, rect.end.x + 0.01,
			"the source tail ran past its card at width %s" % width)
		assert_lte(tail.size.x, maxf(rect.size.x * 0.42, 40.0) + 0.01,
			"the source tail passed its share cap at width %s" % width)
		entrant.queue_free()
