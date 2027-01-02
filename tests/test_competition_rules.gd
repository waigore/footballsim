extends GdToolsTest


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_competition_rules")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_kinds_split_leagues_cups_and_continental_cups() -> void:
	assert_eq(CompetitionRules.kind("PL"), "league", "the league kind moved")
	assert_false(CompetitionRules.is_cup("PL"), "a league read as a cup")
	assert_false(CompetitionRules.is_continental("PL"), "a league read as continental")
	assert_eq(CompetitionRules.kind("FAC"), "cup", "the cup kind moved")
	assert_true(CompetitionRules.is_cup("FAC"), "a cup read as a league")
	assert_true(CompetitionRules.is_continental("UCL"), "a continental cup lost its kind")
	assert_false(CompetitionRules.is_cup("UCL"), "a continental cup read as domestic")
	assert_true(CompetitionRules.is_cup_fixture({"competition_id": "FAC", "stage": "R1"}),
		"a drawn cup fixture lost its stage")
	assert_false(CompetitionRules.is_cup_fixture({"competition_id": "FAC", "stage": ""}),
		"a stageless fixture counted as a cup tie")
	assert_false(CompetitionRules.is_cup_fixture({"competition_id": "PL", "stage": "1"}),
		"a league fixture counted as a cup tie")


func test_rounds_walk_the_rule_sheet_in_order() -> void:
	var rounds := CompetitionRules.rounds("UCL")
	assert_gte(rounds.size(), 2, "the continental rule sheet lost its rounds")
	var first := str((rounds[0] as Dictionary).get("id", ""))
	var second := str((rounds[1] as Dictionary).get("id", ""))
	var last := str((rounds[rounds.size() - 1] as Dictionary).get("id", ""))
	assert_eq(CompetitionRules.round_index("UCL", first), 0, "the first round lost its index")
	assert_eq(str(CompetitionRules.round_rule("UCL", first).get("id", "")), first,
		"the first round rule did not match its id")
	assert_eq(CompetitionRules.next_round("UCL", first), second, "the next round moved")
	assert_eq(CompetitionRules.next_round("UCL", last), "", "the final round has a next round")
	assert_eq(CompetitionRules.round_index("UCL", "NOPE"), -1, "a missing round got an index")
	assert_true(CompetitionRules.round_rule("UCL", "NOPE").is_empty(),
		"a missing round invented a rule")
	assert_true(CompetitionRules.rounds("NOPE").is_empty(), "an unknown competition has rounds")


func test_league_phase_reads_come_from_the_sheet() -> void:
	var phase := CompetitionRules.league_phase("UCL")
	assert_false(phase.is_empty(), "the continental league phase lost its rule block")
	assert_eq(CompetitionRules.league_clubs("UCL"), int(phase.get("clubs", 36)),
		"the league-phase club count moved")
	assert_eq(CompetitionRules.league_matches("UCL"), int(phase.get("matches", 8)),
		"the league-phase match count moved")
	assert_eq(CompetitionRules.pots("UCL"), int(phase.get("pots", 4)),
		"the league-phase pot count moved")
	assert_eq(CompetitionRules.league_clubs("NOPE"), 36, "the default club count moved")
	assert_eq(CompetitionRules.league_matches("NOPE"), 8, "the default match count moved")
	assert_eq(CompetitionRules.pots("NOPE"), 4, "the default pot count moved")
	assert_true(CompetitionRules.league_phase("NOPE").is_empty(),
		"an unknown competition has a league phase")
	var drops: Variant = CompetitionRules.rules("UCL").get("drops", {})
	if drops is Dictionary and not (drops as Dictionary).is_empty():
		var round_id := str((drops as Dictionary).keys()[0])
		assert_eq(CompetitionRules.drops("UCL", round_id),
			(drops as Dictionary).get(round_id, []), "a drop list moved")
	assert_true(CompetitionRules.drops("UCL", "NOPE").is_empty(), "a missing round drops clubs")
	assert_true(CompetitionRules.drops("NOPE", "NOPE").is_empty(), "an unknown cup drops clubs")


func test_countries_badges_and_tiers_keep_their_defaults() -> void:
	var countries := CompetitionRules.countries()
	assert_true(countries.has("England"), "England lost its cup eligibility")
	assert_true(countries.has("France"), "France lost its cup eligibility")
	assert_false(CompetitionRules.rules("PL").is_empty(), "the league rule sheet lost its rules")
	assert_eq(CompetitionRules.badge("LP"), "LEAGUE PHASE", "the league-phase badge moved")
	assert_eq(CompetitionRules.badge("R16"), "R16", "the R16 badge moved")
	assert_eq(CompetitionRules.badge("NOPE"), "NOPE", "an unknown round lost its raw id")
	assert_eq(CompetitionRules.tier("UCL"), str(CompetitionRules.rules("UCL").get("tier", "")),
		"the rule-sheet tier moved")
	assert_eq(CompetitionRules.tier("NOPE"), "", "an unknown competition has a tier")
	assert_eq(CompetitionRules.kind("NOPE"), "league", "an unknown competition defaulted wrong")
	assert_eq(CompetitionRules.league_phase("NOPE"), {}, "an unknown phase returned data")


func test_knockout_positions_clear_league_and_group_matchdays() -> void:
	assert_true(CompetitionRules.knockout_position("ACLE", "R16") > 8,
		"ACLE R16 reused a league-stage matchday number")
	assert_true(CompetitionRules.knockout_position("ACL2", "R16") > 6,
		"ACL2 R16 reused a group-stage matchday number")
	assert_true(CompetitionRules.knockout_position("UEL", "KOPO") > 8,
		"UEL knockout play-off reused a league-phase matchday number")
	assert_true(CompetitionRules.knockout_position("LIB", "R16") > 6,
		"Libertadores R16 reused a group-stage matchday number")
	assert_eq(CompetitionRules.knockout_position("ACLE", "PS"), 1,
		"an ACLE preliminary tie lost its round position")
	assert_eq(CompetitionRules.knockout_position("REC", "F"), 1,
		"the Recopa final lost its round position")
	assert_eq(CompetitionRules.knockout_position("ACLE", "NOPE"), 1,
		"an unknown round did not fall back to the first position")
