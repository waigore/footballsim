extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_shapes_440"),
	TestScratch.dir("cache_season_rollover_shapes_440"))


func before_all() -> void:
	FX.setup(false)


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false) -> LeagueSeason:
	return FX.finished(name, cups, comps, uefa)


func _members(competition_id: String, role: String, iso: String) -> Array:
	return TestRolloverFixtures.members(competition_id, role, iso)


func _shape_counts() -> Dictionary:
	return TestRolloverFixtures.shape_counts()


func _sorted(values: Array) -> Array:
	return TestRolloverFixtures.sorted_copy(values)


func _pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
	TestRolloverFixtures.pin_cup_final(competition_id, winner, loser)


func _finish_places(season: LeagueSeason) -> Array:
	return TestRolloverFixtures.finish_places(season)


func test_settling_twice_leaves_a_byte_identical_save() -> void:
	var season := _finished("Idempotent Settle", false, ["PL", "CH"])
	var first := SeasonSettle.apply(season)
	var settled := FileAccess.get_md5(season.save.path)
	var second := SeasonSettle.apply(season)
	assert_false(first.is_empty(), "the settle found nothing to close")
	assert_eq(FileAccess.get_md5(season.save.path), settled, "a second settle rewrote the save")
	assert_eq(JSON.stringify(second), JSON.stringify(first), "a second settle answered differently")


func test_season_two_fills_the_places_and_keeps_every_other_slot() -> void:
	var season := _finished("UEFA Places", false, ["PL"], true)
	var places := _finish_places(season)
	var shape := _shape_counts()
	var carried := _members("UCL", "LP", "ESP")
	assert_gte(carried.size(), 2, "the seed carries no Spanish Champions League entrants")
	var stub_iso := ""
	var stub_round := ""
	for row in PLDatabase.rows(
			"SELECT competition_id, role, member_id FROM competition_member "
			+ "WHERE member_kind = 'club' AND role NOT LIKE 'drop:%';"):
		var iso := LeagueUefa.association_of(str(row["member_id"]))
		if LeagueUefa.is_continental(str(row["competition_id"])) \
				and not ["ENG", "ESP", "GER", "ITA"].has(iso):
			stub_iso = iso
			stub_round = str(row["role"])
			break
	assert_true(stub_iso != "", "the seed carries no stub association")
	var stubs := _members("UCL", stub_round, stub_iso)
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused a finished season")
	assert_eq(places.size(), 20, "season one's table was not finished")
	assert_eq(_members("UCL", "LP", "ENG"), _sorted(places.slice(0, 5)),
		"the Champions League places are not last season's top five")
	assert_eq(_members("UEL", "LP", "ENG"), _sorted(places.slice(5, 8)),
		"the Europa League places are not places six to eight")
	assert_eq(_members("UECL", "POMP", "ENG"), _sorted([places[8]]),
		"a cup that did not run did not pass its place down the league table")
	assert_eq(_shape_counts(), shape, "the frozen access-list shape moved")
	assert_eq(_members("UCL", "LP", "ESP"), carried,
		"an association whose league is not active changed its entrants")
	var labelled := 0
	for row in LeagueEuropeEntries.entrants(season.save, "UCL"):
		if str(row["association"]) == "ESP" and str(row["source"]) == "CARRIED OVER":
			labelled += 1
	assert_eq(labelled, carried.size(), "the carried entrants are not labelled")
	assert_eq(_members("UCL", stub_round, stub_iso), stubs,
		"a stub association's entrants did not stay put")


func test_a_cup_winner_takes_its_slot_and_a_taken_one_passes_down() -> void:
	var season := _finished("UEFA Cups", true, ["PL"], true)
	var places := _finish_places(season)
	var cup_winner := str(places[11])
	var league_cup_winner := str(places[1])
	_pin_cup_final("FAC", cup_winner, str(places[13]))
	_pin_cup_final("EFLC", league_cup_winner, str(places[14]))
	var result := SeasonRollover.apply(season)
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


func test_the_isolated_season_run_rolls_and_repeats_itself() -> void:
	var script: Script = load("res://tools/market_sim/season.gd")
	var first: Dictionary = script.run({"seasons": "1", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(first.get("ok", false)), "the isolated run refused to roll over")
	var log: Array = first.get("log", [])
	assert_eq(log.size(), 1, "the isolated run did not roll over")
	for entry in log:
		assert_true(bool((entry as Dictionary).get("settle_repeat_is_a_no_op", false)),
			"a repeated settle rewrote the save at season %d" % int(entry.get("season", -1)))
		assert_eq(int((entry as Dictionary).get("archived_clubs", 0)), 20,
			"an isolated season archived no table")
	var second: Dictionary = script.run({"seasons": "1", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(second.get("ok", false)), "the repeated run refused to roll over")
	assert_eq(JSON.stringify(second.get("log", [])), JSON.stringify(log),
		"a repeated isolated run changed its answer")
