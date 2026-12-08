extends GdToolsTest


const SAVE_DIR := "saves_sa_season"
const CACHE_DIR := "cache_sa_season"
const MIXED_SNAP := "_sa_mixed.sqlite"
const PL_SNAP := "_sa_pl.sqlite"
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
	var mixed := LeagueSeasonBoot.create("_sa_mixed_base", "generated", "fixture_days", 505,
		["PL", "BSA", "APD"], false, [], false)
	assert_not_null(mixed, "the two-continent pristine was not created")
	TestSeasonMint.snapshot(mixed, LeagueSave.dir, MIXED_SNAP)
	mixed.close()
	var pl := LeagueSeason.create("_sa_pl_base", "generated", "fixture_days", 505)
	assert_not_null(pl, "the Europe-only pristine was not created")
	TestSeasonMint.mark_finished(pl)
	SeasonSettle.apply(pl)
	TestSeasonMint.snapshot(pl, LeagueSave.dir, PL_SNAP)
	pl.close()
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


func _fresh(name: String, snap: String = MIXED_SNAP) -> LeagueSeason:
	assert_true(pristine_ready, "the South America pristine was never snapped")
	var season := TestSeasonMint.restore(LeagueSave.dir, name, snap)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_the_default_start_is_more_tiers_with_europe_on_a_tie() -> void:
	assert_eq(SeasonStart.default_start(2, 0), "europe", "Europe should win when it has more")
	assert_eq(SeasonStart.default_start(0, 2), "south_america",
		"South America should win when it has more")
	assert_eq(SeasonStart.default_start(2, 2), "europe", "Europe should win a tie")
	assert_eq(SeasonStart.default_start(0, 0), "europe", "a tie of zero should be Europe")


func test_a_later_start_epoch_shifts_the_window_forward() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "europe")
	assert_true(str(rules["season_start"]) >= SeasonStart.EUROPE_EPOCH,
		"a South American league under a European start did not move forward")
	assert_true(str(rules["season_start"]) > original,
		"the South American start should not have been pulled forward")


func test_a_south_american_start_leaves_its_window_alone() -> void:
	var rules := LeagueRules.defaults("generated", "fixture_days", "BSA")
	var original := str(rules["season_start"])
	SeasonStart.apply_epoch(rules, "BSA", "south_america")
	assert_eq(str(rules["season_start"]), original,
		"a South American start should not move its own league")


func test_the_kickoff_note_names_the_opened_season() -> void:
	var note := SeasonStart.kickoff_note("europe", "BSA")
	assert_true(note.contains("SOUTH AMERICA"), "the note should name South America")
	assert_true(note.contains("2027"), "the note should name the season that opens")
	assert_eq(SeasonStart.kickoff_note("europe", "PL"), "",
		"a European league under a European start needs no note")


func test_setup_constraints_guard_the_default_start_and_continental_toggle() -> void:
	var ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "south_america"})
	assert_true(bool(ok.get("ok", false)), "a South-heavy default should pass")
	var bad := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe"})
	var ids: Array = []
	for breach in (bad.get("breaches", []) as Array):
		ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(ids.has("C-SETUP-04"), "a wrong default start should breach")
	var override_ok := LeagueSetupConstraints.scan("season_start", {
		"europe_tiers": 0, "south_tiers": 2, "start": "europe", "override": true})
	assert_true(bool(override_ok.get("ok", false)), "an override should silence the default")
	var continental := LeagueSetupConstraints.scan("continental", {
		"floors": {"Brazil": "BSA"}, "competitions": ["BSA"],
		"toggles": {"south_america": true}})
	assert_true(bool(continental.get("ok", false)),
		"a live South America floor should allow the CONMEBOL toggle: %s"
		% JSON.stringify(continental.get("breaches", [])))
	var dead := LeagueSetupConstraints.scan("continental", {
		"floors": {"England": "PL"}, "competitions": ["PL"],
		"toggles": {"south_america": true}})
	var dead_ids: Array = []
	for breach in (dead.get("breaches", []) as Array):
		dead_ids.append(str((breach as Dictionary).get("id", "")))
	assert_true(dead_ids.has("C-SETUP-05"),
		"a CONMEBOL toggle with no South America floor should breach")


func test_a_mixed_save_is_two_continent() -> void:
	var season := _fresh("two_continent")
	assert_true(SeasonHemisphere.both_continents(season), "the save is not two-continent")
	assert_eq(SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE), ["PL"],
		"Europe's competition list is wrong")
	var south := SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA)
	assert_eq(south, ["BSA", "APD"], "South America's competition list is wrong")


func test_rolling_one_hemisphere_leaves_the_other_live() -> void:
	var season := _fresh("two_continent_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.SOUTH_AMERICA):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, "south_america"), 0, "South America is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, "europe"), 1, "Europe should still be live")
	var europe_clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the hemisphere rollover failed")
	assert_eq(str(result.get("hemisphere", "")), "south_america", "the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= europe_clock, "the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "south_america"), 1,
		"South America's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "europe"), 0,
		"Europe's season index moved with the other hemisphere")


