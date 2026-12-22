extends GdToolsTest


const SAVE_DIR := "saves_conmebol_foundations"
const CACHE_DIR := "cache_conmebol_foundations"
const SNAP := "_conmebol_foundations.sqlite"

var pristine_ready := false
var opened: Array = []
var save_path := ""


func before_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = false
	PLDatabase.cache_dir = TestScratch.dir(CACHE_DIR)
	save_path = TestScratch.dir(SAVE_DIR)
	TestScratch.save_dir = save_path
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var base := TestRolloverFixtures.create("_conmebol_found_base", "generated", "fixture_days",
		623, ["BSA", "APD"], false, [], false, true)
	assert_not_null(base, "the CONMEBOL foundations pristine was not created")
	TestSeasonMint.snapshot(base, save_path, SNAP)
	base.close()
	pristine_ready = true


func after_all() -> void:
	ConmebolAccessConstraints.assert_on_breach = true
	for season in opened:
		season.close()
	opened.clear()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(save_path)
	TestScratch.clear(PLDatabase.cache_dir)


func _fresh(name: String):
	assert_true(pristine_ready, "pristine was not created")
	var season := TestSeasonMint.restore(save_path, name, SNAP)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func test_calendar_year_south_american_transfer_windows() -> void:
	var raw := FileAccess.get_file_as_string("res://data/market_windows.json")
	var parsed: Dictionary = JSON.parse_string(raw)
	var assocs: Dictionary = parsed.get("associations", {})
	var generated: Dictionary = parsed.get("generated", {})
	var real: Dictionary = parsed.get("real", {})
	for code in ["BRA", "ARG", "BOL", "CHI", "COL", "ECU", "PAR", "PER", "URU", "VEN"]:
		assert_true(assocs.has(code), "%s should be a known association" % code)
		var gen: Array = generated.get(code, [])
		assert_eq(gen.size(), 2, "%s should have two generated windows" % code)
		assert_eq(str((gen[0] as Dictionary).get("open", "")), "07-01")
		assert_eq(str((gen[0] as Dictionary).get("close", "")), "09-02")
		assert_eq(str((gen[1] as Dictionary).get("open", "")), "01-05")
		assert_eq(str((gen[1] as Dictionary).get("close", "")), "03-31")
	for code in ["BRA", "ARG"]:
		var wins: Array = (real.get(code, {}) as Dictionary).get("2026-27", [])
		assert_eq(wins.size(), 2)
		assert_eq(str((wins[0] as Dictionary).get("open", "")), "2026-07-01")
		assert_eq(str((wins[0] as Dictionary).get("close", "")), "2026-09-02")
		assert_eq(str((wins[1] as Dictionary).get("open", "")), "2027-01-05")
		assert_eq(str((wins[1] as Dictionary).get("close", "")), "2027-03-31")


func test_conmebol_youth_names_and_potential_profiles() -> void:
	var pool := YouthIntake.names()
	for nation in ["Brazil", "Argentina", "Bolivia", "Chile", "Colombia", "Ecuador",
			"Paraguay", "Peru", "Uruguay", "Venezuela"]:
		assert_true(pool.has(nation), "youth_names.json missing %s" % nation)
		var entry: Dictionary = pool[nation]
		assert_gte((entry.get("first", []) as Array).size(), 10)
		assert_gte((entry.get("last", []) as Array).size(), 10)
	var pot_arg := DevelopmentSeed.youth_potential(58, 2, 2, 42, "Y1-ARG-01", "Argentina")
	assert_gte(pot_arg, 80, "Argentine youth potential should reach 80+")
	assert_lte(pot_arg, 92, "Argentine youth potential should stay within 92 ceiling")
	var pot_bra := DevelopmentSeed.youth_potential(58, 2, 2, 42, "Y1-BRA-01", "Brazil")
	assert_gte(pot_bra, 80, "Brazilian youth potential should reach 80+")


