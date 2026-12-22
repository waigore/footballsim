extends GdToolsTest


func before_all() -> void:
	MarketWindows.reset()


func test_greek_caps_read_the_registration_rules() -> void:
	assert_eq(MarketEligibility.non_eu_cap("GRE", "GSL"), 8, "the Super League cap is not 8")
	assert_eq(MarketEligibility.non_eu_cap("GRE", "GSL2"), 5, "the second division cap is not 5")
	assert_eq(MarketNonEu.senior_cap("GSL"), 5, "the senior non-EU cap is not 5")
	assert_eq(MarketNonEu.senior_cap("GSL2"), -1, "the second division gained a senior cap")
	assert_eq(MarketNonEu.matchday_cap("GSL"), 5, "the Super League sheet cap is not 5")
	assert_eq(MarketNonEu.matchday_cap("GSL2"), 5, "the second division sheet cap is not 5")
	assert_eq(MarketNonEu.matchday_cap("GFC"), 5, "the Greek Cup sheet cap is not 5")
	assert_eq(MarketNonEu.matchday_cap("GSC"), 5, "the Super Cup sheet cap is not 5")
	assert_eq(MarketNonEu.matchday_cap("PL"), -1, "the Premier League gained a sheet cap")
	assert_eq(MarketDealCopy.reason("senior_non_eu_cap"), "OVER THE SENIOR NON-EU CAP",
		"the senior cap has no words")


func test_eu_players_are_exempt_and_u23_non_eu_are_not_senior() -> void:
	assert_false(MarketEligibility.is_non_eu("FRA", "GRE"), "a French player counts as non-EU")
	assert_false(MarketEligibility.is_non_eu("GRE", "GRE"), "a Greek player counts as non-EU")
	assert_true(MarketEligibility.is_non_eu("BRA", "GRE"), "a Brazilian player is exempt")
	assert_eq(MarketNonEu.season_year("2026-08-22"), 2026, "August is not the 2026 season")
	assert_eq(MarketNonEu.season_year("2027-01-15"), 2026, "January left the 2026 season")
	assert_true(MarketNonEu.is_senior({"date_of_birth": "2002-12-31"}, 2026),
		"a player born in 2002 is not senior")
	assert_false(MarketNonEu.is_senior({"date_of_birth": "2003-01-01"}, 2026),
		"a player born on the cutoff is senior")
	assert_true(MarketNonEu.is_senior({"age": 23}, 2026), "age 23 without a birthday is not senior")
	assert_false(MarketNonEu.is_senior({"age": 22}, 2026), "age 22 without a birthday is senior")
	var players: Array = [
		{"nationality": "BRA", "date_of_birth": "2002-12-31", "age": 23},
		{"nationality": "ARG", "date_of_birth": "2003-01-01", "age": 22},
		{"nationality": "GRE", "date_of_birth": "1990-05-01", "age": 36},
		{"nationality": "FRA", "date_of_birth": "1995-01-01", "age": 31},
	]
	var counts := MarketEligibility.tally(players, "AEK", "GSL", "GRE")
	assert_eq(int(counts["non_eu"]), 2, "EU players entered the non-EU count")
	assert_eq(int(counts["senior_non_eu"]), 1, "an under-23 non-EU player counted as senior")


func test_greece_enforces_non_eu_caps_without_the_homegrown_floor() -> void:
	var counts := {"slots": 18, "homegrown": 0, "non_eu": 8, "senior_non_eu": 5}
	var held: Array = MarketEligibility.bands("GSL", "GRE", counts)
	assert_false(held.has("homegrown_min"), "Greece required homegrown players")
	assert_false(held.has("non_eu_cap"), "eight non-EU players breached a cap of eight")
	assert_false(held.has("senior_non_eu_cap"), "five senior non-EU players breached a cap of five")
	counts["non_eu"] = 9
	counts["senior_non_eu"] = 6
	var over: Array = MarketEligibility.breaches("GSL", "GRE", counts)
	assert_in("non_eu_cap", over, "a ninth non-EU player was registered")
	assert_in("senior_non_eu_cap", over, "a sixth senior non-EU player was registered")
	assert_false(over.has("homegrown_min"), "the breach path required homegrown players")
	var incoming := {"nationality": "BRA", "date_of_birth": "1990-01-01", "club_id": "AEK"}
	var admitted: Array = MarketEligibility.admits("GSL", "GRE",
		{"slots": 10, "homegrown": 0, "non_eu": 8, "senior_non_eu": 5}, incoming)
	assert_in("non_eu_cap", admitted, "the ninth non-EU signing was admitted")
	assert_in("senior_non_eu_cap", admitted, "the sixth senior signing was admitted")




