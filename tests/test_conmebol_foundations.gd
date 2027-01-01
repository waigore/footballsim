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
	var neutral_total := 0
	var arg_total := 0
	var bra_total := 0
	var samples := 0
	var below_eighty := false
	for seed_value in range(1, 61):
		for i in range(16):
			var player_id := "Y%d-ARG-%02d" % [seed_value, i]
			neutral_total += DevelopmentSeed.youth_potential(60, 4, 4, seed_value, player_id)
			arg_total += DevelopmentSeed.youth_potential(60, 4, 4, seed_value, player_id, "Argentina")
			bra_total += DevelopmentSeed.youth_potential(60, 4, 4, seed_value, player_id, "Brazil")
			if DevelopmentSeed.youth_potential(48, 1, 1, seed_value, player_id, "Argentina") < 80:
				below_eighty = true
			samples += 1
	assert_gt(arg_total, neutral_total, "Argentine youth should lift above neutral")
	assert_gt(bra_total, neutral_total, "Brazilian youth should lift above neutral")
	assert_lte(arg_total - neutral_total, samples * 6, "Argentine uplift should stay modest")
	assert_lte(bra_total - neutral_total, samples * 6, "Brazilian uplift should stay modest")
	assert_true(below_eighty, "CONMEBOL youth should be able to land below 80")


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


func _plan_rows(planned: Dictionary, competition_id: String, round_id: String) -> Array:
	var by_round: Dictionary = planned.get(competition_id, {})
	return by_round.get(round_id, []) as Array


func _count_iso(rows: Array, iso: String) -> int:
	var ids := {}
	for row in PLDatabase.rows("SELECT id FROM club WHERE country = ?;", [iso]):
		ids[str(row["id"])] = true
	var n := 0
	for row in rows:
		if ids.has(str((row as Dictionary)["club_id"])):
			n += 1
	return n


func _reason_of(rows: Array, club: String) -> String:
	for row in rows:
		if str((row as Dictionary)["club_id"]) == club:
			return str((row as Dictionary)["reason"])
	return ""


func _assert_distinct_entrants(planned: Dictionary) -> void:
	var seen := {}
	for competition_id in ["LIB", "SUD"]:
		var by_round: Dictionary = planned[competition_id]
		for round_id in by_round.keys():
			for row in (by_round[round_id] as Array):
				var club := str((row as Dictionary)["club_id"])
				assert_false(seen.has(club), "%s entered twice" % club)
				seen[club] = true


func test_a_top_finishing_holder_keeps_its_bonus_berth() -> void:
	var season = _fresh("conmebol_holder_top")
	var tables := CompetitionProjectionConmebol.tables(season)
	var bra_rows: Array = (tables["BRA"] as Dictionary)["rows"]
	var arg_rows: Array = (tables["ARG"] as Dictionary)["rows"]
	var lib_holder := str((bra_rows[0] as Dictionary)["club_id"])
	var sud_holder := str((arg_rows[0] as Dictionary)["club_id"])
	var planned := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": lib_holder, "SUD_holder": sud_holder})
	var gs := _plan_rows(planned, "LIB", "GS")
	assert_eq(gs.size(), 28, "the Libertadores group stage should hold 28 direct entrants")
	assert_eq(_reason_of(gs, lib_holder), "LIB HOLDER")
	assert_eq(_reason_of(gs, sud_holder), "SUD HOLDER")
	assert_eq(_count_iso(gs, "BRA"), 6, "Brazil should hold five domestic places plus the holder")
	assert_eq(_count_iso(gs, "ARG"), 6, "Argentina should hold five domestic places plus the holder")
	assert_eq(_count_iso(_plan_rows(planned, "LIB", "F2"), "BRA"), 2)
	assert_eq(_plan_rows(planned, "LIB", "F2").size(), 13)
	assert_eq(_plan_rows(planned, "LIB", "F1").size(), 6)
	assert_eq(_plan_rows(planned, "SUD", "GS").size(), 12)
	assert_eq(_plan_rows(planned, "SUD", "F1").size(), 32)
	_assert_distinct_entrants(planned)


func test_one_association_holding_both_titles_gets_two_berths() -> void:
	var season = _fresh("conmebol_holder_double")
	var tables := CompetitionProjectionConmebol.tables(season)
	var bra_rows: Array = (tables["BRA"] as Dictionary)["rows"]
	var lib_holder := str((bra_rows[3] as Dictionary)["club_id"])
	var sud_holder := str((bra_rows[9] as Dictionary)["club_id"])
	var planned := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": lib_holder, "SUD_holder": sud_holder})
	var gs := _plan_rows(planned, "LIB", "GS")
	assert_eq(gs.size(), 28)
	assert_eq(_count_iso(gs, "BRA"), 7, "Brazil should gain one berth per title")
	assert_eq(_reason_of(gs, sud_holder), "SUD HOLDER")
	_assert_distinct_entrants(planned)
	var same := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": lib_holder, "SUD_holder": lib_holder})
	assert_eq(_plan_rows(same, "LIB", "GS").size(), 28,
		"a club holding both titles still grants two berths")
	_assert_distinct_entrants(same)