func test_seed_has_no_missing_ages_in_brazil_or_argentina() -> void:
	_fresh("seed_ages")
	for cid in ["BSA", "BSB", "APD", "APN"]:
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM player p JOIN club c ON c.id = p.club_id "
			+ "WHERE c.competition_id = ? AND (p.age IS NULL OR p.age <= 0 "
			+ "OR p.date_of_birth IS NULL OR p.date_of_birth = '');", [cid])
		assert_eq(int(row.get("n", -1)), 0, "%s still has players with missing age or dob" % cid)


func test_data_driven_hemisphere_and_season_start() -> void:
	_fresh("hemisphere_data")
	for cid in ["BSA", "BSB", "APD", "APN", "CDB", "SCB", "CAR", "SCA", "LIB", "SUD", "REC"]:
		assert_eq(SeasonHemisphere.of(cid), SeasonHemisphere.SOUTH_AMERICA,
			"%s should be south_america" % cid)
	assert_true(SeasonStart.south_american("BSA"))
	assert_true(SeasonStart.south_american("APD"))
	assert_false(SeasonStart.south_american("PL"))
	assert_eq(SeasonHemisphere.of("ELS"), SeasonHemisphere.NORWAY)


func test_conmebol_prize_settlement_and_idempotency() -> void:
	var season = _fresh("conmebol_prizes")
	assert_gt(MarketPrize.conmebol_group_participation("LIB"), 0)
	assert_gt(MarketPrize.conmebol_win("LIB"), 0)
	assert_gt(MarketPrize.conmebol_champion("LIB"), 0)
	assert_gt(MarketPrize.conmebol_group_participation("SUD"), 0)
	assert_gt(MarketPrize.conmebol_champion("REC"), 0)
	var paid_first := LeaguePrizeSettle.conmebol_round("LIB", "GS", "2026-05-20")
	assert_gt(paid_first, 0, "LIB GS participation should pay clubs")
	var paid_again := LeaguePrizeSettle.conmebol_round("LIB", "GS", "2026-05-20")
	assert_eq(paid_again, 0, "LIB GS participation must not pay twice")
	var win_first := LeaguePrizeSettle.conmebol_win("LIB", "FX-1", "BRA-FLA1", "ARG-CABJ1",
		2, 1, "2026-04-10")
	assert_true(win_first, "LIB GS win bonus should pay once")
	var win_again := LeaguePrizeSettle.conmebol_win("LIB", "FX-1", "BRA-FLA1", "ARG-CABJ1",
		2, 1, "2026-04-10")
	assert_false(win_again, "LIB GS win bonus must not pay twice")
	var check := ConmebolAccessConstraints.scan("prizes", {"enabled": true})
	assert_true(bool(check.get("ok", false)), "C-CONM-09 breached: %s"
		% JSON.stringify(check.get("breaches", [])))


func test_dynamic_entry_plan_includes_cup_winner_and_title_holder_bonus() -> void:
	var season = _fresh("conmebol_plan")
	var tables := CompetitionProjectionConmebol.tables(season)
	var bra_rows: Array = (tables.get("BRA", {}) as Dictionary).get("rows", [])
	assert_gte(bra_rows.size(), 15, "BSA table should have at least 15 clubs")
	var cup_club := str((bra_rows[12] as Dictionary)["club_id"])
	var holder_club := str((bra_rows[14] as Dictionary)["club_id"])
	var planned := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {"BRA": {"club_id": cup_club, "cup_id": "CDB"}},
		"LIB_holder": holder_club,
	})
	var gs_clubs: Array = []
	for row in ((planned["LIB"] as Dictionary)["GS"] as Array):
		gs_clubs.append(str((row as Dictionary)["club_id"]))
	assert_true(gs_clubs.has(cup_club), "CDB winner should enter LIB GS")
	assert_true(gs_clubs.has(holder_club), "LIB title holder should get extra GS berth")
	var proj := CompetitionProjectionConmebol.field(season, "LIB", {
		"cup_winners": {"BRA": {"club_id": cup_club, "cup_id": "CDB"}},
		"LIB_holder": holder_club,
	})
	assert_true(CompetitionProjectionConmebol.has_club(proj, cup_club))
	assert_true(CompetitionProjectionConmebol.has_club(proj, holder_club))
