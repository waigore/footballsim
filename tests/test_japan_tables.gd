extends GdToolsTest


const SAVE_DIR := "saves_japan_tables"
const CACHE_DIR := "cache_japan_tables"
const SNAP := "_jpn_tables.sqlite"
const CHAIN := ["POINTS", "GOAL DIFFERENCE", "GOALS FOR", "HEAD-TO-HEAD POINTS",
	"HEAD-TO-HEAD GOAL DIFFERENCE", "HEAD-TO-HEAD GOALS FOR", "FEWEST FAIR PLAY POINTS",
	"SEEDED LOTS"]

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base = LeagueSeasonBoot.create("_jpn_tables_base", "generated", "", 2283, ["J1L", "J2L"])
	assert_not_null(base, "the J1 and J2 pristine was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "the J1 pristine was never snapped")
	var season = TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _clubs() -> Array:
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM club WHERE competition_id = 'J1L' AND stub = 0 "
			+ "ORDER BY id;"):
		ids.append(str(row["id"]))
	return ids


func _play(home: String, away: String, home_goals: int, away_goals: int) -> void:
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = ?, "
		+ "away_goals = ? WHERE id = (SELECT id FROM league_fixture WHERE competition_id = 'J1L' "
		+ "AND home_club_id = ? AND away_club_id = ? LIMIT 1);",
		[home_goals, away_goals, home, away])


func _order(rows: Array, rules: Dictionary) -> Array:
	return LadderTiebreak.sort_table("J1L", rows, rules, 7).map(
		func(row: Dictionary) -> String: return str(row["club_id"]))


func test_both_tiers_read_the_eight_step_j_league_order() -> void:
	var season = _fresh("chain")
	for cid in ["J1L", "J2L"]:
		var rules: Dictionary = season.save.rules_for(cid)
		assert_eq(CompetitionProjectionTiebreakers.pick(cid, rules), CHAIN,
			"%s does not read the J.League table order" % cid)
		assert_true(bool(rules.get("h2h_both_legs", false)),
			"%s lost its both-legs head-to-head gate" % cid)
	assert_true(LadderTiebreak.applies(season.save.rules_for("J1L")),
		"J1 does not sort through the ladder tiebreak")


func test_head_to_head_waits_for_both_meetings() -> void:
	var season = _fresh("gate")
	var ids := _clubs()
	var a := str(ids[0])
	var b := str(ids[1])
	var rules: Dictionary = season.save.rules_for("J1L")
	var rows: Array = [{"club_id": b, "points": 10, "gf": 4, "ga": 4},
		{"club_id": a, "points": 10, "gf": 4, "ga": 4}]
	var lots := _order(rows, {"tiebreak_order": ["lots"]})
	_play(a, b, 2, 0)
	assert_eq(_order(rows, rules), lots,
		"one meeting decided head-to-head before both legs were played")
	var open := rules.duplicate()
	open["h2h_both_legs"] = false
	assert_eq(_order(rows, open), [a, b], "head-to-head without the gate ignored the meeting")
	_play(b, a, 1, 0)
	assert_eq(_order(rows, rules), [a, b],
		"head-to-head goal difference did not split level clubs after both legs")
	var mini := LadderTiebreak.mini_table("J1L", rows, rules)
	assert_true(LadderTiebreak.both_legs(mini, rows), "two meetings did not open the gate")
	assert_eq(int((mini[a] as Dictionary)["gf"]), 2, "head-to-head goals for miscounted")
	assert_eq(int((mini[b] as Dictionary)["gd"]), -1, "head-to-head goal difference miscounted")


func test_head_to_head_goals_for_splits_a_three_way_tie_in_one_pass() -> void:
	var rows: Array = [{"club_id": "A", "club_name": "A"}, {"club_id": "B", "club_name": "B"},
		{"club_id": "C", "club_name": "C"}]
	var mini := {
		"A": {"points": 6, "gd": 0, "gf": 5},
		"B": {"points": 6, "gd": 0, "gf": 7},
		"C": {"points": 6, "gd": 0, "gf": 3},
	}
	var ranked := LadderTiebreak.rank(rows, ["h2h_gd", "h2h_gf", "lots"], {"mini": mini})
	assert_eq(ranked.map(func(row: Dictionary) -> String: return str(row["club_id"])),
		["B", "A", "C"], "head-to-head goals for did not order the mini-league")
	assert_eq(LadderTiebreak.value("h2h_gf", {"club_id": "B"}, {"mini": mini}), 7.0,
		"head-to-head goals for read the wrong cell")


func test_disciplinary_points_count_the_j_league_card_scale() -> void:
	var season = _fresh("cards")
	var ids := _clubs()
	var rules: Dictionary = season.save.rules_for("J1L")
	var fixture := str(PLDatabase.row("SELECT id FROM league_fixture WHERE competition_id = 'J1L' "
		+ "LIMIT 1;").get("id", ""))
	var events := [
		[ids[0], "yellow", 0], [ids[0], "red", 1],
		[ids[1], "red", 0],
		[ids[2], "yellow", 0], [ids[2], "red", 0],
		[ids[3], "yellow", 0],
	]
	for event in events:
		PLDatabase.execute("INSERT INTO match_event (fixture_id, minute, kind, club_id, "
			+ "second_yellow) VALUES (?, 60, ?, ?, ?);",
			[fixture, str(event[1]), str(event[0]), int(event[2])])
	var group: Array = []
	for i in range(4):
		group.append({"club_id": str(ids[i])})
	var points := LadderTiebreak.fair_play("J1L", group, rules)
	assert_eq([int(points.get(ids[0], 0)), int(points.get(ids[1], 0)), int(points.get(ids[2], 0)),
		int(points.get(ids[3], 0))], [3, 3, 4, 1],
		"the card scale is not yellow 1, second yellow 3, straight red 3, yellow then red 4")
	season.record.standings.recompute()
	assert_eq(season.record.standings.table("J1L").size(), 20, "the J1 table lost a club")
