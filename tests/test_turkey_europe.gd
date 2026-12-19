extends GdToolsTest


func test_turkey_reads_its_own_league_and_cup() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("TUR", "")), "TSL",
		"the picks do not read the Super Lig")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("TUR", "")), "TSL",
		"the entries do not read the Super Lig")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("TUR", {}) as Dictionary)
		.get("UEL", "")), "TK", "the UEL cup slot is not the Turkiye Kupasi")
	assert_eq(LeagueEuropePicks.cup_of("TUR", "UEL", "PO"), "TK",
		"Turkey does not read its own cup")


func test_the_turkish_cup_winner_fills_the_uel_playoff_slot() -> void:
	var pick := LeagueEuropePicks.draw("TUR", "PO", "base", "cup", ["X", "Y"], {},
		"TSL", "UEL", {"TK": "X"})
	assert_eq(str(pick.get("club", "")), "X", "the cup winner did not fill the slot")
	assert_eq(str(pick.get("kind", "")), "cup", "the slot is not a cup slot")
	assert_eq(str(pick.get("source", "")), "TURKIYE KUPASI WINNER",
		"the source does not name the Turkiye Kupasi")


func test_the_rank_ten_shape_reads_the_cup_and_the_next_league_place() -> void:
	var rounds := {
		"po": {"round": "PO", "slots": 1, "slot_kind": "cup", "source": "base"},
		"q2": {"round": "Q2", "slots": 1, "slot_kind": "place", "source": "base"},
	}
	var picks := LeagueEuropePicks.fill("TUR", "UEL", rounds, ["A", "B", "C", "D"],
		{"TK": "D"}, {"A": true, "B": true})
	assert_eq(picks.size(), 2, "the UEL did not take its cup and league places")
	assert_eq(str((picks[0] as Dictionary).get("club", "")), "D",
		"the cup winner did not take the play-off slot")
	assert_eq(str((picks[1] as Dictionary).get("club", "")), "C",
		"the next league place did not skip the qualified top two")
	assert_eq(str((picks[1] as Dictionary).get("source", "")), "TSL 3RD",
		"the league place does not name the Super Lig finish")


func test_a_qualified_turkish_cup_winner_cascades_to_the_next_league_place() -> void:
	var pick := LeagueEuropePicks.draw("TUR", "PO", "base", "cup", ["X", "Y"], {"X": true},
		"TSL", "UEL", {"TK": "X"})
	assert_eq(str(pick.get("club", "")), "Y", "the cup slot did not cascade down the table")
	assert_eq(str(pick.get("kind", "")), "fallback", "the cascade is not marked as a fallback")
	assert_eq(str(pick.get("source", "")), "CASCADE FALLBACK · TSL 2ND",
		"the cascade source does not name the Super Lig second place")
