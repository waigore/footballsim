extends GdToolsTest


var _path := ""


func before_all() -> void:
	var folder := TestScratch.dir("h2h_tiebreak")
	_path = ProjectSettings.globalize_path(folder.path_join("h2h.sqlite"))
	if FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)
	var db := SQLite.new()
	db.path = _path
	assert_true(db.open_db(), "the head-to-head database did not open")
	assert_true(db.query(
		"CREATE TABLE league_fixture (id TEXT PRIMARY KEY, competition_id TEXT, "
		+ "home_club_id TEXT, away_club_id TEXT, home_goals INTEGER, away_goals INTEGER, "
		+ "status TEXT);"), "the fixture table was not created")
	db.close_db()
	assert_true(PLDatabase.open_path(_path), "the fixture database did not reopen")
	_played("g1", "GSL", "A", "B", 2, 0)
	_played("g2", "GSL", "B", "A", 0, 1)
	_played("g3", "GSL", "A", "C", 9, 0)
	_played("t1", "TSL", "A", "B", 1, 0)
	_played("t2", "TSL", "B", "A", 0, 3)


func after_all() -> void:
	PLDatabase.reset()
	if _path != "" and FileAccess.file_exists(_path):
		DirAccess.remove_absolute(_path)


func test_templates_turn_head_to_head_on() -> void:
	assert_true(H2HTiebreak.enabled("GSL", {}), "the Super League lost head-to-head")
	assert_true(H2HTiebreak.enabled("GSL2", {}), "the second division lost head-to-head")
	assert_true(H2HTiebreak.enabled("TSL", {}), "the Super Lig lost head-to-head")
	assert_true(H2HTiebreak.enabled("TL1", {}), "1. Lig lost head-to-head")
	assert_false(H2HTiebreak.enabled("PL", {}), "the Premier League gained head-to-head")
	assert_false(H2HTiebreak.enabled("GSL", {"h2h_tiebreak": false}),
		"an explicit flag did not turn head-to-head off")
	assert_true(H2HTiebreak.enabled("PL", {"h2h_tiebreak": true}),
		"an explicit flag did not turn head-to-head on")


func test_both_legs_rank_the_mini_table_ahead_of_overall_goal_difference() -> void:
	var rows: Array = [_club("B", 10, 9, 12, 7), _club("A", 10, 0, 4, 1)]
	var ordered := H2HTiebreak.apply(rows, "GSL", {}, {})
	assert_eq(_ids(ordered), ["A", "B"], "head-to-head did not outrank overall goal difference")
	var turkey := H2HTiebreak.apply(rows, "TSL", {}, {})
	assert_eq(_ids(turkey), ["A", "B"], "the Super Lig did not use its head-to-head results")
	var plain := H2HTiebreak.apply(rows, "PL", {}, {})
	assert_eq(_ids(plain), ["B", "A"], "a league without the flag reordered the table")


func test_a_missing_return_leg_falls_back_to_overall_goal_difference() -> void:
	var rows: Array = [_club("B", 8, 4, 6), _club("A", 8, 0, 5)]
	var one_way: Array = [{"home": "A", "away": "B", "hg": 4, "ag": 0},
		{"home": "A", "away": "B", "hg": 3, "ag": 0}]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, one_way, {}, {})), ["B", "A"],
		"a one-way series used head-to-head points")
	var both: Array = [{"home": "A", "away": "B", "hg": 1, "ag": 0},
		{"home": "B", "away": "A", "hg": 0, "ag": 2}]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, both, {}, {})), ["A", "B"],
		"both legs did not use the mini-table")


func test_every_pair_must_have_both_legs_before_the_group_uses_head_to_head() -> void:
	var rows: Array = [_club("A", 6, 1, 4), _club("B", 6, 3, 5), _club("C", 6, 0, 2)]
	var meetings: Array = [
		{"home": "A", "away": "B", "hg": 2, "ag": 0},
		{"home": "B", "away": "A", "hg": 0, "ag": 1},
		{"home": "A", "away": "C", "hg": 3, "ag": 0},
		{"home": "C", "away": "A", "hg": 0, "ag": 1},
		{"home": "B", "away": "C", "hg": 1, "ag": 0},
	]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, meetings, {}, {})), ["B", "A", "C"],
		"an unfinished pair still used head-to-head")


func test_head_to_head_goal_difference_splits_equal_mini_points() -> void:
	var rows: Array = [_club("B", 9, 8, 9), _club("A", 9, 0, 3)]
	var meetings: Array = [
		{"home": "A", "away": "B", "hg": 2, "ag": 0},
		{"home": "B", "away": "A", "hg": 1, "ag": 0},
	]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, meetings, {}, {})), ["A", "B"],
		"head-to-head goal difference did not split equal points")


