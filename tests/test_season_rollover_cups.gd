extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_cups_440"),
	TestScratch.dir("cache_season_rollover_cups_440"))


func before_all() -> void:
	FX.setup(false)
	FX.prebuild(true)
	FX.prebuild(true, ["PL"], true)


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
	var result := SeasonRollover.apply(season)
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
	var result := SeasonRollover.apply(season)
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


func test_a_double_or_missing_cup_sends_the_league_runner_up() -> void:
	var season = _finished("Shield Double", true)
	var places := _finish_places(season)
	var champion := str(places[0])
	var runner := str(places[1])
	_pin_cup_final("FAC", champion, str(places[3]))
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the double rollover refused a finished season")
	assert_eq(_sorted(_cup_members("CS", "F")), _sorted([champion, runner]),
		"a double did not send the league runner-up")
	var reading := LeagueCupPools.reading(season.save, "CS")
	assert_true(str((reading[runner] as Dictionary).get("source", "")).begins_with("DOUBLE"),
		"the double reading is silent")
	season = _finished("Shield Missing", true)
	places = _finish_places(season)
	champion = str(places[0])
	runner = str(places[1])
	result = SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the missing-cup rollover refused a finished season")
	assert_eq(_sorted(_cup_members("CS", "F")), _sorted([champion, runner]),
		"a missing cup winner did not send the next league place")
	reading = LeagueCupPools.reading(season.save, "CS")
	assert_true(str((reading[runner] as Dictionary).get("source", "")).contains("OFF"),
		"the missing-cup reading is silent")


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
