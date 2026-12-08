extends GdToolsTest


const SEED := TestRolloverFixtures.SEED

var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_shapes_440"),
	TestScratch.dir("cache_season_rollover_shapes_440"))


func before_all() -> void:
	FX.setup()


func after_all() -> void:
	FX.teardown()


func _finished(name: String, cups: bool = false, comps: Array = ["PL"],
		uefa: bool = false) -> LeagueSeason:
	return FX.finished(name, cups, comps, uefa)


func _mark_finished(season: LeagueSeason) -> void:
	FX.mark_finished(season)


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


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func _stub_ids(cup_id: String) -> Array:
	return TestRolloverFixtures.stub_ids(cup_id)


func test_settling_twice_leaves_a_byte_identical_save() -> void:
	var season := _finished("Idempotent Settle", false, ["PL", "CH"])
	var first := SeasonSettle.apply(season)
	var settled := FileAccess.get_md5(season.save.path)
	var second := SeasonSettle.apply(season)
	assert_false(first.is_empty(), "the settle found nothing to close")
	assert_eq(FileAccess.get_md5(season.save.path), settled, "a second settle rewrote the save")
	assert_eq(JSON.stringify(second), JSON.stringify(first), "a second settle answered differently")


func test_a_second_season_can_be_played_out() -> void:
	var season := _finished("Third Season")
	var first := SeasonRollover.apply(season)
	assert_true(bool(first.get("ok", false)), "season two did not start")
	_mark_finished(season)
	assert_eq(season.save.status(), "complete", "season two never completed")
	var second := SeasonRollover.apply(season)
	assert_true(bool(second.get("ok", false)), "season three did not start")
	assert_eq(season.save.season_index(), 2, "the save did not reach season three")
	assert_eq(season.save.season_label(), "2028-29", "the third label is wrong")
	assert_eq(SeasonArchive.table(1, "PL").size(), 20, "season two was not archived")
	assert_eq(SeasonArchive.table(2, "PL").size(), 0, "season three was archived before it played")
	assert_eq(int(SeasonArchive.table(1, "PL")[0]["position"]), 1, "season two's archive is unordered")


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
	var europe: Array = []
	for cid in ["UCL", "UEL", "UECL"]:
		for club in _members(cid, "LP", "ENG") + _members(cid, "POMP", "ENG"):
			if LeaguePyramid.competition_of(club) == "PL" and not europe.has(club):
				europe.append(club)
	for club in europe:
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


func test_the_isolated_season_run_rolls_twice_and_repeats_itself() -> void:
	var script: Script = load("res://tools/market_sim/season.gd")
	var first: Dictionary = script.run({"seasons": "2", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(first.get("ok", false)), "the isolated run refused to roll over")
	var log: Array = first.get("log", [])
	assert_eq(log.size(), 2, "the isolated run did not roll twice")
	for entry in log:
		assert_true(bool((entry as Dictionary).get("settle_repeat_is_a_no_op", false)),
			"a repeated settle rewrote the save at season %d" % int(entry.get("season", -1)))
		assert_eq(int((entry as Dictionary).get("archived_clubs", 0)), 20,
			"an isolated season archived no table")
	var second: Dictionary = script.run({"seasons": "2", "seed": "7001", "name": "Isolated Run"})
	assert_true(bool(second.get("ok", false)), "the repeated run refused to roll over")
	assert_eq(JSON.stringify(second.get("log", [])), JSON.stringify(log),
		"a repeated isolated run changed its answer")
