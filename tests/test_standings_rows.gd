extends GdToolsTest


const RULES := {"win_points": 3, "draw_points": 1}


func _row(club: String, points: int, gf: int = 0, ga: int = 0) -> Dictionary:
	var row := LeagueStandings.blank(club)
	row["points"] = points
	row["gf"] = gf
	row["ga"] = ga
	return row


func test_blank_rows_open_level() -> void:
	var row := LeagueStandings.blank("ENG-MUN1")
	assert_eq(str(row["club_id"]), "ENG-MUN1", "the blank row lost its club")
	for key in ["played", "won", "drawn", "lost", "gf", "ga", "points"]:
		assert_eq(int(row[key]), 0, "a blank row opens %s at zero" % key)


func test_tally_reads_points_and_the_side() -> void:
	var acc := {"A": LeagueStandings.blank("A")}
	LeagueStandings.tally(acc, "A", 2, 1, RULES, "home")
	var row: Dictionary = acc["A"]
	assert_eq(int(row["played"]), 1, "the tally lost the appearance")
	assert_eq(int(row["won"]), 1, "the tally lost the win")
	assert_eq(int(row["points"]), 3, "the tally lost the win points")
	assert_eq(int(row["home_gf"]), 2, "the tally lost the home goals")
	assert_eq(int(row["home_ga"]), 1, "the tally lost the home goals against")
	LeagueStandings.tally(acc, "A", 0, 0, RULES, "away")
	assert_eq(int(row["points"]), 4, "a draw did not add its point")
	assert_eq(int(row["drawn"]), 1, "a draw did not land in the row")
	assert_eq(int(row["away_drawn"]), 1, "a draw did not land in the away split")
	assert_eq(int(row["away_ga"]), 0, "the away split lost its goals against")


func test_tally_ignores_a_club_outside_the_table() -> void:
	var acc := {}
	LeagueStandings.tally(acc, "GHOST", 1, 0, RULES)
	assert_true(acc.is_empty(), "a tally minted a row for a club outside the table")


func test_order_reads_points_then_goal_difference_then_goals() -> void:
	var a := _row("A", 10, 5, 2)
	var b := _row("B", 10, 4, 1)
	assert_true(LeagueStandings.order(a, b), "goal difference did not break the points tie")
	var c := _row("C", 10, 6, 3)
	assert_true(LeagueStandings.order(c, a), "goals did not break the goal-difference tie")
	assert_false(LeagueStandings.order(a, c), "the order read the goals backwards")
	var d := _row("D", 11, 0, 9)
	assert_true(LeagueStandings.order(d, c), "points did not outrank goal difference")
	assert_true(LeagueStandings.order(a, _row("Z", 10, 3, 0)), "goals for did not break the tie")


func test_place_assigns_positions_and_breaks_ties_by_club() -> void:
	var placed := LeagueStandings.place([
		_row("B", 3, 1, 0), _row("A", 3, 1, 0), _row("C", 1, 0, 2),
	])
	assert_eq(str(placed[0]["club_id"]), "A", "the club id did not break the dead heat")
	assert_eq(str(placed[1]["club_id"]), "B", "the club id did not break the dead heat")
	assert_eq(str(placed[2]["club_id"]), "C", "the places fell out of order")
	assert_eq(int(placed[0]["position"]), 1, "the first place is wrong")
	assert_eq(int(placed[2]["position"]), 3, "the last place is wrong")


func test_place_reads_the_extra_tiebreak_before_the_club_id() -> void:
	var ranks := {"A": 1.0, "B": 2.0}
	var placed := LeagueStandings.place([
		_row("A", 7, 1, 1), _row("B", 7, 1, 1),
	], func(a: Dictionary, b: Dictionary) -> bool:
		return float(ranks[str(a["club_id"])]) > float(ranks[str(b["club_id"])]))
	assert_eq(str(placed[0]["club_id"]), "B", "the extra tiebreak did not outrank the club id")
	assert_eq(int(placed[0]["position"]), 1, "the extra tiebreak did not set the top place")
