extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]
const MONTH := "2026-08"

var sheet := LeagueCalendarView.new()

var board := sheet.board


func before_all() -> void:
	add_child(board)


func after_all() -> void:
	if is_instance_valid(board):
		board.queue_free()


func _date(day: int) -> String:
	return "%s-%02d" % [MONTH, day]


func _days() -> Dictionary:
	return {
		_date(15): {"n": 2, "played": 1, "by_league": {"PL": {"n": 1, "played": 1}}},
		_date(16): {"n": 1, "played": 0, "by_league": {"PL": {"n": 1, "played": 0}}},
		_date(17): {"n": 1, "played": 1, "by_league": {"PL": {"n": 1, "played": 1}}},
	}


func _fixture(played: bool) -> Dictionary:
	var fx := {
		"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "ARS", "away_club_id": "CFC",
		"home_name": "Arsenal", "away_name": "Chelsea",
		"home_goals": 0, "away_goals": 0, "status": "pending",
	}
	if played:
		fx["status"] = "played"
		fx["home_goals"] = 2
		fx["events"] = [{"minute": 12, "kind": "goal", "club_id": "ARS",
			"player_name": "A. Striker"}]
	return fx


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"month": MONTH, "day": _date(15), "touch": false, "filters": [],
		"days": _days(), "day_fixtures": [_fixture(false)], "interests": []}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, view: Dictionary) -> Array:
	board.size = vp
	return sheet.layout(vp, view)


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


func _shown_cells() -> Array:
	var out: Array = []
	for cell in board._cells:
		if (cell["panel"] as Control).visible:
			out.append(cell)
	return out


func _shown_cards() -> Array:
	var out: Array = []
	for card in board.results._cards:
		if (card as Control).visible:
			out.append(card)
	return out


func _cell_fill(panel: Panel) -> Color:
	return (panel.get_theme_stylebox("panel") as StyleBoxFlat).bg_color


func test_every_cell_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp, _view())
		var cells := _of_kind(items, "cell")
		var shown := _shown_cells()
		assert_eq(shown.size(), cells.size(), "a day lost its Control at %s" % vp)
		for i in range(cells.size()):
			var rect: Rect2 = (cells[i] as Dictionary)["rect"]
			var panel: Panel = shown[i]["panel"]
			assert_almost_eq(panel.position.x, rect.position.x, 0.01,
				"day %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.position.y, rect.position.y, 0.01,
				"day %d left its rect at %s" % [i, vp])
			assert_almost_eq(panel.size.x, rect.size.x, 0.01,
				"day %d lost its width at %s" % [i, vp])
			assert_almost_eq(panel.size.y, rect.size.y, 0.01,
				"day %d lost its height at %s" % [i, vp])


func test_a_chip_lands_on_its_rect_and_reads_selected() -> void:
	var view := _view({"filters": [{"id": "", "label": "ALL", "selected": true},
		{"id": "UCL", "label": "UCL", "selected": false}]})
	var items := _open(DESKTOP, view)
	var chips := _of_kind(items, "cal_chip")
	var shown := _shown(board._chips)
	assert_eq(shown.size(), chips.size(), "a filter chip lost its Control")
	for i in range(chips.size()):
		var rect: Rect2 = (chips[i] as Dictionary)["rect"]
		assert_almost_eq((shown[i] as Control).position.x, rect.position.x, 0.01,
			"a chip left its rect")
		assert_almost_eq((shown[i] as Control).size.x, rect.size.x, 0.01,
			"a chip lost its width")
	assert_eq(_cell_fill(shown[0] as Panel), UiTheme.color(&"gold").darkened(0.1),
		"the selected chip lost its gold fill")
	assert_eq(_cell_fill(shown[1] as Panel), UiTheme.color(&"panel"),
		"an unselected chip left its panel fill")
	assert_eq((shown[0] as Panel).get_node("Text").text, "ALL", "a chip lost its label")


