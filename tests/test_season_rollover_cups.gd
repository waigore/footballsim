extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_cups_440"),
	TestScratch.dir("cache_season_rollover_cups_440"))


func before_all() -> void:
	FX.setup(false)
	FX.finished("Warm Cup", true)
	FX.finished("Warm Shield", true, ["PL"], true)


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false):
	return FX.finished(name, cups, comps, uefa)


func _sorted(values: Array) -> Array:
	return TestRolloverFixtures.sorted_copy(values)


func _pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
	TestRolloverFixtures.pin_cup_final(competition_id, winner, loser)


func _finish_places(season) -> Array:
	return TestRolloverFixtures.finish_places(season)


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func _stub_ids(cup_id: String) -> Array:
	return TestRolloverFixtures.stub_ids(cup_id)


func test_season_two_pairs_the_shield_from_last_season() -> void:
	var season = _finished("Shield Pair", true, ["PL"], true)
	var places := _finish_places(season)
	var champion := str(places[0])
	var cup_winner := str(places[4])
	_pin_cup_final("FAC", cup_winner, str(places[5]))
	var stubs := _stub_ids("FAC")
	assert_gte(stubs.size(), 8, "the seed has no FA Cup stubs")
	var before := _cup_members("FAC", "R1")
	for stub in stubs:
		assert_true(before.has(stub), "season one lost stub %s" % stub)
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the shield rollover refused a finished season")
	assert_eq(_sorted(_cup_members("CS", "F")), _sorted([champion, cup_winner]),
		"the Community Shield is not last season's champion and cup winner")
	var reading := LeagueCupPools.reading(season.save, "CS")
	assert_eq(str((reading[champion] as Dictionary).get("source", "")), "PL 1ST",
		"the shield reading does not name the champion")
	assert_eq(str((reading[cup_winner] as Dictionary).get("source", "")), "FAC WINNER",
		"the shield reading does not name the cup winner")
	var after := _cup_members("FAC", "R1")
	for stub in stubs:
		assert_true(after.has(stub), "a followed stub left the FA Cup pool")
	assert_eq(_sorted(stubs), _sorted(_stub_ids("FAC")), "a stub id was reminted")


func test_the_cups_are_redrawn_for_the_new_season() -> void:
	var season = _finished("Cup Rollover", true)
	assert_true(LeagueCup.has_round("FAC", "R1"), "the first season drew no FA Cup")
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the cup rollover refused a finished season")
	assert_true(LeagueCup.has_round("FAC", "R1"), "season two drew no FA Cup")
	var round := PLDatabase.row(
		"SELECT * FROM cup_round WHERE competition_id = 'FAC' AND round_id = 'R1';")
	assert_eq(int(round.get("season_index", -1)), 1, "the new cup round is not season two's")
	var tie := PLDatabase.row("SELECT * FROM cup_tie WHERE competition_id = 'FAC';")
	assert_eq(int(tie.get("season_index", -1)), 1, "the new cup tie is not season two's")
	var fixture := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'FAC' AND stage = 'R1' "
		+ "ORDER BY id LIMIT 1;")
	assert_true(str(fixture.get("kickoff", "")).begins_with("2027-"),
		"the new FA Cup round is still on season one's date")
	assert_eq(int(fixture.get("season_index", -1)), 1, "the new cup fixture is not season two's")


func test_the_cup_readings_name_the_pinned_finalists() -> void:
	var season = _finished("Cup Readings", true)
	var places := _finish_places(season)
	var winner := str(places[3])
	var runner := str(places[4])
	_pin_cup_final("FAC", winner, runner)
	var winners := SeasonRolloverCups.winners()
	var runners := SeasonRolloverCups.runners()
	assert_eq(str(winners.get("FAC", "")), winner, "the cup winner reading lost the final")
	assert_eq(str(runners.get("FAC", "")), runner, "the cup runner-up reading lost the final")


func test_the_domestic_pool_helper_rebuilds_the_country_pools() -> void:
	var season = _finished("Cup Pool Helper", true)
	var places := _finish_places(season)
	var winner := str(places[4])
	var runner := str(places[5])
	_pin_cup_final("FAC", winner, runner)
	SeasonArchive.write(season, 0)
	var pools: Variant = SeasonRolloverCups.rebuild_pools(season, "", 0,
		{"FAC": winner}, {"FAC": runner})
	assert_true(pools is Dictionary, "the domestic pool helper did not return the pool report")
	assert_true(bool((pools as Dictionary).get("ok", false)), "the domestic pool helper failed")
	assert_eq(_sorted(_cup_members("CS", "F")), _sorted([str(places[0]), winner]),
		"the shield pool missed last season's champion and cup winner")


func test_rebuild_pools_scopes_europe_and_south_america() -> void:
	var season = _finished("Scoped Pools", true, ["PL"], true)
	var places := _finish_places(season)
	var winner := str(places[4])
	var runner := str(places[5])
	_pin_cup_final("FAC", winner, runner)
	SeasonArchive.write(season, 0)
	var europe: Variant = SeasonRolloverCups.rebuild_pools(season, "europe",
		0, {"FAC": winner}, {"FAC": runner})
	assert_true(europe is int, "the Europe pool rebuild did not report a count")
	var south: Variant = SeasonRolloverCups.rebuild_pools(season,
		"south_america", 0, {"FAC": winner}, {"FAC": runner})
	assert_true(south is int, "the South America pool rebuild did not report a count")
	for cycle in ["australia", "korea", "norway"]:
		var other: Variant = SeasonRolloverCups.rebuild_pools(season, str(cycle), 0,
			{"FAC": winner}, {"FAC": runner})
		assert_true(other is int, "the %s pool rebuild did not report a count" % str(cycle))