func test_a_stub_nation_holder_and_drifted_roles_rebuild_from_the_ranking() -> void:
	var season = _fresh("conmebol_holder_stub")
	var tables := CompetitionProjectionConmebol.tables(season)
	var bol := PLDatabase.rows(
		"SELECT club_id FROM conmebol_club_ranking WHERE association = 'BOL' "
		+ "ORDER BY score DESC, club_id;")
	assert_eq(bol.size(), 9, "Bolivia should ship nine ranked stubs")
	var f1_club := str((bol[3] as Dictionary)["club_id"])
	PLDatabase.execute(
		"UPDATE competition_member SET role = 'GS' WHERE competition_id = 'LIB' "
		+ "AND member_id = ?;", [f1_club])
	var steady := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": "", "SUD_holder": ""})
	assert_eq(_count_iso(_plan_rows(steady, "LIB", "GS"), "BOL"), 2)
	assert_eq(_count_iso(_plan_rows(steady, "LIB", "F1"), "BOL"), 1,
		"a stub nation should rebuild its frozen rounds, not last season's roles")
	assert_eq(_reason_of(_plan_rows(steady, "LIB", "F1"), f1_club), "CARRIED OVER")
	var holder := str((bol[5] as Dictionary)["club_id"])
	var planned := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": holder, "SUD_holder": ""})
	var gs := _plan_rows(planned, "LIB", "GS")
	assert_eq(_reason_of(gs, holder), "LIB HOLDER")
	assert_eq(_count_iso(gs, "BOL"), 3)
	assert_eq(_count_iso(_plan_rows(planned, "SUD", "F1"), "BOL"), 4,
		"the reserve stub should backfill the holder's Sudamericana place")
	assert_false(CompetitionProjectionConmebol.has_club(_plan_rows(planned, "SUD", "F1"), holder))
	_assert_distinct_entrants(planned)


func test_an_unranked_stub_nation_carries_its_seeded_members() -> void:
	var season = _fresh("conmebol_unranked_stub")
	var tables := CompetitionProjectionConmebol.tables(season)
	var seeded := PLDatabase.rows(
		"SELECT m.member_id, m.role FROM competition_member m JOIN club c ON c.id = m.member_id "
		+ "WHERE m.competition_id = 'LIB' AND m.member_kind = 'club' AND c.country = 'VEN' "
		+ "AND m.role IN ('GS', 'F2', 'F1') ORDER BY m.member_id;")
	assert_false(seeded.is_empty(), "Venezuela should seed Libertadores members")
	PLDatabase.execute("DELETE FROM conmebol_club_ranking WHERE association = 'VEN';")
	var planned := LeagueConmebolEntries.plan(season, tables, {
		"cup_winners": {}, "LIB_holder": "", "SUD_holder": ""})
	for row in seeded:
		var club := str((row as Dictionary)["member_id"])
		assert_eq(_reason_of(_plan_rows(planned, "LIB", str((row as Dictionary)["role"])), club),
			"CARRIED OVER", "an unranked stub nation dropped its seeded member %s" % club)
	assert_eq(CompetitionProjectionConmebol.entries(null), {},
		"a missing season projected CONMEBOL entries")


func test_the_places_check_allows_one_berth_per_recopa_champion() -> void:
	var base := {"BRA": 7, "ARG": 6, "BOL": 4, "CHI": 4, "COL": 4, "ECU": 4,
		"PAR": 4, "PER": 4, "URU": 4, "VEN": 4}
	var double := base.duplicate()
	double["BRA"] = 9
	var ok := ConmebolAccessConstraints.scan("access", {"enabled": true, "field": double,
		"title_holder": {"BRA": 2}})
	assert_true(bool(ok.get("ok", false)), "two Brazilian champions should grant two berths")
	var bad := ConmebolAccessConstraints.scan("access", {"enabled": true, "field": double,
		"title_holder": {"BRA": 1}})
	assert_false(bool(bad.get("ok", true)), "one champion cannot grant two berths")
	_fresh("conmebol_recopa_bonus")
	var live := ConmebolAccessConstraints.scan("access", {"enabled": true})
	assert_true(bool(live.get("ok", false)), "the seeded field should read green: %s"
		% JSON.stringify(live.get("breaches", [])))