func test_a_pending_day_reads_its_count_on_gold_and_a_light_panel() -> void:
	var items := _open(DESKTOP, _view())
	var cells := _of_kind(items, "cell")
	var panels := _shown_cells()
	var pending: Dictionary = panels[15]
	var pending_rect: Rect2 = (cells[15] as Dictionary)["rect"]
	assert_almost_eq((pending["panel"] as Panel).position.x, pending_rect.position.x, 0.01,
		"the pending day walked off its rect")
	assert_eq((pending["count"] as Label).text, "0/1", "the pending day lost its count")
	assert_eq((pending["count"] as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "an unfinished day left its gold count")
	assert_eq((pending["day"] as Label).text, "16", "the cell lost its day number")
	assert_eq(_cell_fill(pending["panel"] as Panel), UiTheme.color(&"panel_light"),
		"a day with fixtures left its light panel")


func test_a_settled_day_reads_its_count_on_live() -> void:
	_open(DESKTOP, _view())
	var settled: Dictionary = _shown_cells()[16]
	assert_eq((settled["count"] as Label).text, "1/1", "the settled day lost its count")
	assert_eq((settled["count"] as Label).get_theme_color("font_color"),
		UiTheme.color(&"live"), "a settled day left its live count")


func test_a_quiet_day_keeps_a_dim_day_number_and_hides_its_count() -> void:
	_open(DESKTOP, _view())
	var quiet: Dictionary = _shown_cells()[0]
	assert_false((quiet["count"] as Label).visible, "an empty day kept its count")
	assert_eq((quiet["day"] as Label).get_theme_color("font_color"),
		UiTheme.color(&"dim"), "an empty day left its dim number")
	assert_eq(_cell_fill(quiet["panel"] as Panel), UiTheme.color(&"panel"),
		"an empty day left its panel fill")


func test_the_selected_day_reads_on_gold_with_ink() -> void:
	_open(DESKTOP, _view())
	var selected: Dictionary = _shown_cells()[14]
	assert_eq(_cell_fill(selected["panel"] as Panel),
		UiTheme.color(&"gold").darkened(0.25), "the selected day lost its gold fill")
	assert_eq((selected["day"] as Label).get_theme_color("font_color"),
		UiTheme.color(&"ink"), "the selected day left its ink")
	assert_eq((selected["count"] as Label).get_theme_color("font_color"),
		UiTheme.color(&"ink"), "the selected day left its count ink")


func test_the_weekday_row_sits_above_the_grid() -> void:
	_open(DESKTOP, _view())
	var letters := _shown(board._weekdays)
	assert_eq(letters.size(), 7, "the weekday row lost a letter")
	assert_eq((letters[0] as Label).text, "S", "the weekday row lost its first letter")
	var top: float = (_shown_cells()[0]["panel"] as Control).position.y
	for letter in letters:
		assert_lt((letter as Label).position.y, top, "a weekday letter sank into the grid")
		assert_eq((letter as Label).get_theme_color("font_color"),
			UiTheme.color(&"dim"), "a weekday letter left its dim ink")


func test_the_weekday_row_clears_the_filter_chips() -> void:
	for vp in VIEWPORTS:
		var view := _view({"touch": vp == PHONE, "filters": [
			{"id": "", "label": "ALL", "selected": true},
			{"id": "UCL", "label": "UCL", "selected": false},
			{"id": "UEL", "label": "UEL", "selected": false},
			{"id": "UECL", "label": "UECL", "selected": false}]})
		var items := _open(vp, view)
		var chips := _of_kind(items, "cal_chip")
		var letters := _shown(board._weekdays)
		assert_eq(letters.size(), 7, "the weekday row lost a letter with chips at %s" % vp)
		for letter in letters:
			var control := letter as Label
			var ink := Rect2(control.global_position, control.size)
			for chip in chips:
				var row: Dictionary = chip
				assert_false(ink.intersects(row["rect"] as Rect2),
					"the %s chip covers the weekday %s at %s" % [
					str(row.get("label", "")), control.text, vp])


func test_a_dayless_month_hides_the_weekday_row() -> void:
	board.settle([])
	assert_eq(_shown(board._weekdays).size(), 0, "an empty board kept its weekday row")


func test_a_second_settle_reuses_the_pool() -> void:
	_open(DESKTOP, _view())
	var cells: int = board._cells.size()
	var chips: int = board._chips.size()
	var nodes: int = board.get_child_count()
	_open(DESKTOP, _view())
	assert_eq(board._cells.size(), cells, "a second layout grew the cell pool")
	assert_eq(board._chips.size(), chips, "a second layout grew the chip pool")
	assert_eq(board.get_child_count(), nodes, "a second layout minted new Controls")
	board.settle([])
	assert_eq(board._cells.size(), cells, "an empty board grew the cell pool")
	assert_eq(_shown_cells().size(), 0, "an empty board kept a day")


func test_a_cup_day_reads_its_cup_count() -> void:
	var days := {_date(15): {"n": 2, "played": 0,
		"by_league": {"FAC": {"n": 2, "played": 0}}}}
	var items := _open(DESKTOP, _view({"days": days, "day_fixtures": [], "day": ""}))
	var cup: Dictionary = _shown_cells()[14]
	var marks: Array = _shown(cup["marks"])
	assert_eq(marks.size(), 1, "a cup day lost its mark")
	assert_eq((marks[0] as Label).text, "CUP 2", "a cup day lost its cup count")
	var mark_rect: Rect2 = (_of_kind(items, "cell")[14] as Dictionary)["rect"]
	assert_gt((marks[0] as Label).global_position.y, mark_rect.position.y,
		"the cup mark rose above its cell")
	assert_lt((marks[0] as Label).global_position.y, mark_rect.end.y,
		"the cup mark sank below its cell")
	assert_eq((marks[0] as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "a cup mark left its gold ink")


func test_a_many_league_day_names_each_league() -> void:
	var days := {_date(15): {"n": 3, "played": 0, "by_league": {
		"PL": {"n": 2, "played": 0}, "UCL": {"n": 1, "played": 0}}}}
	_open(DESKTOP, _view({"days": days, "day_fixtures": [], "day": ""}))
	var marks: Array = _shown(_shown_cells()[14]["marks"])
	assert_eq(marks.size(), 1, "a multi-league day drew a stray mark")
	assert_eq((marks[0] as Label).text, "PL2 · UCL1", "a multi-league day lost a mark")
	assert_eq((marks[0] as Label).get_theme_color("font_color"),
		UiTheme.color(&"soft"), "a league mark left its soft ink")


func test_a_uefa_day_separates_champions_from_conference() -> void:
	var days := {_date(15): {"n": 40, "played": 0, "by_league": {
		"UCL": {"n": 14, "played": 0}, "UECL": {"n": 26, "played": 0}}}}
	_open(DESKTOP, _view({"days": days, "day_fixtures": [], "day": ""}))
	var cell: Dictionary = _shown_cells()[14]
	var marks: Array = _shown(cell["marks"])
	assert_eq(marks.size(), 1, "a mixed UEFA day lost its marks")
	assert_eq((marks[0] as Label).text, "UCL14 · UECL26",
		"a mixed UEFA day collapsed its competitions")
	var panel: Panel = cell["panel"]
	_inside(marks[0] as Control, Rect2(panel.global_position, panel.size),
		"the mixed UEFA mark", DESKTOP)


func test_a_long_competition_id_shortens_to_its_initials() -> void:
	assert_eq(LeagueCalendarBoard.mark_token("alpha beta gamma delta"), "ABGD",
		"a long id kept its whole name")
	assert_eq(LeagueCalendarBoard.mark_token(""), "", "an empty id minted a token")


func test_a_competition_without_a_name_keeps_its_id() -> void:
	var days := {_date(15): {"n": 2, "played": 0, "by_league": {
		"ZZZ": {"n": 1, "played": 0}, "PL": {"n": 1, "played": 0}}}}
	assert_eq(LeagueCalendarBoard.mark_legend(days), "PL PREMIER LEAGUE · ZZZ",
		"an unnamed competition left the month legend")


func test_a_single_league_day_keeps_its_cell_clean() -> void:
	_open(DESKTOP, _view())
	assert_eq(_shown(_shown_cells()[14]["marks"]).size(), 0,
		"a single-league day drew a league mark")


func test_a_league_head_names_its_matchday() -> void:
	var league := _fixture(false)
	league["competition_id"] = "PL"
	var euro := _fixture(false)
	euro["id"] = "gw01-LIV-MCI"
	euro["competition_id"] = "UCL"
	_open(DESKTOP, _view({"day_fixtures": [league, euro]}))
	var shown := _shown(board._heads)
	assert_eq(shown.size(), 2, "a league head lost its Control")
	assert_true((shown[0] as Label).text.contains("GW 1"),
		"the league head lost its matchday: %s" % (shown[0] as Label).text)


func test_a_continental_head_reads_the_uefa_night() -> void:
	var league := _fixture(false)
	league["competition_id"] = "PL"
	var euro := _fixture(false)
	euro["id"] = "gw01-LIV-MCI"
	euro["competition_id"] = "UCL"
	_open(DESKTOP, _view({"day_fixtures": [league, euro]}))
	var shown := _shown(board._heads)
	assert_eq(shown.size(), 2, "the continental head left the board")
	assert_true((shown[1] as Label).text.begins_with("UEFA NIGHT"),
		"the continental head lost its billing: %s" % (shown[1] as Label).text)


func test_a_continental_head_names_a_conmebol_night() -> void:
	var league := _fixture(false)
	league["competition_id"] = "PL"
	var lib := _fixture(false)
	lib["id"] = "gw01-FLA-CABJ"
	lib["competition_id"] = "LIB"
	_open(DESKTOP, _view({"day_fixtures": [league, lib]}))
	var shown := _shown(board._heads)
	assert_eq(shown.size(), 2, "the continental head left the board")
	assert_true((shown[1] as Label).text.begins_with("CONMEBOL NIGHT"),
		"a CONMEBOL head kept UEFA billing: %s" % (shown[1] as Label).text)


func test_a_cup_head_names_its_stage() -> void:
	var league := _fixture(false)
	league["competition_id"] = "PL"
	var cup := _fixture(false)
	cup["id"] = "gw01-LIV-MCI"
	cup["competition_id"] = "FAC"
	cup["stage"] = "R3"
	_open(DESKTOP, _view({"day_fixtures": [league, cup]}))
	var shown := _shown(board._heads)
	assert_eq(shown.size(), 2, "the cup head left the board")
	assert_true((shown[1] as Label).text.contains(LeagueCupView.stage_name("FAC", "R3")),
		"the cup head lost its stage: %s" % (shown[1] as Label).text)


func test_a_played_fixture_settles_as_a_result_card() -> void:
	var items := _open(DESKTOP, _view({"day_fixtures": [_fixture(true)]}))
	var fixtures := _of_kind(items, "fixture")
	assert_eq(fixtures.size(), 1, "the fixture left the layout")
	var cards := _shown_cards()
	assert_eq(cards.size(), 1, "the fixture lost its result card")
	assert_eq((cards[0] as ResultCard).kind, "result", "a played fixture did not settle")


func test_a_pending_fixture_reads_as_a_fixture_card() -> void:
	_open(DESKTOP, _view({"day_fixtures": [_fixture(false)]}))
	var cards := _shown_cards()
	assert_eq(cards.size(), 1, "the pending fixture lost its card")
	assert_eq((cards[0] as ResultCard).kind, "fixture", "a pending fixture settled as a result")


func test_a_wide_day_list_fills_two_columns_left_to_right() -> void:
	var a := _fixture(false)
	var b := _fixture(false)
	b["id"] = "gw01-LIV-MCI"
	b["home_name"] = "Liverpool"
	b["away_name"] = "Man City"
	var items := _open(DESKTOP, _view({"day_fixtures": [a, b]}))
	var fixtures := _of_kind(items, "fixture")
	assert_eq(fixtures.size(), 2, "the wide day list lost a fixture")
	var first: Rect2 = fixtures[0]["rect"]
	var second: Rect2 = fixtures[1]["rect"]
	assert_eq(first.position.x, LeagueReportCompact.GRID_EDGE,
		"the day list left the results grid margin")
	assert_gt(second.position.x, first.position.x, "the day list did not fill a second column")
	assert_eq(first.position.y, second.position.y, "the first two day fixtures are not on one line")
	assert_lte(second.end.x, DESKTOP.x - LeagueReportCompact.GRID_EDGE + 0.01,
		"the right day column runs off the sheet")


func test_a_narrow_day_list_keeps_one_column() -> void:
	var a := _fixture(false)
	var b := _fixture(false)
	b["id"] = "gw01-LIV-MCI"
	for vp in [PHONE, Vector2(730.0, 411.0)]:
		var items := _open(vp, _view({"day_fixtures": [a, b]}))
		var fixtures := _of_kind(items, "fixture")
		assert_eq(fixtures.size(), 2, "a narrow day list lost a fixture at %s" % vp)
		for i in range(fixtures.size()):
			var rect: Rect2 = fixtures[i]["rect"]
			assert_eq(rect.position.x, LeagueReportCompact.GRID_EDGE,
				"a narrow day fixture left the single column at %s" % vp)
			if i > 0:
				assert_gt(rect.position.y, (fixtures[i - 1]["rect"] as Rect2).position.y,
					"two narrow day fixtures share a line at %s" % vp)


func test_a_phone_day_row_meets_the_tap_floor() -> void:
	var items := _open(PHONE, _view({"touch": true, "day_fixtures": [_fixture(false)]}))
	for item in _of_kind(items, "fixture"):
		assert_gte((item["rect"] as Rect2).size.y, UiTokens.TAP_H,
			"a phone day fixture is under a finger")


func test_a_new_competition_head_restarts_the_day_grid() -> void:
	var league := _fixture(false)
	league["competition_id"] = "PL"
	var euro := _fixture(false)
	euro["id"] = "gw01-LIV-MCI"
	euro["competition_id"] = "UCL"
	var items := _open(DESKTOP, _view({"day_fixtures": [league, euro]}))
	var head := Rect2()
	for item in _of_kind(items, "league_head"):
		head = item["rect"]
	assert_eq(head.position.x, 24.0, "the day head left the sheet margin")
	assert_almost_eq(head.size.x, DESKTOP.x - 48.0, 0.01, "the day head is not full width")
	var fixtures := _of_kind(items, "fixture")
	var euro_rect: Rect2 = fixtures[1]["rect"]
	var league_rect: Rect2 = fixtures[0]["rect"]
	assert_eq(league_rect.position.x, LeagueReportCompact.GRID_EDGE,
		"the first league did not start at the left column")
	assert_eq(euro_rect.position.x, LeagueReportCompact.GRID_EDGE,
		"the second competition did not restart the day grid")
	assert_gte(euro_rect.position.y, head.end.y,
		"a day fixture climbed over its competition head")


func test_the_sheet_keeps_the_fixture_clubs_for_the_interest_zones() -> void:
	_open(DESKTOP, _view({"day_fixtures": [_fixture(false)]}))
	var clubs: Array = []
	for zone in sheet.strip.name_zones():
		clubs.append(str(zone["club_id"]))
	assert_true(clubs.has("ARS"), "the home club has no name zone")
	assert_true(clubs.has("CFC"), "the away club has no name zone")
	for zone in sheet.strip.name_zones():
		var rect: Rect2 = zone["rect"]
		assert_eq(sheet.names.at(rect.get_center()), str(zone["club_id"]),
			"the sheet forgot a fixture name")


func test_phone_name_zones_meet_the_tap_floor() -> void:
	_open(PHONE, _view({"touch": true, "day_fixtures": [_fixture(true)]}))
	var zones: Array = sheet.strip.name_zones()
	assert_eq(zones.size(), 2, "a phone result lost its club name zones")
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		assert_gte(rect.size.y, UiChrome.TAP_H, "a phone club name zone is under a finger")
		assert_gte(rect.size.x, UiTokens.TAP_MIN_W, "a phone club name zone is too narrow")


func test_the_sheet_layer_is_the_board_and_it_paints_no_body() -> void:
	assert_false(sheet.has_method("draw_body"), "the calendar still paints a body")
	assert_true(sheet.calendar_layer() is LeagueCalendarBoard,
		"the calendar layer is not its Control board")
	assert_eq(sheet.calendar_layer(), sheet.board, "the layer is another board")


func test_each_day_reads_its_number_and_count_inside_its_own_cell() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view())
		var cells: Array = _shown_cells()
		assert_eq(cells.size(), 31, "August lost a day at %s" % vp)
		for i in range(cells.size()):
			var cell: Dictionary = cells[i]
			var panel: Panel = cell["panel"]
			var box := Rect2(panel.global_position, panel.size)
			_inside(cell["day"] as Control, box, "day %d's number" % (i + 1), vp)
			if (cell["count"] as Control).visible:
				_inside(cell["count"] as Control, box, "day %d's count" % (i + 1), vp)
			for mark in cell["marks"]:
				if (mark as Control).visible:
					_inside(mark as Control, box, "day %d's mark" % (i + 1), vp)


func test_a_cup_mark_stays_inside_its_cell() -> void:
	var days := {_date(15): {"n": 2, "played": 0,
		"by_league": {"FAC": {"n": 2, "played": 0}}},
		_date(16): {"n": 3, "played": 0, "by_league": {
			"PL": {"n": 2, "played": 0}, "UCL": {"n": 1, "played": 0}}}}
	_open(DESKTOP, _view({"days": days, "day_fixtures": [], "day": ""}))
	for cell in _shown_cells():
		var panel: Panel = cell["panel"]
		var box := Rect2(panel.global_position, panel.size)
		for mark in cell["marks"]:
			if (mark as Control).visible:
				_inside(mark as Control, box, "a league mark", DESKTOP)


func test_the_fixture_list_starts_below_the_last_week_row() -> void:
	for month in ["2026-07", "2026-08", "2026-09"]:
		var items := _open(DESKTOP, _view({"month": month, "day": ""}))
		var fixtures := _of_kind(items, "fixture")
		assert_eq(fixtures.size(), 1, "the %s day lost its fixture" % month)
		var first: Rect2 = (fixtures[0] as Dictionary)["rect"]
		var bottom := 0.0
		for cell in _of_kind(items, "cell"):
			var rect: Rect2 = (cell as Dictionary)["rect"]
			bottom = maxf(bottom, rect.end.y)
			assert_false(rect.intersects(first), "a %s day cell holds the fixture row" % month)
		assert_gte(first.position.y, bottom, "the fixture list covers the %s grid" % month)
		assert_lt(first.position.y - bottom, LeagueCalendarView.cell_pitch(DESKTOP, false),
			"the %s grid left a blank week row above the fixtures" % month)


func _inside(control: Control, box: Rect2, what: String, vp: Vector2) -> void:
	var ink := Rect2(control.global_position, control.size)
	assert_gte(ink.position.x, box.position.x - 0.5, "%s left its cell at %s" % [what, vp])
	assert_gte(ink.position.y, box.position.y - 0.5, "%s rose out of its cell at %s" % [what, vp])
	assert_lte(ink.end.x, box.end.x + 0.5, "%s ran off its cell at %s" % [what, vp])
	assert_lte(ink.end.y, box.end.y + 0.5, "%s sank out of its cell at %s" % [what, vp])
