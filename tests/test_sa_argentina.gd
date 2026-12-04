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
	assert_true(LeagueDirectSwap.apply(season, payload["direct_swap"]),
		"the Argentine swap should apply")
	season.close()


func test_argentina_helpers_cover_halves_and_null_guards() -> void:
	assert_true(ArgentinaTables.is_argentina("APD"), "APD should count as Argentina")
	assert_true(ArgentinaTables.is_argentina("APN"), "APN should count as Argentina")
	assert_false(ArgentinaTables.is_argentina("BSA"), "BSA should not count as Argentina")
	assert_true(ArgentinaTables.closura_is_half("apd-clausura-1"), "clausura mark should match")
	assert_false(ArgentinaTables.closura_is_half("apd-apertura-1"), "apertura is not clausura")
	assert_eq(ArgentinaTables.print_table(), "APD", "the print helper drifted")
	assert_eq(ArgentinaTables.table(null, "APD"), [], "a null season should yield no table")
	assert_eq(ArgentinaTables.promedio(null), [], "a null season should yield no promedio")
	var season := LeagueSeasonBoot.create("arg_halves", "generated", "fixture_days", 305,
		["APD", "APN"], false, [], false)
	assert_not_null(season, "Argentina halves did not boot")
	TestSeasonMint.mark_finished(season)
	var clausura := ArgentinaTables.table(season, "APD", "clausura")
	assert_eq(clausura.size(), 30, "the Clausura table is not 30 clubs")
	assert_true(LeagueDirectSwap.runs(["APD", "APN"]), "Argentina should run a direct swap")
	assert_false(LeagueDirectSwap.runs(["APD"]), "a lone APD should not run a swap")
	assert_true(LeagueDirectSwap.build(null).is_empty(), "a null build should be empty")
	var unfinished := LeagueSeasonBoot.create("arg_open", "generated", "fixture_days", 306,
		["APD", "APN"], false, [], false)
	assert_not_null(unfinished, "the unfinished Argentina save did not boot")
	assert_true(LeagueDirectSwap.build(unfinished).is_empty(),
		"an unfinished season should not build a swap")
	unfinished.close()
	season.close()
