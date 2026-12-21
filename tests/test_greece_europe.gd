extends GdToolsTest


func test_greece_reads_the_super_league_and_the_greek_cup() -> void:
	assert_eq(str(LeagueEuropePicks.ASSOCIATION_LEAGUE.get("GRE", "")), "GSL",
		"the picks do not read the Super League")
	assert_eq(str(LeagueEuropeEntries.ASSOCIATION_LEAGUE.get("GRE", "")), "GSL",
		"the entries do not read the Super League")
	assert_eq(str((LeagueEuropePicks.CUP_BY_ASSOCIATION.get("GRE", {}) as Dictionary)
		.get("UEL", "")), "GFC", "the UEL cup slot is not the Greek Cup")
	assert_eq(LeagueEuropePicks.cup_of("GRE", "UEL", "PO"), "GFC",
		"Greece does not read its own cup")


func test_a_cup_winner_outside_the_top_four_keeps_the_uel_slot() -> void:
	var places := ["A", "B", "C", "D", "E", "F"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {"GFC": "F"}, taken)
	assert_eq(str(uel[0].get("club", "")), "F", "the cup winner did not keep the UEL slot")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER",
		"the source does not name the Greek Cup")
	assert_eq(str(uel[0].get("kind", "")), "cup", "the slot is not a cup slot")
	assert_eq(str(uel[1].get("club", "")), "C", "third place did not take the UEL league slot")
	var uecl := _uecl(places, taken)
	assert_eq(str(uecl[0].get("club", "")), "D",
		"fourth place did not take the conference slot")


func test_a_top_four_cup_winner_sends_fifth_to_the_conference() -> void:
	var places := ["A", "B", "C", "D", "E"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {"GFC": "A"}, taken)
	assert_eq(str(uel[0].get("club", "")), "C", "the cup slot did not cascade to third")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER IN · GSL 3RD",
		"the cascade source does not name third")
	assert_eq(str(uel[1].get("club", "")), "D", "fourth place did not take the UEL league slot")
	var uecl := _uecl(places, taken)
	assert_eq(str(uecl[0].get("club", "")), "E",
		"fifth place did not take the conference slot")


func test_a_runner_up_cup_winner_passes_the_play_off_to_third() -> void:
	var places := ["A", "B", "C", "D", "E"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {"GFC": "B"}, taken)
	assert_eq(str(uel[0].get("club", "")), "C", "the cup slot did not cascade to third")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER IN · GSL 3RD",
		"the cascade source does not name third")
	assert_eq(str(uel[1].get("club", "")), "D", "fourth place did not take the UEL league slot")
	var uecl := _uecl(places, taken)
	assert_eq(str(uecl[0].get("club", "")), "E",
		"fifth place did not take the conference slot")


func test_a_runner_up_cup_winner_keeps_the_slot_with_one_champions_league_place() -> void:
	var places := ["A", "B", "C", "D", "E"]
	var taken := {"A": true}
	var uel := _fill("UEL", places, {"GFC": "B"}, taken)
	assert_eq(str(uel[0].get("club", "")), "B", "second place lost the cup slot")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER",
		"the source does not name the Greek Cup")
	assert_eq(str(uel[1].get("club", "")), "C", "third place did not take the UEL league slot")


func test_a_third_place_cup_winner_keeps_the_uel_slot() -> void:
	var places := ["A", "B", "C", "D", "E", "F"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {"GFC": "C"}, taken)
	assert_eq(str(uel[0].get("club", "")), "C", "third place lost the UEL cup slot")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER",
		"the source does not name the Greek Cup")
	assert_eq(str(uel[1].get("club", "")), "D",
		"fourth place did not take the UEL league slot after third kept the cup")


func test_a_lower_tier_cup_winner_keeps_the_uel_slot() -> void:
	var places := ["A", "B", "C", "D", "E", "F"]
	var taken := {"A": true, "B": true}
	var slot := GreekEurope.cup_slot(places, "GSL2-WINNER", taken)
	assert_eq(str(slot.get("club", "")), "GSL2-WINNER",
		"a lower-tier cup winner was denied the UEL play-off slot")
	assert_eq(str(slot.get("source", "")), "GREEK CUP WINNER",
		"the lower-tier winner lost the Greek Cup source")


func test_the_fourth_place_cup_winner_leaves_fifth_for_the_conference() -> void:
	var places := ["A", "B", "C", "D", "E"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {"GFC": "D"}, taken)
	assert_eq(str(uel[0].get("club", "")), "D", "fourth did not keep the cup slot")
	assert_eq(str(uel[1].get("club", "")), "C", "third place did not keep the league slot")
	var uecl := _uecl(places, taken)
	assert_eq(str(uecl[0].get("club", "")), "E", "fifth did not fill the conference slot")


func test_a_missing_cup_winner_still_reads_the_league_table() -> void:
	var places := ["A", "B", "C", "D", "E"]
	var taken := {"A": true, "B": true}
	var uel := _fill("UEL", places, {}, taken)
	assert_eq(str(uel[0].get("club", "")), "C", "an empty cup did not fall through to third")
	assert_eq(str(uel[0].get("source", "")), "GREEK CUP WINNER IN · GSL 3RD",
		"the empty-cup cascade source does not name third")
	assert_eq(str(uel[1].get("club", "")), "D", "fourth place was skipped")


func test_the_cascade_skips_taken_and_blank_places() -> void:
	var places := ["A", "B", "C", "", "E", "F"]
	var taken := {"A": true, "B": true, "C": true, "E": true}
	var slot := GreekEurope.cup_slot(places, "A", taken)
	assert_eq(str(slot.get("club", "")), "F", "the cascade did not skip blanks and taken clubs")
	assert_eq(str(slot.get("source", "")), "GREEK CUP WINNER IN · GSL 6TH",
		"the cascade source does not name sixth")
	assert_eq(GreekEurope._ordinal(1), "1ST", "first place lost its label")
	assert_eq(GreekEurope._ordinal(2), "2ND", "second place lost its label")
	assert_eq(GreekEurope._ordinal(3), "3RD", "third place lost its label")
	assert_eq(GreekEurope._ordinal(4), "4TH", "fourth place lost its label")
	assert_true(GreekEurope.cup_slot(["A", "B", "C"], "A", {"A": true, "B": true, "C": true})
		.is_empty(), "a fully taken table still yielded a cup club")


func _fill(competition_id: String, places: Array, cups: Dictionary, taken: Dictionary) -> Array:
	var rounds := {
		"po": {"round": "PO", "slots": 1, "slot_kind": "cup", "source": "base"},
		"q2": {"round": "Q2", "slots": 1, "slot_kind": "place", "source": "base"},
	}
	return LeagueEuropePicks.fill("GRE", competition_id, rounds, places, cups, taken)


func _uecl(places: Array, taken: Dictionary) -> Array:
	var rounds := {
		"q": {"round": "Q2MP", "slots": 1, "slot_kind": "place", "source": "base"},
	}
	return LeagueEuropePicks.fill("GRE", "UECL", rounds, places, {}, taken)
