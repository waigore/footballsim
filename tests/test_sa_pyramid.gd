extends GdToolsTest


const SAVE_DIR := "saves_sa_pyramid"
const CACHE_DIR := "cache_sa_pyramid"
const ARG_SNAP := "_sa_arg.sqlite"
const BSA_SNAP := "_sa_bsa.sqlite"
const BSB_SNAP := "_sa_bsb.sqlite"

var pristine_ready := false
var opened: Array = []


func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	LeagueSave.dir = TestScratch.dir(SAVE_DIR)
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var arg := LeagueSeasonBoot.create("_sa_arg_base", "generated", "fixture_days", 303,
		["APD", "APN"], false, [], false)
	assert_not_null(arg, "the Argentina pristine was not created")
	TestSeasonMint.snapshot(arg, LeagueSave.dir, ARG_SNAP)
	arg.close()
	var bsa := LeagueSeasonBoot.create("_sa_bsa_base", "generated", "fixture_days", 900,
		["BSA"], false, [], false)
	assert_not_null(bsa, "the Série A pristine was not created")
	TestSeasonMint.snapshot(bsa, LeagueSave.dir, BSA_SNAP)
	bsa.close()
	var bsb := LeagueSeasonBoot.create("_sa_bsb_base", "generated", "fixture_days", 777,
		["BSA", "BSB"], false, [], false)
	assert_not_null(bsb, "the Brazil pair pristine was not created")
	TestSeasonMint.snapshot(bsb, LeagueSave.dir, BSB_SNAP)
	bsb.close()
	pristine_ready = true


func after_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	TestScratch.clear(LeagueSave.dir)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String, snap: String) -> LeagueSeason:
	assert_true(pristine_ready, "the South America pristine was never snapped")
	var season := TestSeasonMint.restore(LeagueSave.dir, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_brazil_declares_the_cbf_order_and_the_others_do_not() -> void:
	assert_true(LeagueStandings.wins_before_gd("BSA"), "Série A does not sort by wins first")
	assert_true(LeagueStandings.wins_before_gd("BSB"), "Série B does not sort by wins first")
	assert_false(LeagueStandings.wins_before_gd("PL"), "the Premier League took the Brazilian order")
	assert_false(LeagueStandings.wins_before_gd("LL"), "La Liga took the Brazilian order")


func test_argentina_tables_read_from_the_played_fixtures() -> void:
	var season := _fresh("arg_tables", ARG_SNAP)
	var apertura := ArgentinaTables.table(season, "APD", "apertura")
	assert_eq(apertura.size(), 30, "the Apertura table is not 30 clubs")
	TestSeasonMint.mark_finished(season)
	var annual := ArgentinaTables.table(season, "APD", "")
	assert_eq(annual.size(), 30, "the Annual table is not 30 clubs")
	var played := int((annual[0] as Dictionary)["played"])
	assert_gte(played, 1, "the Annual table lost its match count")
	var promedio := ArgentinaTables.promedio(season)
	assert_eq(promedio.size(), 30, "the Promedio table is not 30 clubs")


func test_argentina_swaps_two_up_and_two_down() -> void:
	var season := _fresh("arg_swap", ARG_SNAP)
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "the Argentine swap was not built")
	var doomed := ArgentinaRelegation.relegated(season, ArgentinaTables.table(season, "APD", ""))
	assert_eq(doomed.size(), 2, "exactly two APD clubs should relegate")
	assert_ne(str(doomed[0]), str(doomed[1]), "the same club relegated twice")
	assert_true(LeagueDirectSwap.apply(season, payload["direct_swap"]),
		"the Argentine swap should apply")


