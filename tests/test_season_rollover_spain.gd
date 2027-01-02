extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_spain_440"),
	TestScratch.dir("cache_season_rollover_spain_440"))


func before_all() -> void:
	FX.setup(false)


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


func test_spain_reuses_the_supercopa_four_in_the_copa() -> void:
	var season = _finished("Supercopa Four", true, ["LL"], false)
	var places: Array = []
	for row in season.record.standings.table("LL"):
		places.append(str(row["club_id"]))
	assert_eq(places.size(), 20, "La Liga did not finish")
	var winner := str(places[5])
	var runner := str(places[6])
	_pin_cup_final("CDR", winner, runner)
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the Spanish cup rollover refused a finished season")
	var four := _sorted([str(places[0]), str(places[1]), winner, runner])
	assert_eq(_sorted(_cup_members("SCE", "SF")), four, "the Supercopa four is wrong")
	assert_eq(_sorted(_cup_members("CDR", "R32")), four, "the Copa late four is not the Supercopa")
	var overlap = _finished("Supercopa Overlap", true, ["LL"], false)
	places = []
	for row in overlap.record.standings.table("LL"):
		places.append(str(row["club_id"]))
	_pin_cup_final("CDR", str(places[0]), str(places[1]))
	result = TestRolloverFixtures.apply_cached(overlap)
	assert_true(bool(result.get("ok", false)), "the overlap rollover refused a finished season")
	assert_eq(_cup_members("SCE", "SF").size(), 4, "an overlap did not fill the Supercopa four")
	assert_true(_cup_members("SCE", "SF").has(str(places[2])),
		"the next La Liga place did not fill a Supercopa overlap")
