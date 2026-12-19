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
