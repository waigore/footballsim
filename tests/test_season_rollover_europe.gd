extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_europe_440"),
	TestScratch.dir("cache_season_rollover_europe_440"))


func before_all() -> void:
	FX.setup(false)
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


func test_the_supercup_page_names_its_field() -> void:
	var season = _finished("Shield Field", true, ["PL"], true)
	var places := _finish_places(season)
	var champion := str(places[0])
	var cup_winner := str(places[4])
	_pin_cup_final("FAC", cup_winner, str(places[5]))
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the shield rollover refused a finished season")
	var line := LeagueCupPools.field_line(season.save, "CS")
	assert_true(line.begins_with("FIELD"), "the supercup page carries no field line")
	assert_true(line.contains("PL 1ST"), "the field line does not name the champion's place")
	assert_true(line.contains("FAC WINNER"), "the field line does not name the cup winner")
	assert_eq(LeagueCupPools.field_line(season.save, "FAC"), "",
		"a main cup drew a supercup field line")
	var view := LeagueCupView.cup(season, "CS", "F")
	assert_eq(str(view.get("field", "")), line, "the cup view drops the field line")
	var items: Array = LeagueCupSheet.new().cup_layout(Vector2(1600.0, 900.0), view)
	var drawn := false
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "field":
			drawn = str((item as Dictionary).get("label", "")).begins_with("FIELD")
	assert_true(drawn, "the cup layout does not draw the field line")


func test_carabao_byes_follow_the_english_europe_list() -> void:
	var season = _finished("Carabao Byes", true, ["PL"], true)
	var places := _finish_places(season)
	_pin_cup_final("FAC", str(places[10]), str(places[11]))
	var result := TestRolloverFixtures.apply_cached(season)
	assert_true(bool(result.get("ok", false)), "the Carabao rollover refused a finished season")
	var r3 := _cup_members("EFLC", "R3")
	assert_eq(r3.size(), 9, "the Carabao lost its nine late byes")
	for cid in ["UCL", "UEL", "UECL"]:
		for club in TestRolloverFixtures.members(cid, "LP", "ENG") \
				+ TestRolloverFixtures.members(cid, "POMP", "ENG"):
			if LeaguePyramid.competition_of(club) != "PL":
				continue
			assert_true(r3.has(club), "%s is in Europe but not a Carabao R3 bye" % club)
	var l2 := []
	for row in SeasonArchive.table(0, "L2"):
		l2.append(str(row["club_id"]))
	if l2.is_empty():
		assert_eq(_cup_members("EFLC", "PR").size(), 4, "the Carabao preliminary lost its four")
	else:
		var lowest := _sorted(l2.slice(maxi(0, l2.size() - 4), l2.size()))
		var still: Array = []
		for club in lowest:
			if LeaguePyramid.competition_of(club) == "L2":
				still.append(club)
		for club in still:
			assert_true(_cup_members("EFLC", "PR").has(club),
				"%s finished bottom of League Two but missed the preliminary" % club)