func test_the_rule_shifter_tolerates_missing_and_malformed_rules() -> void:
	SeasonRolloverCups._shift_rules("NO-SUCH-CUP", "2027-28")
	assert_eq(SeasonRolloverCups._add_year("bogus"), "bogus",
		"a malformed date was rewritten")
	assert_eq(SeasonRolloverCups._add_year("2024-02-29"), "2025-02-28",
		"a leap day was not clamped")
	assert_eq(SeasonRolloverCups._add_year("2027-02-28"), "2028-02-28",
		"a leap year February date drifted")
	assert_eq(SeasonRolloverCups._add_year("2027-04-30"), "2028-04-30",
		"an April date was not clamped")
	var season = _finished("Malformed Rules", true)
	var stored := PLDatabase.row("SELECT rules FROM competition WHERE id = 'FAC';")
	var rules: Dictionary = JSON.parse_string(str(stored.get("rules", "{}")))
	(rules["rounds"] as Array).append("junk")
	rules["season_start"] = "bogus"
	rules["season_end"] = "2025-02-29"
	PLDatabase.execute("UPDATE competition SET rules = ? WHERE id = ?;",
		[JSON.stringify(rules), "FAC"])
	PLDatabase.invalidate_caches()
	SeasonRolloverCups._shift_rules("FAC", "2027-28")
	var updated := PLDatabase.row("SELECT season_label, rules FROM competition WHERE id = 'FAC';")
	assert_eq(str(updated.get("season_label", "")), "2027-28",
		"the shifter kept a stale label")
	var shifted: Dictionary = JSON.parse_string(str(updated.get("rules", "{}")))
	assert_eq(str(shifted.get("season_start", "")), "bogus",
		"a malformed season start was rewritten")
	assert_eq(str(shifted.get("season_end", "")), "2026-02-28",
		"a leap-day season end was not clamped")


func test_the_rollover_archives_cup_honours() -> void:
	var season = _finished("Cup Honours", true)
	var places := _finish_places(season)
	var winner := str(places[4])
	var runner := str(places[5])
	_pin_cup_final("FAC", winner, runner)
	assert_true(LeagueCupState.honours_history("FAC").is_empty(),
		"a fresh save already carries cup honours")
	assert_eq(SeasonRolloverCups.record_honours(0, {}, {}, ["FAC"]), 0,
		"an empty winner list recorded an honour")
	assert_eq(SeasonRolloverCups.record_honours(0, {"": ""}, {"": ""}, [""]), 0,
		"a blank cup key recorded an honour")
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the honours rollover refused a finished season")
	var history := LeagueCupState.honours_history("FAC")
	assert_eq(history.size(), 1, "the rollover did not archive one FA Cup honour")
	var row: Dictionary = history[0]
	assert_eq(int(row.get("season_index", -1)), 0, "the archived honour lost its season")
	assert_eq(str(row.get("winner_club_id", "")), winner, "the archived honour lost the winner")
	assert_eq(str(row.get("runner_up_club_id", "")), runner,
		"the archived honour lost the runner-up")
	assert_eq(int(PLDatabase.row("SELECT COUNT(*) AS n FROM cup_honours;").get("n", 0)), 1,
		"the rollover archived more than the finished cup")


func test_the_hemisphere_rollover_delegates_cup_restarts() -> void:
	var season = _finished("Hemisphere Restart", true)
	var restarted := SeasonHemisphereRollover.restart_cups(season, "europe",
		"2027-28")
	assert_gte(restarted, 1, "the hemisphere cup restart touched no cups")


func _plant_event(competition_id: String) -> String:
	var fixture_id := str(PLDatabase.row(
		"SELECT id FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[competition_id]).get("id", ""))
	assert_ne(fixture_id, "", "the seed has no %s fixture to plant an event on"
		% competition_id)
	PLDatabase.execute(
		"INSERT INTO match_event (fixture_id, minute, kind) VALUES (?, 12, ?);",
		[fixture_id, CupTied.APPEARANCE])
	return fixture_id


func _event_count(fixture_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM match_event WHERE fixture_id = ?;",
		[fixture_id]).get("n", 0))


func test_restarting_cups_clears_their_match_events_only() -> void:
	var season = _finished("Cup Event Clear", true)
	var cup_fixture := _plant_event("FAC")
	var league_fixture := _plant_event("PL")
	SeasonArchive.clear_match_events([])
	SeasonRolloverCups.restart_cups(season, "europe", "2027-28")
	assert_eq(_event_count(cup_fixture), 0,
		"restarting the cup left its stale appearance events behind")
	assert_eq(_event_count(league_fixture), 1,
		"restarting the cup cleared a league fixture's events")


func test_clearing_hemisphere_fixtures_drops_their_match_events() -> void:
	var season = _finished("Hemisphere Fixture Clear", true)
	var cup_fixture := _plant_event("FAC")
	var league_fixture := _plant_event("PL")
	SeasonHemisphereRollover.clear_fixtures(["PL"])
	assert_eq(_event_count(league_fixture), 0,
		"clearing the league fixtures left their match events behind")
	assert_eq(_event_count(cup_fixture), 1,
		"clearing the league fixtures cleared a cup's events")