func test_rolling_finished_europe_leaves_south_america_live() -> void:
	var season := _fresh("two_continent_europe_roll")
	for cid in SeasonHemisphere.competitions(season, SeasonHemisphere.EUROPE):
		_finish_only(season, str(cid))
	assert_eq(SeasonHemisphere.unplayed(season, SeasonHemisphere.EUROPE), 0,
		"Europe is not finished")
	assert_gte(SeasonHemisphere.unplayed(season, SeasonHemisphere.SOUTH_AMERICA), 1,
		"South America should still be live")
	var south_clock := str(season.save.current_date())
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the Europe rollover failed")
	assert_eq(str(result.get("hemisphere", "")), "europe", "the wrong hemisphere rolled")
	assert_true(str(season.save.current_date()) >= south_clock,
		"the clock moved backward")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "europe"), 1,
		"Europe's season index did not advance")
	assert_eq(SeasonHemisphereRollover.index_of(season.save, "south_america"), 0,
		"South America's season index moved with the other hemisphere")


func _finished_pl(name: String) -> LeagueSeason:
	assert_true(pristine_ready, "the Europe-only pristine was never snapped")
	var season := TestSeasonMint.restore(LeagueSave.dir, name, PL_SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_rolling_a_finished_single_continent_save_opens_the_next_season() -> void:
	var season := _finished_pl("one_continent_roll")
	assert_false(SeasonHemisphere.both_continents(season), "the save is not single-continent")
	var result := SeasonRollover.apply(season)
	assert_true(bool(result.get("ok", false)), "the full rollover failed")
	assert_false(result.has("hemisphere"), "the full rollover claimed a hemisphere")
	assert_eq(season.save.season_index(), 1, "the season index did not advance")
	assert_eq(season.save.status(), "in_progress", "the next season did not open")
	assert_eq(season.record.fixtures.unplayed(), 380, "the next season is not a full calendar")
	assert_eq(season.record.fixtures.played(), 0, "the next season opens with played fixtures")
	assert_true(str(season.save.current_date()) >= "2027-06-01",
		"the next season's clock is still in the old season")


func _finish_only(season: LeagueSeason, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var hg := 3 if home < away else 1
		var ag := 1 if home < away else 3
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [hg, ag, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _close_all() -> void:
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	LeagueSeason.active = null
	LeagueSave.close()


func test_brazil_declares_the_cbf_order_and_the_others_do_not() -> void:
	_close_all()
	assert_true(LeagueStandings.wins_before_gd("BSA"), "Série A does not sort by wins first")
	assert_true(LeagueStandings.wins_before_gd("BSB"), "Série B does not sort by wins first")
	assert_false(LeagueStandings.wins_before_gd("PL"), "the Premier League took the Brazilian order")
	assert_false(LeagueStandings.wins_before_gd("LL"), "La Liga took the Brazilian order")


func test_the_shared_standings_order_serves_every_table() -> void:
	var tied := [
		{"club_id": "B", "points": 3, "won": 1, "gf": 2, "ga": 1},
		{"club_id": "A", "points": 3, "won": 1, "gf": 2, "ga": 1},
	]
	tied.sort_custom(LeagueStandings.place_order("PL"))
	assert_eq(str((tied[0] as Dictionary)["club_id"]), "A",
		"the shared order lost its club-id tiebreak")
	var ranked := [
		{"club_id": "A", "points": 3, "won": 1, "gf": 2, "ga": 1},
		{"club_id": "B", "points": 3, "won": 1, "gf": 2, "ga": 1},
	]
	ranked.sort_custom(LeagueStandings.place_order("PL",
		func(a: Dictionary, b: Dictionary) -> bool:
			return str(a["club_id"]) > str(b["club_id"])))
	assert_eq(str((ranked[0] as Dictionary)["club_id"]), "B",
		"the shared order ignored its tiebreak")
	var brazil := [
		{"club_id": "A", "points": 3, "won": 1, "gf": 2, "ga": 1},
		{"club_id": "B", "points": 3, "won": 2, "gf": 1, "ga": 0},
	]
	brazil.sort_custom(LeagueStandings.place_order("BSA"))
	assert_eq(str((brazil[0] as Dictionary)["club_id"]), "B",
		"the shared order dropped the wins-first rule")
	var acc := {"A": {"club_id": "A", "played": 0, "won": 0, "drawn": 0, "lost": 0,
		"gf": 0, "ga": 0, "points": 0}}
	LeagueStandings.add_result(acc, "A", 2, 0, {"win_points": 3, "draw_points": 1})
	LeagueStandings.add_result(acc, "A", 1, 1, {"win_points": 3, "draw_points": 1})
	LeagueStandings.add_result(acc, "A", 0, 1, {"win_points": 3, "draw_points": 1})
	LeagueStandings.add_result(acc, "Z", 1, 0, {})
	assert_eq(int(acc["A"]["points"]), 4, "the shared tally lost points")
	assert_eq(int(acc["A"]["played"]), 3, "the shared tally lost played")
	assert_eq(int(acc["A"]["won"]), 1, "the shared tally lost wins")
	assert_eq(int(acc["A"]["drawn"]), 1, "the shared tally lost draws")
	assert_eq(int(acc["A"]["lost"]), 1, "the shared tally lost losses")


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
