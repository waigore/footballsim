extends GdToolsTest


const DIR := "user://sa_conmebol_season"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func test_the_libertadores_group_stage_fills_to_32() -> void:
	var season := LeagueSeasonBoot.create("conmebol_season", "generated", "fixture_days", 707,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL save did not boot")
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	assert_true(LeagueConmebol.has_stage("LIB", "GS"), "the Libertadores group stage was not drawn")
	var members := LeagueConmebol.entrants("LIB", "GS")
	assert_eq(members.size(), 32, "the Libertadores group field is not 32 clubs")
	season.close()


func test_the_sudamericana_group_stage_fills_to_32() -> void:
	var season := LeagueSeasonBoot.create("conmebol_season2", "generated", "fixture_days", 708,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL save did not boot")
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	_play_rounds(season, "SUD", "F1")
	assert_true(LeagueConmebol.has_stage("SUD", "GS"), "the Sudamericana group stage was not drawn")
	var members := LeagueConmebol.entrants("SUD", "GS")
	assert_eq(members.size(), 32, "the Sudamericana group field is not 32 clubs")
	season.close()


func _play_rounds(season: LeagueSeason, competition_id: String, round_id: String) -> void:
	for fx in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND stage = ? ORDER BY leg;",
			[competition_id, round_id]):
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		var hg := 2 if home < away else 1
		var ag := 1 if home < away else 2
		LeagueCupTie.record_auto(season, fx, hg, ag)
	LeagueConmebolState.advance(season, competition_id, round_id)


func test_the_group_stage_lays_out_eight_groups_of_four() -> void:
	var season := LeagueSeasonBoot.create("conmebol_groups", "generated", "fixture_days", 709,
		["BSA", "APD"], false, [], false, true)
	_play_rounds(season, "LIB", "F1")
	_play_rounds(season, "LIB", "F2")
	_play_rounds(season, "LIB", "F3")
	var groups := LeagueGroupFixtures.groups("LIB")
	assert_eq(groups.size(), 8, "the Libertadores did not lay out eight groups")
	for group_id in groups:
		assert_eq(LeagueGroupFixtures.clubs("LIB", str(group_id)).size(), 4,
			"group %s is not four clubs" % group_id)
	var count := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS';")
	assert_eq(int(count.get("n", 0)), 96, "the group stage is not 96 fixtures (8 x 12)")
	var first_group := str(groups[0])
	var before: Array = LeagueGroupFixtures.table("LIB", first_group)
	assert_eq(before.size(), 4, "an unplayed group table should still list four clubs")
	assert_eq(int((before[0] as Dictionary).get("played", -1)), 0, "unplayed rows should show zero")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "ORDER BY id LIMIT 1);")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1);")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 0, away_goals = 3 "
		+ "WHERE competition_id = 'LIB' AND stage = 'GS' AND id = ("
		+ "SELECT id FROM league_fixture WHERE competition_id = 'LIB' AND stage = 'GS' "
		+ "AND status <> 'played' ORDER BY id LIMIT 1);")
	var after: Array = LeagueGroupFixtures.table("LIB", first_group)
	var played_total := 0
	for row in after:
		played_total += int((row as Dictionary).get("played", 0))
	assert_gte(played_total, 1, "played group fixtures should tally onto the table")
	season.close()
