extends GdToolsTest


const CZECH := ["CZ1", "CZ2", "CZC"]


func before_all() -> void:
	MarketWindows.reset()


func test_the_facr_on_pitch_cap_is_five_in_every_czech_competition() -> void:
	for competition_id in CZECH:
		assert_eq(MarketNonEu.matchday_cap(competition_id), 5,
			"%s lost the five non-EU matchday cap" % competition_id)
		assert_true(MarketNonEu.on_pitch(competition_id),
			"%s did not use the on-pitch cap" % competition_id)
		assert_eq(LineupSheetCap.cap_of(competition_id), 5,
			"%s XI cap does not read the market rules" % competition_id)
	assert_eq(MarketNonEu.matchday_cap("PL"), -1, "the Premier League gained the FAČR cap")
	assert_false(MarketNonEu.on_pitch("GSL"), "a Greek club gained an on-pitch cap")
	assert_false(MarketNonEu.on_pitch("PL"), "the Premier League gained an on-pitch cap")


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


func test_czech_fixture_bench_rules_carry_the_on_pitch_cap() -> void:
	for competition_id in CZECH:
		var rules := MatchBenchRules.for_fixture(competition_id, "")
		assert_eq(int(rules.get("on_pitch_non_eu_cap", -1)), 5,
			"%s live substitutions do not read the five-player cap" % competition_id)
		assert_eq(int(rules.get("matchday_non_eu_cap", -1)), -1,
			"%s gained a named-bench sheet cap" % competition_id)
	var greek := MatchBenchRules.for_fixture("GSL", "")
	assert_eq(int(greek.get("matchday_non_eu_cap", -1)), 5,
		"the Greek matchday sheet cap is not five")
	assert_eq(int(greek.get("on_pitch_non_eu_cap", -1)), -1,
		"Greece gained an on-pitch cap")


func test_a_czech_live_sub_keeps_five_non_eu_on_the_pitch() -> void:
	var data := {
		"starters": [
			{"id": "h1", "role": "CB"}, {"id": "h2", "role": "CB"},
			{"id": "h3", "role": "CB"}, {"id": "h4", "role": "CB"},
			{"id": "h5", "role": "CB"}, {"id": "h6", "role": "CB"},
			{"id": "f1", "role": "ST"}, {"id": "f2", "role": "ST"},
			{"id": "f3", "role": "ST"}, {"id": "f4", "role": "ST"},
			{"id": "f5", "role": "ST"},
		],
		"bench": [
			{"id": "bf1", "role": "ST", "ovr": 80},
			{"id": "bh1", "role": "CB", "ovr": 70},
		],
	}
	var bench: Array = [{"id": "bf1"}, {"id": "bh1"}]
	var non_eu := {"f1": true, "f2": true, "f3": true, "f4": true, "f5": true, "bf1": true}
	var rules := {
		"on_pitch_non_eu_cap": 5,
		"on_pitch_non_eu": {"TST": non_eu},
	}
	var keys := ["h1", "h2", "h3", "h4", "h5", "h6", "f1", "f2", "f3", "f4", "f5"]
	var capped := MatchBenchSheet.non_eu_on_pitch_bench("TST", data, bench,
		{"id": "h1"}, rules, keys)
	assert_eq(capped.size(), 1, "the capped bench kept a non-EU body")
	assert_eq(str((capped[0] as Dictionary).get("id", "")), "bh1",
		"the capped bench dropped the home body")
	var swapped := MatchBenchSheet.non_eu_on_pitch_bench("TST", data, bench,
		{"id": "f1"}, rules, keys)
	assert_eq(swapped.size(), 2, "a non-EU-for-non-EU swap lost its bench options")
	var loose := MatchBenchSheet.non_eu_on_pitch_bench("TST", data, bench,
		{"id": "h1"}, {"on_pitch_non_eu_cap": 5, "on_pitch_non_eu": {"TST": {}}}, keys)
	assert_eq(loose.size(), 2, "an empty non-EU map still capped the bench")
	var thin := {"starters": [{"id": "h1", "role": "CB"}], "bench": [{"id": "bf1"}]}
	var thin_non_eu := {"f1": true, "f2": true, "f3": true, "f4": true, "f5": true,
		"bf1": true}
	var relaxed := MatchBenchSheet.non_eu_on_pitch_bench("TST", thin, [{"id": "bf1"}],
		{"id": "h1"}, {"on_pitch_non_eu_cap": 5, "on_pitch_non_eu": {"TST": thin_non_eu}},
		["h1", "f1", "f2", "f3", "f4", "f5"])
	assert_eq(relaxed.size(), 1,
		"the Czech cap did not relax below seven selectable players")


func test_the_czech_named_bench_is_not_capped() -> void:
	var data := {
		"starters": [],
		"bench": [
			{"id": "b1", "ovr": 80}, {"id": "b2", "ovr": 70}, {"id": "b3", "ovr": 60},
		],
	}
	var rules := {
		"named": 9,
		"on_pitch_non_eu_cap": 5,
		"on_pitch_non_eu": {"TST": {"b1": true, "b2": true}},
	}
	var named := MatchBenchSheet.named_bench("TST", data, rules)
	assert_eq((named["named"] as Array).size(), 3, "the Czech named bench was capped")