func test_later_meetings_still_count_in_the_mini_table() -> void:
	var rows: Array = [_club("B", 4, 6, 8), _club("A", 4, 0, 2)]
	var meetings: Array = [
		{"home": "A", "away": "B", "hg": 1, "ag": 0},
		{"home": "B", "away": "A", "hg": 1, "ag": 0},
		{"home": "A", "away": "B", "hg": 1, "ag": 0},
	]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, meetings, {}, {})), ["A", "B"],
		"a third meeting was left out of the mini-table")


func test_matches_outside_the_tied_group_do_not_count() -> void:
	var rows: Array = [_club("B", 5, 2, 4), _club("A", 5, 0, 3)]
	var meetings: Array = [
		{"home": "A", "away": "B", "hg": 1, "ag": 1},
		{"home": "B", "away": "A", "hg": 1, "ag": 1},
		{"home": "A", "away": "C", "hg": 8, "ag": 0},
	]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, meetings, {}, {})), ["B", "A"],
		"a match against a third club entered the mini-table")


func test_regular_season_finish_splits_the_super_league_after_the_lock() -> void:
	var rows: Array = [_club("B", 20, 7, 10), _club("A", 20, 1, 4)]
	var reg := {"A": 0, "B": 5}
	var one_way: Array = [{"home": "B", "away": "A", "hg": 3, "ag": 0}]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, one_way, reg, {})), ["A", "B"],
		"regular-season finish did not break an unfinished head-to-head")
	var both: Array = [
		{"home": "B", "away": "A", "hg": 1, "ag": 0},
		{"home": "A", "away": "B", "hg": 0, "ag": 2},
	]
	assert_eq(_ids(H2HTiebreak.order_tied(rows, both, reg, {})), ["B", "A"],
		"regular-season finish outranked a finished head-to-head")


func test_the_split_keeps_head_to_head_inside_each_band() -> void:
	_played("g4", "GSL", "C", "A", 10, 0)
	var rows: Array = [_club("B", 11, 9, 9), _club("C", 11, 1, 2), _club("A", 11, 0, 3)]
	var lock := {"championship": ["A", "C"], "europe": ["B"], "relegation": []}
	var ordered := H2HTiebreak.apply(rows, "GSL", {}, lock)
	assert_eq(_ids(ordered), ["C", "A", "B"], "bands mixed or ignored head-to-head")


func test_goal_difference_then_goals_then_name_finish_the_order() -> void:
	var by_gd: Array = [_club("A", 7, 0, 4, 9), _club("B", 7, 2, 3, 0)]
	assert_eq(_ids(H2HTiebreak.order_tied(by_gd, [], {}, {})), ["B", "A"],
		"wins outranked goal difference")
	var by_gf: Array = [_club("B", 7, 0, 2), _club("A", 7, 0, 5)]
	assert_eq(_ids(H2HTiebreak.order_tied(by_gf, [], {}, {})), ["A", "B"],
		"goals for did not split equal goal difference")
	var alpha := _club("2", 7, 0, 1)
	alpha["club_name"] = "Alpha"
	var zebra := _club("1", 7, 0, 1)
	zebra["club_name"] = "Zebra"
	assert_eq(_ids(H2HTiebreak.order_tied([zebra, alpha], [], {}, {})), ["2", "1"],
		"club name did not finish the order")


func test_ties_cost_one_query_and_a_settled_table_costs_none() -> void:
	var tied: Array = [_club("B", 10, 9, 9), _club("A", 10, 0, 1),
		_club("D", 4, 3, 3), _club("C", 4, 0, 1)]
	var before := PLDatabase.query_count
	var ordered := H2HTiebreak.apply(tied, "GSL", {}, {})
	assert_eq(PLDatabase.query_count - before, 1, "tied clubs did not share one fixture query")
	assert_eq(_ids(ordered), ["A", "B", "D", "C"],
		"two tied groups were not ordered from that one query")
	var settled: Array = [_club("A", 10, 1, 1), _club("B", 7, 4, 4)]
	before = PLDatabase.query_count
	var unchanged := H2HTiebreak.apply(settled, "GSL", {}, {})
	assert_eq(PLDatabase.query_count - before, 0, "a settled table still queried fixtures")
	assert_eq(_ids(unchanged), ["A", "B"], "a settled table changed order")
	before = PLDatabase.query_count
	H2HTiebreak.apply(tied, "PL", {}, {})
	assert_eq(PLDatabase.query_count - before, 0, "a league without the flag queried fixtures")


func _played(id: String, competition_id: String, home: String, away: String,
		home_goals: int, away_goals: int) -> void:
	assert_true(PLDatabase.execute(
		"INSERT INTO league_fixture (id, competition_id, home_club_id, away_club_id, "
		+ "home_goals, away_goals, status) VALUES (?, ?, ?, ?, ?, ?, 'played');",
		[id, competition_id, home, away, home_goals, away_goals]),
		"a fixture did not insert")


func _club(id: String, points: int, gd: int, gf: int, won: int = 0) -> Dictionary:
	return {
		"club_id": id, "club_name": id, "points": points, "gf": gf, "ga": gf - gd, "won": won,
	}


func _ids(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		out.append(str((row as Dictionary)["club_id"]))
	return out
