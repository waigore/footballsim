extends GdToolsTest


var FX := TestRolloverFixtures.new(
	TestScratch.dir("saves_season_rollover_supercups_440"),
	TestScratch.dir("cache_season_rollover_supercups_440"))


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


func _cup_members(competition_id: String, role: String = "") -> Array:
	return TestRolloverFixtures.cup_members(competition_id, role)


func _stub_ids(cup_id: String) -> Array:
	return TestRolloverFixtures.stub_ids(cup_id)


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
