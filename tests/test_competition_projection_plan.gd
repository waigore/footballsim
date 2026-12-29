extends GdToolsTest


func _row(club: String, position: int, group: String = "",
		extra: Dictionary = {}) -> Dictionary:
	var row := {"club_id": club, "position": position, "points": 0, "group": group}
	for key in extra:
		row[key] = extra[key]
	return row


func _points(club: String, position: int, points: int) -> Dictionary:
	return {"club_id": club, "position": position, "points": points}


func test_plan_promotes_automatic_then_playoff_over_non_filials() -> void:
	var rows := [
		_row("A", 1),
		_row("B", 2, "", {"filial": true}),
		_row("C", 3, "", {"club_reserve_of": "B"}),
		_row("D", 4),
		_row("E", 5),
		_row("F", 6),
	]
	var plan := CompetitionProjectionPlan.build(
		{"promotion_places": 2, "promotion_playoff_places": 2}, rows)
	assert_eq(plan["automatic"], ["A", "D"], "a filial took an automatic place")
	assert_eq(plan["playoff"], ["E", "F"], "the play-off field did not skip filials")
	assert_eq(int(plan["window"]), 4, "the promotion window changed")
	assert_eq(plan["last_by_group"], {"": 6}, "last_by_group lost the deepest row")


func test_plan_closes_the_playoffs_when_the_gap_is_wide() -> void:
	var rules := {"promotion_places": 1, "promotion_playoff_places": 2,
		"promotion_skip_gap": 5}
	var wide := [_points("A", 1, 60), _points("B", 2, 50), _points("C", 3, 40)]
	var closed := CompetitionProjectionPlan.build(rules, wide)
	assert_eq(closed["automatic"], ["A"], "a wide gap still promoted")
	assert_eq(closed["playoff"], [], "a wide gap still opened the play-offs")
	assert_eq(int(closed["window"]), 3, "the window lost its configured size")
	assert_eq(closed["last_by_group"], {"": 1}, "a closed play-off extended last_by_group")
	var close := [_points("A", 1, 60), _points("B", 2, 57), _points("C", 3, 56)]
	var opened := CompetitionProjectionPlan.build(rules, close)
	assert_eq(opened["playoff"], ["B", "C"], "a narrow gap closed the play-offs")
	assert_eq(opened["last_by_group"], {"": 3}, "an open play-off missed its last row")
	var short := CompetitionProjectionPlan.build(rules,
		[_points("A", 1, 60), _points("B", 2, 30)])
	assert_eq(short["playoff"], ["B"], "a short table closed the play-offs")


func test_grouped_plan_allocates_places_per_group_in_order() -> void:
	var rows := [
		_row("A1", 1, "A"),
		_row("A2", 2, "A"),
		_row("A3", 3, "A"),
		_row("B1", 1, "B"),
		_row("B2", 2, "B"),
		_row("B3", 3, "B"),
	]
	var plan := CompetitionProjectionPlan.build(
		{"groups": 2, "promotion_places": 1, "promotion_playoff_places": 1},
		rows, "LL3")
	assert_eq(plan["automatic"], ["A1", "B1"], "the groups lost an automatic place")
	assert_eq(plan["playoff"], ["A2", "B2"], "the groups lost a play-off place")
	assert_eq(plan["last_by_group"], {"A": 2, "B": 2}, "the group last rows drifted")
	assert_eq(int(plan["window"]), 2, "the grouped window drifted")


func test_grouped_plan_skips_filials_inside_their_group() -> void:
	var rows := [
		_row("A1", 1, "A"),
		_row("A2", 2, "A", {"filial": true}),
		_row("A3", 3, "A"),
		_row("B1", 1, "B"),
	]
	var plan := CompetitionProjectionPlan.build(
		{"groups": 2, "promotion_places": 1, "promotion_playoff_places": 1},
		rows, "LL3")
	assert_eq(plan["automatic"], ["A1", "B1"],
		"a grouped filial took an automatic place")
	assert_eq(plan["playoff"], ["A3"], "the grouped play-off did not pass the filial")
	assert_eq(plan["last_by_group"], {"A": 3, "B": 1}, "the group last rows drifted")


func test_is_filial_reads_the_flag_or_the_reserve_parent() -> void:
	assert_true(CompetitionProjectionPlan.is_filial({"filial": true}),
		"the filial flag was lost")
	assert_true(CompetitionProjectionPlan.is_filial({"club_reserve_of": "SEN"}),
		"the reserve parent was ignored")
	assert_false(CompetitionProjectionPlan.is_filial(
		{"filial": false, "club_reserve_of": ""}), "a senior club read as a filial")
	assert_false(CompetitionProjectionPlan.is_filial({}), "an empty row read as a filial")


func test_domestic_outcomes_band_the_plan_it_reads() -> void:
	var rows := [
		_row("A1", 1, "A"),
		_row("A2", 2, "A"),
		_row("A3", 3, "A"),
		_row("B1", 1, "B"),
		_row("B2", 2, "B"),
		_row("B3", 3, "B"),
	]
	var rules := {"groups": 2, "clubs": 3, "promotion_places": 1,
		"promotion_playoff_places": 1, "relegation_places": 1}
	var out := CompetitionProjectionDomestic.outcomes(null, "LL3", rules, rows)
	assert_eq(str((out[0] as Dictionary)["band"]), "promotion",
		"first in group A did not promote")
	assert_eq(str((out[1] as Dictionary)["band"]), "playoff",
		"second in group A lost its play-off band")
	assert_eq(str((out[2] as Dictionary)["band"]), "relegation",
		"the bottom of group A was not relegated")
	assert_eq(str((out[3] as Dictionary)["band"]), "promotion",
		"first in group B did not promote")
	assert_eq(str((out[5] as Dictionary)["band"]), "relegation",
		"the bottom of group B was not relegated")
