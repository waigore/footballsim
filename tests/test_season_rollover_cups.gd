extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_cups_440"),
	TestScratch.dir("cache_season_rollover_cups_440"))


func before_all() -> void:
	FX.setup(false)


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false) -> LeagueSeason:
	return FX.finished(name, cups, comps, uefa)


func _sorted(values: Array) -> Array:
	return TestRolloverFixtures.sorted_copy(values)


func _pin_cup_final(competition_id: String, winner: String, loser: String) -> void:
	TestRolloverFixtures.pin_cup_final(competition_id, winner, loser)


func _finish_places(season: LeagueSeason) -> Array:
	return TestRolloverFixtures.finish_places(season)


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func _stub_ids(cup_id: String) -> Array:
	return TestRolloverFixtures.stub_ids(cup_id)


func test_the_cups_are_redrawn_for_the_new_season() -> void:
	var season := _finished("Cup Rollover", true)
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


func test_season_two_pairs_the_shield_from_last_season() -> void:
	var season := _finished("Shield Pair", true, ["PL"], true)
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


func test_the_supercup_page_names_its_field() -> void:
	var season := _finished("Shield Field", true, ["PL"], true)
	var places := _finish_places(season)
	var champion := str(places[0])
	var cup_winner := str(places[4])
	_pin_cup_final("FAC", cup_winner, str(places[5]))
	var result := SeasonRollover.apply(season)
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


func test_a_double_or_missing_cup_sends_the_league_runner_up() -> void:
	var season := _finished("Shield Double", true)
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


func test_carabao_byes_follow_the_english_europe_list() -> void:
	var season := _finished("Carabao Byes", true, ["PL"], true)
	var places := _finish_places(season)
	_pin_cup_final("FAC", str(places[10]), str(places[11]))
	var result := SeasonRollover.apply(season)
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


func test_spain_reuses_the_supercopa_four_in_the_copa() -> void:
	var season := _finished("Supercopa Four", true, ["LL"], false)
	var places: Array = []
	for row in season.record.standings.table("LL"):
		places.append(str(row["club_id"]))
	assert_eq(places.size(), 20, "La Liga did not finish")
	var winner := str(places[5])
	var runner := str(places[6])
	_pin_cup_final("CDR", winner, runner)
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the Spanish cup rollover refused a finished season")
	var four := _sorted([str(places[0]), str(places[1]), winner, runner])
	assert_eq(_sorted(_cup_members("SCE", "SF")), four, "the Supercopa four is wrong")
	assert_eq(_sorted(_cup_members("CDR", "R32")), four, "the Copa late four is not the Supercopa")
	var overlap := _finished("Supercopa Overlap", true, ["LL"], false)
	places = []
	for row in overlap.record.standings.table("LL"):
		places.append(str(row["club_id"]))
	_pin_cup_final("CDR", str(places[0]), str(places[1]))
	result = SeasonRollover.apply(overlap)
	assert_true(bool(result.get("ok", false)), "the overlap rollover refused a finished season")
	assert_eq(_cup_members("SCE", "SF").size(), 4, "an overlap did not fill the Supercopa four")
	assert_true(_cup_members("SCE", "SF").has(str(places[2])),
		"the next La Liga place did not fill a Supercopa overlap")


func test_germany_and_italy_pair_their_supercups() -> void:
	var pair := _finished("DFLS SCI Pair", true, ["BL", "BL2", "SA", "SB"], false)
	var bl: Array = []
	for row in pair.record.standings.table("BL"):
		bl.append(str(row["club_id"]))
	_pin_cup_final("DFBP", str(bl[3]), str(bl[4]))
	var stubs := _stub_ids("DFBP")
	var sa: Array = []
	for row in pair.record.standings.table("SA"):
		sa.append(str(row["club_id"]))
	_pin_cup_final("CI", str(sa[4]), str(sa[5]))
	var result := SeasonRollover.apply(pair)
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
