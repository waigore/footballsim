extends GdToolsTest


const DIR := "user://sa_cbf_order"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func test_brazil_declares_the_cbf_order_and_the_others_do_not() -> void:
	assert_true(LeagueStandings.wins_before_gd("BSA"), "Série A does not sort by wins first")
	assert_true(LeagueStandings.wins_before_gd("BSB"), "Série B does not sort by wins first")
	assert_false(LeagueStandings.wins_before_gd("PL"), "the Premier League took the Brazilian order")
	assert_false(LeagueStandings.wins_before_gd("LL"), "La Liga took the Brazilian order")


func test_a_more_winning_club_outranks_a_better_goal_difference() -> void:
	var season := LeagueSeasonBoot.create("cbf_order", "generated", "fixture_days", 900,
		["BSA"], false, [], false)
	assert_not_null(season, "Brazil did not boot")
	var table: Array = season.record.standings.table("BSA")
	assert_eq(table.size(), 20, "Série A is not 20 clubs")
	var a := str(table[0]["club_id"])
	var b := str(table[1]["club_id"])
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'BSA';")
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'BSA';")
	_seed_row(a, "BSA", 10, 6, 0, 4, 12, 12, 18)
	_seed_row(b, "BSA", 10, 5, 3, 2, 20, 8, 18)
	var rows: Array = season.record.standings.table("BSA")
	var a_pos := int(_row(rows, a).get("position", 0))
	var b_pos := int(_row(rows, b).get("position", 0))
	assert_eq(a_pos, 1, "the club with more wins should be first")
	assert_eq(b_pos, 2, "the club with the better goal difference should be second")
	season.close()


func _seed_row(club_id: String, competition_id: String, played: int, won: int, drawn: int,
		lost: int, gf: int, ga: int, points: int) -> void:
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, competition_id, season_index, played, won, drawn, "
		+ "lost, gf, ga, points) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?, ?);",
		[club_id, competition_id, played, won, drawn, lost, gf, ga, points])


func _row(rows: Array, club_id: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary)["club_id"]) == club_id:
			return row
	return {}
