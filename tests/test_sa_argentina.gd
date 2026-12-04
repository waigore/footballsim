extends GdToolsTest


const DIR := "user://sa_argentina_probe"


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)


func test_argentina_tables_read_from_the_played_fixtures() -> void:
	var season := LeagueSeasonBoot.create("arg_tables", "generated", "fixture_days", 303,
		["APD", "APN"], false, [], false)
	assert_not_null(season, "Argentina did not boot")
	var apertura := ArgentinaTables.table(season, "APD", "apertura")
	assert_eq(apertura.size(), 30, "the Apertura table is not 30 clubs")
	TestSeasonMint.mark_finished(season)
	var annual := ArgentinaTables.table(season, "APD", "")
	assert_eq(annual.size(), 30, "the Annual table is not 30 clubs")
	var played := int((annual[0] as Dictionary)["played"])
	assert_gte(played, 1, "the Annual table lost its match count")
	var promedio := ArgentinaTables.promedio(season)
	assert_eq(promedio.size(), 30, "the Promedio table is not 30 clubs")
	season.close()


func test_argentina_swaps_two_up_and_two_down() -> void:
	var season := LeagueSeasonBoot.create("arg_swap", "generated", "fixture_days", 304,
		["APD", "APN"], false, [], false)
	assert_not_null(season, "Argentina did not boot")
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "the Argentine swap was not built")
	var doomed := ArgentinaRelegation.relegated(season, ArgentinaTables.table(season, "APD", ""))
	assert_eq(doomed.size(), 2, "exactly two APD clubs should relegate")
	assert_ne(str(doomed[0]), str(doomed[1]), "the same club relegated twice")
	season.close()