func test_argentina_helpers_cover_halves_and_null_guards() -> void:
	assert_true(ArgentinaTables.is_argentina("APD"), "APD should count as Argentina")
	assert_true(ArgentinaTables.is_argentina("APN"), "APN should count as Argentina")
	assert_false(ArgentinaTables.is_argentina("BSA"), "BSA should not count as Argentina")
	assert_true(ArgentinaTables.closura_is_half("apd-clausura-1"), "clausura mark should match")
	assert_false(ArgentinaTables.closura_is_half("apd-apertura-1"), "apertura is not clausura")
	assert_eq(ArgentinaTables.print_table(), "APD", "the print helper drifted")
	assert_eq(ArgentinaTables.table(null, "APD"), [], "a null season should yield no table")
	assert_eq(ArgentinaTables.promedio(null), [], "a null season should yield no promedio")
	var season := _fresh("arg_halves", ARG_SNAP)
	TestSeasonMint.mark_finished(season)
	var clausura := ArgentinaTables.table(season, "APD", "clausura")
	assert_eq(clausura.size(), 30, "the Clausura table is not 30 clubs")
	assert_true(LeagueDirectSwap.runs(["APD", "APN"]), "Argentina should run a direct swap")
	assert_false(LeagueDirectSwap.runs(["APD"]), "a lone APD should not run a swap")
	assert_true(LeagueDirectSwap.build(null).is_empty(), "a null build should be empty")
	var unfinished := _fresh("arg_open", ARG_SNAP)
	assert_true(LeagueDirectSwap.build(unfinished).is_empty(),
		"an unfinished season should not build a swap")


func test_a_more_winning_club_outranks_a_better_goal_difference() -> void:
	var season := _fresh("cbf_order", BSA_SNAP)
	var table: Array = season.record.standings.table("BSA")
	assert_eq(table.size(), 20, "Série A is not 20 clubs")
	var a := str(table[0]["club_id"])
	var b := str(table[1]["club_id"])
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id = 'BSA';")
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id = 'BSA';")
	_seed_row(a, "BSA", 10, 6, 0, 4, 12, 12, 18)
	_seed_row(b, "BSA", 10, 5, 3, 2, 20, 8, 18)
	var rows: Array = season.record.standings.table("BSA")
	var a_pos := int(_row(rows, a).get("position", 0))
	var b_pos := int(_row(rows, b).get("position", 0))
	assert_eq(a_pos, 1, "the club with more wins should be first")
	assert_eq(b_pos, 2, "the club with the better goal difference should be second")


func test_brazil_swaps_four_up_and_four_down() -> void:
	var season := _fresh("sa_swap", BSB_SNAP)
	var top_before: Array = []
	for row in season.record.standings.table("BSA"):
		top_before.append(str(row["club_id"]))
	var bottom_before: Array = []
	for row in season.record.standings.table("BSB"):
		bottom_before.append(str(row["club_id"]))
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_true(payload.has("direct_swap"), "no direct swap was built")
	var links: Array = (payload["direct_swap"] as Dictionary).get("links", [])
	assert_eq(links.size(), 1, "Brazil built the wrong number of links")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), 4, "four clubs should go up")
	assert_eq((link["to_bottom"] as Array).size(), 4, "four clubs should go down")
	for club in (link["to_top"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSA", "%s did not go up" % club)
		assert_false(top_before.has(str(club)), "%s was already in Série A" % club)
	for club in (link["to_bottom"] as Array):
		assert_eq(LeaguePyramid.competition_of(str(club)), "BSB", "%s did not go down" % club)
		assert_false(bottom_before.has(str(club)), "%s was already in Série B" % club)


func test_a_single_brazilian_tier_swaps_nothing() -> void:
	var season := _fresh("sa_single", BSA_SNAP)
	TestSeasonMint.mark_finished(season)
	var payload := SeasonSettle.apply(season)
	assert_false(payload.has("direct_swap"), "a lone tier still swapped")


func _seed_row(club_id: String, competition_id: String, played: int, won: int, drawn: int,
		lost: int, gf: int, ga: int, points: int) -> void:
	PLDatabase.execute(
		"INSERT INTO league_table (club_id, competition_id, season_index, played, won, drawn, "
		+ "lost, gf, ga, points) VALUES (?, ?, 0, ?, ?, ?, ?, ?, ?, ?);",
		[club_id, competition_id, played, won, drawn, lost, gf, ga, points])


func _row(rows: Array, club_id: String) -> Dictionary:
	for row in rows:
		if str((row as Dictionary)["club_id"]) == club_id:
			return row
	return {}
