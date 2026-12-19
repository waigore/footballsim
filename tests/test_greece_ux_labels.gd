extends GdToolsTest


func test_greek_competition_short_labels() -> void:
	assert_eq(str(WikiCompetitions.SHORT.get("GSL", "")), "SUPER LEAGUE 1",
		"Super League 1 has no encyclopedia short label")
	assert_eq(str(WikiCompetitions.SHORT.get("GSL2", "")), "SUPER LEAGUE 2",
		"Super League 2 has no encyclopedia short label")
	assert_eq(str(WikiCompetitions.SHORT.get("GFC", "")), "GREEK CUP",
		"the Greek Cup has no encyclopedia short label")
	assert_eq(str(WikiCompetitions.SHORT.get("GSC", "")), "GREEK SUPER CUP",
		"the Greek Super Cup has no encyclopedia short label")


func test_greek_rules_keep_their_split_shape_and_tiebreaks() -> void:
	var rules := LeagueRulesStore.normalize({"competition_id": "GSL"})
	assert_eq(int(rules.get("split_after", 0)), 26, "Super League 1 lost its split matchday")
	assert_eq(rules.get("split_bands", []), [4, 4, 6], "Super League 1 lost its band sizes")
	var tiebreaks := CompetitionProjectionRules.tiebreakers("GSL", rules)
	assert_eq(str(tiebreaks[1]), "HEAD-TO-HEAD POINTS", "the Greek H2H caption lost its first step")
	assert_true(tiebreaks.has("REGULAR-SEASON FINISH"), "Super League 1 lost its regular-season finish")
	var second := CompetitionProjectionRules.tiebreakers("GSL2", rules)
	assert_false(second.has("REGULAR-SEASON FINISH"), "Super League 2 should not claim a split finish")
