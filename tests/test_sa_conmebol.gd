extends GdToolsTest


const DIR := "user://sa_conmebol_probe"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func test_conmebol_competitions_are_continental() -> void:
	for cid in ["LIB", "SUD", "REC"]:
		assert_eq(PLRepository.shared().competition_kind(str(cid)), "continental",
			"%s is not continental" % cid)
		assert_eq(LeagueContinental.confederation_of(str(cid)), "CONMEBOL",
			"%s is not CONMEBOL" % cid)
	assert_eq(LeagueContinental.confederation_of("UCL"), "UEFA", "UCL is not UEFA")


func test_a_conmebol_save_draws_its_first_round() -> void:
	var season := LeagueSeasonBoot.create("conmebol_probe", "generated", "fixture_days", 606,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL save did not boot")
	assert_true(str(season.save.meta.get("conmebol", "off")) == "on", "CONMEBOL is not on")
	var lib := LeagueConmebol.entrants("LIB", "F1")
	assert_eq(lib.size(), 6, "Libertadores F1 is not six clubs")
	var round := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM cup_round WHERE competition_id = 'LIB';")
	assert_gte(int(round.get("n", 0)), 1, "no Libertadores round was drawn")
	season.close()


func test_the_continental_facade_splits_the_two_confederations() -> void:
	var season := LeagueSeasonBoot.create("continental_facade", "generated", "fixture_days", 611,
		["PL", "BSA"], false, [], true, true)
	assert_not_null(season, "the mixed continental save did not boot")
	var europe := LeagueContinental.active_ids_of(season.save, "UEFA")
	var south := LeagueContinental.active_ids_of(season.save, "CONMEBOL")
	assert_true(europe.has("UCL"), "Europe lost the Champions League")
	assert_true(south.has("LIB"), "CONMEBOL lost the Libertadores")
	for cid in europe:
		assert_eq(LeagueContinental.confederation_of(str(cid)), "UEFA",
			"%s leaked into the wrong confederation" % cid)
	for cid in south:
		assert_eq(LeagueContinental.confederation_of(str(cid)), "CONMEBOL",
			"%s leaked into the wrong confederation" % cid)
	season.close()
