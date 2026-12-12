extends GdToolsTest


func test_scotland_reads_its_own_league_and_cup() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("SCO", "")), "SPL",
		"the picks do not read the Premiership")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("SCO", "")), "SPL",
		"the entries do not read the Premiership")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("SCO", {}) as Dictionary)
		.get("UEL", "")), "SCUP", "the UEL cup slot is not the Scottish Cup")
	assert_eq(LeagueEuropePicks.cup_of("SCO", "UEL", "Q3MP"), "SCUP",
		"Scotland does not read its own cup")


func test_the_scottish_cup_winner_fills_the_uel_slot() -> void:
	var pick := LeagueEuropePicks.draw("SCO", "Q3MP", "base", "cup", ["X", "Y"], {},
		"SPL", "UEL", {"SCUP": "X"})
	assert_eq(str(pick.get("club", "")), "X", "the cup winner did not fill the slot")
	assert_eq(str(pick.get("kind", "")), "cup", "the slot is not a cup slot")
	assert_eq(str(pick.get("source", "")), "SCOTTISH CUP WINNER",
		"the source does not name the Scottish Cup")
