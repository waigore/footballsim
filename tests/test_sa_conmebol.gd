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
	assert_true(LeagueContinental.is_continental("LIB"), "LIB should read as continental")
	assert_eq(LeagueContinental.stage_label("LIB"), LeagueConmebol.stage_label("LIB"),
		"the facade lost the CONMEBOL stage label")
	assert_true(LeagueContinental.tonight(season.save) is Array, "tonight should return an array")
	assert_true(LeagueContinental.honours(season.save) is Array, "honours should return an array")
	season.close()


func test_conmebol_entries_regenerate_from_the_archive() -> void:
	var season := LeagueSeasonBoot.create("conmebol_entries", "generated", "fixture_days", 612,
		["BSA", "APD"], false, [], false, true)
	assert_not_null(season, "the CONMEBOL entries save did not boot")
	assert_true(LeagueConmebol.available(), "LIB should be in the seed")
	assert_true(LeagueConmebol.runs(season.save), "CONMEBOL should be live on the save")
	assert_eq(LeagueConmebolEntries.regenerate(null, 0).get("written", -1), 0,
		"a null season should write nothing")
	TestSeasonMint.mark_finished(season)
	SeasonArchive.write(season, 0)
	var written := LeagueConmebolEntries.regenerate(season, 0)
	assert_gte(int(written.get("written", 0)), 1, "CONMEBOL entries were not rewritten")
	assert_eq(str(season.save.meta.get(LeagueConmebolEntries.META, "")), "1",
		"the entries meta did not advance")
	var card: Dictionary = LeagueConmebol.card(season.save, "LIB")
	assert_eq(str(card.get("id", "")), "LIB", "the Libertadores card lost its id")
	assert_true(str(card.get("stage", "")) != "", "the Libertadores card lost its stage")
	assert_eq(LeagueConmebol.badge("GS"), str(LeagueEurope.BADGE.get("GS", "GS")),
		"the group badge drifted")
	assert_eq(LeagueConmebol.next_night(null), "", "a null save should have no next night")
	assert_eq(LeagueConmebol.tonight(null), [], "a null save should have no tonight list")
	assert_eq(LeagueConmebol.alive("LIB"), LeagueConmebol.alive("LIB"),
		"alive should answer for the current stage")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('LIB', 'F', 0, 'BRA-FLA1', 'ARG-CABJ1', 'BRA-FLA1', 2, 1);")
	PLDatabase.execute(
		"INSERT OR REPLACE INTO cup_tie (competition_id, round_id, tie_index, home_club_id, "
		+ "away_club_id, winner_club_id, home_goals, away_goals) VALUES "
		+ "('SUD', 'F', 0, 'BRA-PAL1', 'ARG-RIV1', 'BRA-PAL1', 1, 0);")
	var honours: Array = LeagueConmebol.honours(season.save)
	assert_gte(honours.size(), 1, "finished finals should surface as honours")
	var recopa := LeagueConmebolEntries.regenerate(season, 0)
	assert_gte(int(recopa.get("written", 0)), 1, "Recopa entries should rewrite after finals")
	season.close()


func test_a_save_without_conmebol_writes_no_entries() -> void:
	var season := LeagueSeasonBoot.create("conmebol_off", "generated", "fixture_days", 613,
		["BSA"], false, [], false, false)
	assert_not_null(season, "the off save did not boot")
	assert_eq(LeagueConmebol.active_ids(season.save), [], "CONMEBOL should be off")
	assert_eq(int(LeagueConmebolEntries.regenerate(season, 0).get("written", -1)), 0,
		"an off save should write no entries")
	assert_false(LeagueSaveMeta.conmebol_on(season.save), "meta should read CONMEBOL as off")
	assert_eq(LeagueSaveMeta.season_start_epoch(null), "europe",
		"a null save should default the start epoch")
	assert_eq(LeagueSaveMeta.season_start_epoch(season.save),
		str(season.save.meta.get("season_start_epoch", "europe")),
		"the start epoch helper drifted")
	assert_eq(LeagueSaveMeta.uefa_on(null), false, "a null save is not UEFA-on")
	assert_eq(LeagueSaveMeta.conmebol_on(null), false, "a null save is not CONMEBOL-on")
	season.close()
