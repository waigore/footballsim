extends GdToolsTest


func test_czech_competition_short_labels() -> void:
	assert_eq(str(WikiCompetitions.SHORT.get("CZ1", "")), "CHANCE LIGA",
		"Chance Liga has no encyclopedia short label")
	assert_eq(str(WikiCompetitions.SHORT.get("CZ2", "")), "CHANCE NARODNI LIGA",
		"Chance Národní Liga has no encyclopedia short label")
	assert_eq(str(WikiCompetitions.SHORT.get("CZC", "")), "MOL CUP",
		"the MOL Cup has no encyclopedia short label")


func test_czech_rules_caption_the_lfa_head_to_head_order() -> void:
	var want := ["POINTS", "HEAD-TO-HEAD POINTS", "HEAD-TO-HEAD GOAL DIFFERENCE",
		"HEAD-TO-HEAD GOALS FOR", "GOAL DIFFERENCE", "GOALS FOR", "CLUB NAME"]
	for competition_id in ["CZ1", "CZ2"]:
		var rules := LeagueRulesStore.normalize({"competition_id": competition_id})
		assert_eq(CompetitionProjectionRules.tiebreakers(competition_id, rules), want,
			"%s RULES does not caption the LFA head-to-head order" % competition_id)
	var split := LeagueRulesStore.normalize({"competition_id": "CZ1"})
	assert_eq(int(split.get("split_after", 0)), 30, "Chance Liga lost its split matchday")
	assert_eq(split.get("split_bands", []), [6, 4, 6], "Chance Liga lost its band sizes")
	assert_false(CompetitionProjectionRules.tiebreakers("CZ1", split)
		.has("REGULAR-SEASON FINISH"), "Chance Liga should not claim a regular-season finish")
	assert_false(CompetitionProjectionRules.tiebreakers("CZ1", split).has("FORFEIT LOSSES"),
		"Chance Liga borrowed Turkey's forfeit step")
