extends GdToolsTest


const CZECH := ["CZ1", "CZ2", "CZC"]


func before_all() -> void:
	MarketWindows.reset()


func test_the_facr_sheet_cap_is_five_in_every_czech_competition() -> void:
	for competition_id in CZECH:
		assert_eq(MarketNonEu.matchday_cap(competition_id), 5,
			"%s lost the five non-EU matchday cap" % competition_id)
		assert_eq(LineupSheetCap.cap_of(competition_id), 5,
			"%s sheet cap does not read the market rules" % competition_id)
	assert_eq(MarketNonEu.matchday_cap("PL"), -1, "the Premier League gained the FAČR cap")


func test_a_czech_club_maps_to_the_facr() -> void:
	assert_eq(MarketWindows.country_of_club({"competition_id": "CZ1", "country": "CZE"}),
		"CZE", "a Chance Liga club did not map to the FAČR")
	assert_eq(MarketWindows.country_of_club({"competition_id": "CZC", "country": "CZE"}),
		"CZE", "a MOL Cup stub did not map to the FAČR")


func test_eu_and_eea_nationals_are_exempt_in_czechia() -> void:
	for nationality in ["Czechia", "Slovakia", "Poland", "Norway"]:
		assert_false(MarketEligibility.is_non_eu(nationality, "CZE"),
			"%s counted as non-EU in Czechia" % nationality)
	assert_true(MarketEligibility.is_non_eu("Brazil", "CZE"), "Brazil counted as EU in Czechia")


func test_the_czech_sheet_keeps_five_non_eu_and_relaxes_to_seven() -> void:
	var pool: Array = []
	for index in range(8):
		pool.append({"id": "f%d" % index, "nationality": "Brazil", "ovr": 50 + index})
	pool.append({"id": "c0", "nationality": "Czechia", "ovr": 70})
	pool.append({"id": "c1", "nationality": "Slovakia", "ovr": 71})
	for competition_id in CZECH:
		var kept := LineupSheetCap.limited(pool, competition_id, "CZE")
		assert_eq(kept.size(), 7, "%s sheet is not two EU plus five non-EU" % competition_id)
	var thin: Array = []
	for index in range(8):
		thin.append({"id": "n%d" % index, "nationality": "Brazil", "ovr": index})
	assert_eq(LineupSheetCap.limited(thin, "CZ2", "CZE").size(), MatchFloor.MIN_PLAYERS,
		"the Czech sheet did not relax to the seven-player floor")


func test_the_sheet_predicate_flags_a_sixth_non_eu_czech_starter() -> void:
	var pool: Array = []
	for index in range(6):
		pool.append({"id": "f%d" % index, "nationality": "Brazil"})
	for index in range(5):
		pool.append({"id": "h%d" % index, "nationality": "Czechia"})
	var xi := pool.duplicate()
	assert_eq(LineupSheetCap.sheet_breaches("CZ1", "CZE", xi, pool, {}).size(), 1,
		"six non-EU starters passed the FAČR sheet")
	assert_eq(LineupSheetCap.sheet_breaches("CZC", "CZE", xi.slice(1), pool, {}).size(), 0,
		"five non-EU starters tripped the FAČR sheet")
	var blocked := {"h0": true, "h1": true, "h2": true, "h3": true}
	assert_eq(LineupSheetCap.sheet_breaches("CZ2", "CZE", xi.slice(0, 7), pool, blocked).size(),
		0, "the FAČR sheet did not relax to reach seven fit players")


func test_czech_fixture_bench_rules_carry_the_cap() -> void:
	for competition_id in CZECH:
		var rules := MatchBenchRules.for_fixture(competition_id, "")
		assert_eq(int(rules.get("matchday_non_eu_cap", -1)), 5,
			"%s live substitutions do not read the five-player cap" % competition_id)
