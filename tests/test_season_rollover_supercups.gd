extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_supercups_440"),
	TestScratch.dir("cache_season_rollover_supercups_440"))


func before_all() -> void:
	FX.setup(false)
	FX.finished("Warm Cup", true)
	FX.finished("Warm DFLS", true, ["BL", "BL2", "SA", "SB"], false)
	FX.finished("Warm UEFA", true, ["PL"], true)


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false):
	return FX.finished(name, cups, comps, uefa)


func _sorted(values: Array) -> Array:
	return TestRolloverFixtures.sorted_copy(values)


func _pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
	TestRolloverFixtures.pin_cup_final(competition_id, winner, loser)


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func _members(competition_id: String, role: String, iso: String) -> Array:
	return TestRolloverFixtures.members(competition_id, role, iso)


func _finish_places(season) -> Array:
	return TestRolloverFixtures.finish_places(season)


func _stub_ids(cup_id: String) -> Array:
	return TestRolloverFixtures.stub_ids(cup_id)


func test_a_cup_winner_takes_its_slot_and_a_taken_one_passes_down() -> void:
	var season = _finished("UEFA Cups", true, ["PL"], true)
	var places := _finish_places(season)
	var cup_winner := str(places[11])
	var league_cup_winner := str(places[1])
	_pin_cup_final("FAC", cup_winner, str(places[13]))
	_pin_cup_final("EFLC", league_cup_winner, str(places[14]))
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the cup rollover refused a finished season")
	assert_true(_members("UEL", "LP", "ENG").has(cup_winner),
		"the FA Cup winner is not in the Europa League")
	assert_eq(_members("UECL", "POMP", "ENG"), _sorted([places[7]]),
		"a League Cup winner already in Europe did not pass its place down")
	var reading := LeagueEuropeEntries.reading(season.save, "UEL")
	assert_eq(str((reading[cup_winner] as Dictionary).get("source", "")), "FA CUP WINNER",
		"the entrants reading does not name the cup winner")
	assert_true(LeagueEuropeEntries.summary(season.save, "UEL").contains("1 CUP WINNER"),
		"the hub summary does not count the cup winner")


func test_a_double_or_missing_cup_sends_the_league_runner_up() -> void:
	var season = _finished("Shield Double", true)
	var places := _finish_places(season)
	var champion := str(places[0])
	var runner := str(places[1])
	_pin_cup_final("FAC", champion, str(places[3]))
	var result := TestRolloverFixtures.apply_cached(season)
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
	result = TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the missing-cup rollover refused a finished season")
	assert_eq(_sorted(_cup_members("CS", "F")), _sorted([champion, runner]),
		"a missing cup winner did not send the next league place")
	reading = LeagueCupPools.reading(season.save, "CS")
	assert_true(str((reading[runner] as Dictionary).get("source", "")).contains("OFF"),
		"the missing-cup reading is silent")


func test_germany_and_italy_pair_their_supercups() -> void:
	var pair = _finished("DFLS SCI Pair", true, ["BL", "BL2", "SA", "SB"], false)
	var bl: Array = []
	for row in pair.record.standings.table("BL"):
		bl.append(str(row["club_id"]))
	_pin_cup_final("DFBP", str(bl[3]), str(bl[4]))
	var stubs := _stub_ids("DFBP")
	var sa: Array = []
	for row in pair.record.standings.table("SA"):
		sa.append(str(row["club_id"]))
	_pin_cup_final("CI", str(sa[4]), str(sa[5]))
	var result := TestRolloverFixtures.apply_cached(pair)
	assert_true(bool(result.get("ok", false)),
		"the two-country cup rollover refused a finished season")
	assert_eq(_sorted(_cup_members("DFLS", "F")), _sorted([str(bl[0]), str(bl[3])]),
		"the DFL-Supercup is not last season's champion and cup winner")
	for stub in stubs:
		assert_true(_cup_members("DFBP", "R1").has(stub), "a DFB-Pokal stub left its slot")
	assert_eq(_sorted(_cup_members("SCI", "F")), _sorted([str(sa[0]), str(sa[4])]),
		"the Supercoppa is not last season's champion and Coppa winner")
	assert_eq(_cup_members("CI", "R16").size(), 8, "the Coppa lost its eight seeds")
	for club in sa.slice(0, 8):
		assert_true(_cup_members("CI", "R16").has(club),
			"%s finished top eight but missed the Coppa round of 16" % club)
	assert_eq(_cup_members("CI", "PR").size(), 8, "the Coppa preliminary lost its eight")