func test_the_matchday_sheet_keeps_five_non_eu_and_relaxes_to_seven() -> void:
	var pool: Array = []
	for index in range(8):
		pool.append({"id": "f%d" % index, "nationality": "BRA", "ovr": 50 + index})
	pool.append({"id": "e0", "nationality": "GRE", "ovr": 70})
	pool.append({"id": "e1", "nationality": "FRA", "ovr": 71})
	var kept := LineupSheetCap.limited(pool, "GSL", "GRE")
	assert_eq(kept.size(), 7, "two EU players plus five non-EU is not the sheet")
	var foreign := 0
	var best := false
	for player in kept:
		if str(player.get("nationality", "")) == "BRA":
			foreign += 1
			if str(player.get("id", "")) == "f7":
				best = true
	assert_eq(foreign, 5, "the sheet did not keep five non-EU players")
	assert_true(best, "the sheet dropped the strongest non-EU player")
	var thin: Array = []
	for index in range(8):
		thin.append({"id": "n%d" % index, "nationality": "BRA", "ovr": index})
	var relaxed := LineupSheetCap.limited(thin, "GFC", "GRE")
	assert_eq(relaxed.size(), MatchFloor.MIN_PLAYERS,
		"the sheet did not relax to the seven-player floor")
	assert_eq(LineupSheetCap.limited(thin, "PL", "ENG").size(), 8,
		"an uncapped league trimmed the sheet")


func test_the_matchday_sheet_predicate_flags_a_sixth_non_eu_starter() -> void:
	assert_in("C-LINEUP-13", LineupConstraints.checked_ids(),
		"the Greek matchday predicate is not in the lineup oracle")
	var pool: Array = []
	for index in range(6):
		pool.append({"id": "f%d" % index, "nationality": "BRA"})
	for index in range(5):
		pool.append({"id": "h%d" % index, "nationality": "GRE"})
	var xi := pool.duplicate()
	assert_eq(LineupSheetCap.sheet_breaches("GSL", "GRE", xi, pool, {}).size(), 1,
		"six non-EU starters passed the five-player sheet")
	assert_eq(LineupSheetCap.sheet_breaches("GSL", "GRE", xi.slice(1), pool, {}).size(), 0,
		"five non-EU starters tripped the sheet")
	assert_eq(LineupSheetCap.sheet_breaches("PL", "ENG", xi, pool, {}).size(), 0,
		"an uncapped league tripped the sheet")
	assert_eq(LineupSheetCap.sheet_breaches("GSL", "TUR", xi, pool, {}).size(), 0,
		"a Turkish club read the Greek sheet instead of its own law")
	var blocked := {"h0": true, "h1": true, "h2": true, "h3": true}
	assert_eq(LineupSheetCap.sheet_breaches("GSL", "GRE", xi.slice(0, 7), pool, blocked).size(), 0,
		"the sheet did not relax to reach seven fit players")
	assert_eq(LineupSheetCap.sheet_breaches("GSL", "GRE", xi.slice(0, 7), pool, {}).size(), 1,
		"the sheet relaxed while enough home players were fit")


func test_a_greek_club_country_maps_without_a_tier() -> void:
	assert_eq(MarketWindows.country_of_club({"competition_id": "GSL", "country": "Greece"}),
		"GRE", "a Greek club did not map to the EPO")
	assert_eq(MarketWindows.country_of_club({"competition_id": "XX", "country": "ZZ"}), "",
		"an unknown country mapped to an association")
