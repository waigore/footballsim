extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_pyramid")
const SEED := 9090
const SCOTTISH := ["SPL", "SCH"]
const FULL := ["SPL", "SCH", "SL1", "SL2"]
const LOWER_SEED := 9191

var season = null
var lower_season = null
var lower_unfinished_empty := false


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = TestPristineSeasons.create("Scottish Pair", "generated", "fixture_days", SEED, SCOTTISH)
	assert_not_null(season, "the Scottish pair season was not created")
	_install_schedule()


func _install_schedule() -> void:
	for cid in SCOTTISH:
		var rows := ScottishSchedule.build("generated", LeagueRules.template(cid), SEED, cid)
		if season.record.fixtures.install(rows, cid, false):
			FixtureScheduler.settle(season.save)
	season.record.standings.recompute()


func after_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = true
	var state := _gd_tools_get_suite_state()
	var cached: Variant = state.get("lower_season", null)
	if cached != null:
		cached.close()
		state.erase("lower_season")
		state.erase("lower_unfinished_empty")
	if lower_season != null:
		lower_season.close()
		lower_season = null
	if season != null:
		season.close()
		season = null
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func test_the_boot_builds_the_scottish_schedules() -> void:
	var spl := LeagueSeasonBoot.build_fixtures("generated", LeagueRules.template("SPL"), SEED, "SPL")
	assert_eq(spl.size(), 198, "the boot did not build the Premiership pre-split")
	var sch := LeagueSeasonBoot.build_fixtures("generated", LeagueRules.template("SCH"), SEED, "SCH")
	assert_eq(sch.size(), 180, "the boot did not build the Championship")
	assert_eq(int((spl[0] as Dictionary).get("matchday", 0)), 1,
		"the boot schedule has no first matchday")


func test_the_seed_ships_the_scottish_pair() -> void:
	for cid in ["SPL", "SCH", "SL1", "SL2"]:
		var row := PLDatabase.row(
			"SELECT 1 AS n FROM competition WHERE id = ?;", [cid])
		assert_false(row.is_empty(), "the seed carries no %s" % cid)
	assert_eq(PLRepository.shared().club_ids("SPL").size(), 12, "the Premiership is not twelve clubs")
	assert_eq(PLRepository.shared().club_ids("SCH").size(), 10, "the Championship is not ten clubs")
	assert_eq(PLRepository.shared().club_ids("SL1").size(), 10, "League One is not ten clubs")
	assert_eq(PLRepository.shared().club_ids("SL2").size(), 10, "League Two is not ten clubs")
	for cid in ["SPL", "SCH", "SL1", "SL2"]:
		for club_id in PLRepository.shared().club_ids(cid):
			var team := PLRepository.shared().team(str(club_id))
			assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
			assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_tier_graph_chains_scotland() -> void:
	assert_eq(LeagueTiers.chain("Scotland"), ["SPL", "SCH", "SL1", "SL2"],
		"the Scottish chain is wrong")
	assert_eq(LeagueTiers.country_of("SCH"), "Scotland", "the Championship does not read Scotland")
	assert_eq(LeagueTiers.above("SCH"), "SPL", "the Championship's tier above is wrong")
	assert_eq(LeagueTiers.below("SPL"), "SCH", "the Premiership's tier below is wrong")
	assert_eq(LeagueTiers.above("SL1"), "SCH", "League One's tier above is wrong")
	assert_eq(LeagueTiers.below("SL1"), "SL2", "League One's tier below is wrong")
	assert_eq(LeagueTiers.below("SCH"), "SL1", "the Championship's tier below is wrong")
	assert_eq(LeagueTiers.pairs(SCOTTISH), [["SPL", "SCH"]], "the Scottish pair is not one link")
	assert_eq(LeagueTiers.pairs(["SPL", "SCH", "SL1", "SL2"]).size(), 3,
		"the four-tier Scottish pyramid is not three links")


func test_every_scottish_tier_has_its_own_rules_row() -> void:
	var spl := LeagueRules.template("SPL")
	var sch := LeagueRules.template("SCH")
	assert_eq(int(spl["clubs"]), 12, "the Premiership changed size")
	assert_eq(int(spl["matchdays"]), 38, "the Premiership changed matchdays")
	assert_eq(int(spl["split_after"]), 33, "the split point moved")
	assert_eq(int(spl["ucl_places"]), 2, "the Premiership's UCL band changed")
	assert_eq(int(spl["uecl_places"]), 2, "the Premiership's UECL band changed")
	assert_eq(int(spl["relegation_places"]), 1, "the Premiership drops one directly")
	assert_eq(int(spl["relegation_playoff_places"]), 1, "the Premiership play-off band changed")
	assert_eq(int(sch["clubs"]), 10, "the Championship is not ten clubs")
	assert_eq(int(sch["matchdays"]), 36, "the Championship changed matchdays")
	assert_eq(int(sch["promotion_places"]), 1, "the Championship promotes one directly")
	assert_eq(int(sch["promotion_playoff_places"]), 3, "the Championship ladder is not three")
	assert_eq(int(sch["relegation_places"]), 1, "the Championship drops one directly")
	assert_eq(int(sch["relegation_playoff_places"]), 1, "the Championship play-off band is not one")
	assert_eq(int(sch["floor_places"]), 0, "the Championship floor is still closed")
	assert_eq(str(sch["playoff_format"]), "scottish_playoff", "the Championship bracket changed")
	for cid in ["SL1", "SL2"]:
		var lower := LeagueRules.template(cid)
		assert_eq(int(lower["clubs"]), 10, "%s is not ten clubs" % cid)
		assert_eq(int(lower["matchdays"]), 36, "%s changed matchdays" % cid)
		assert_eq(int(lower["promotion_places"]), 1, "%s promotes one directly" % cid)
		assert_eq(int(lower["promotion_playoff_places"]), 3, "%s lost its three play-off places" % cid)
		assert_eq(str(lower["playoff_format"]), "scottish_lower_playoff",
			"%s lost the lower play-off bracket" % cid)
	assert_eq(int(LeagueRules.template("SL1")["relegation_places"]), 1,
		"League One drops one directly")
	assert_eq(int(LeagueRules.template("SL1")["floor_places"]), 0,
		"League One should not have a closed floor")
	assert_eq(int(LeagueRules.template("SL2")["floor_places"]), 1,
		"League Two's closed floor is not one")
	assert_eq(int(LeagueRules.template("SL2")["relegation_places"]), 0,
		"League Two drops a club out of the pyramid")


func test_the_bands_read_each_scottish_tier() -> void:
	var spl := LeagueRules.template("SPL")
	assert_eq(LeagueRules.zone(1, spl), "ucl", "the champion is not in Europe")
	assert_eq(LeagueRules.zone(2, spl), "ucl", "the runner-up lost its UCL band")
	assert_eq(LeagueRules.zone(3, spl), "uecl", "the third is not UECL")
	assert_eq(LeagueRules.zone(4, spl), "uecl", "the fourth is not UECL")
	assert_eq(LeagueRules.zone(11, spl), "barrage", "the eleventh is not in the play-off")
	assert_eq(LeagueRules.zone(12, spl), "relegation", "the twelfth does not go down")
	var sch := LeagueRules.template("SCH")
	assert_eq(LeagueRules.zone(1, sch), "promotion", "the Championship winner does not go up")
	assert_eq(LeagueRules.zone(2, sch), "playoff", "the runner-up is not in the ladder")
	assert_eq(LeagueRules.zone(4, sch), "playoff", "the fourth is not in the ladder")
	assert_eq(LeagueRules.zone(9, sch), "barrage", "the ninth is not in the lower play-off")
	assert_eq(LeagueRules.zone(10, sch), "relegation", "the tenth does not go down")
	for cid in ["SL1", "SL2"]:
		var lower := LeagueRules.template(cid)
		assert_eq(LeagueRules.zone(1, lower), "promotion", "%s winner does not go up" % cid)
		assert_eq(LeagueRules.zone(2, lower), "playoff", "%s runner-up is not in the ladder" % cid)
		assert_eq(LeagueRules.zone(4, lower), "playoff", "%s fourth is not in the ladder" % cid)
		assert_eq(LeagueRules.zone(10, lower), "relegation", "%s tenth is not going down" % cid)
	var sl1 := LeagueRules.template("SL1")
	assert_eq(LeagueRules.zone(9, sl1), "barrage", "League One ninth is not in its play-off")


func test_the_premiership_seed_is_a_triple_round_robin() -> void:
	var rows := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = 'SPL';")
	assert_eq(rows.size(), 198, "the pre-split schedule is not 198 fixtures")
	var pairs := {}
	var homes := {}
	for row in rows:
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := home + "|" + away if home < away else away + "|" + home
		var cell: Dictionary = pairs.get(key, {"home": {}, "total": 0})
		var h: Dictionary = cell["home"]
		h[home] = int(h.get(home, 0)) + 1
		cell["home"] = h
		cell["total"] = int(cell["total"]) + 1
		pairs[key] = cell
		homes[home] = int(homes.get(home, 0)) + 1
	assert_eq(pairs.size(), 66, "the Premiership pairs are not 66")
	for key in pairs.keys():
		var cell: Dictionary = pairs[key]
		assert_eq(int(cell["total"]), 3, "%s does not meet three times" % key)
		var sides: Array = (cell["home"] as Dictionary).values()
		assert_eq(sides.size(), 2, "%s is not two clubs" % key)
		assert_true((int(sides[0]) == 2 and int(sides[1]) == 1) or
			(int(sides[0]) == 1 and int(sides[1]) == 2), "%s is not 2H/1A" % key)
	for club_id in homes.keys():
		assert_true(int(homes[club_id]) == 16 or int(homes[club_id]) == 17,
			"%s is not 16/17 home" % club_id)


func test_the_championship_seed_is_a_quadruple_round_robin() -> void:
	var rows := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = 'SCH';")
	assert_eq(rows.size(), 180, "the Championship schedule is not 180 fixtures")
	var matchdays := {}
	var pairs := {}
	for row in rows:
		matchdays[int(row["matchday"])] = true
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := home + "|" + away if home < away else away + "|" + home
		pairs[key] = int(pairs.get(key, 0)) + 1
	assert_eq(matchdays.size(), 36, "the Championship is not 36 matchdays")
	for key in pairs.keys():
		assert_eq(int(pairs[key]), 4, "%s does not meet four times" % key)


func test_the_split_installs_from_the_locked_table() -> void:
	var rows := PLDatabase.rows(
		"SELECT id FROM league_fixture WHERE competition_id = 'SPL' AND matchday <= 33;")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in rows:
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	assert_true(SplitLock.pre_split_complete(season, "SPL", 33, 198),
		"the pre-split field is not complete")
	assert_true(TwoBandSplit.maybe_apply(season, "SPL"), "the split did not install")
	var lock := TwoBandSplit.locked(season.save, "SPL")
	assert_eq((lock["top"] as Array).size(), 6, "the top half is not six")
	assert_eq((lock["bottom"] as Array).size(), 6, "the bottom half is not six")
	var post := PLDatabase.rows(
		"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = 'SPL' AND matchday > 33;")
	assert_eq(post.size(), 30, "the split is not five rounds of six")
	var matchdays := {}
	var pairs := {}
	for row in post:
		matchdays[int(row["matchday"])] = true
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := home + "|" + away if home < away else away + "|" + home
		var cell: Dictionary = pairs.get(key, {"home": {}, "total": 0})
		var h: Dictionary = cell["home"]
		h[home] = int(h.get(home, 0)) + 1
		cell["home"] = h
		cell["total"] = int(cell["total"]) + 1
		pairs[key] = cell
	assert_eq(matchdays.size(), 5, "the split is not five matchdays")
	for key in pairs.keys():
		var cell: Dictionary = pairs[key]
		assert_false((lock["top"] as Array).has(str(key).split("|")[0]) \
			!= (lock["top"] as Array).has(str(key).split("|")[1]), "a cross-half fixture exists")
		assert_eq(int(cell["total"]), 1, "%s does not meet once after the split" % key)
	TwoBandSplit.settle(season, "SPL")
	season.record.standings.recompute()
	var table = season.record.standings.table("SPL")
	for i in range(6):
		assert_true((lock["top"] as Array).has(str((table[i] as Dictionary)["club_id"])),
			"the top half does not hold position %d" % (i + 1))
	for i in range(6, 12):
		assert_true((lock["bottom"] as Array).has(str((table[i] as Dictionary)["club_id"])),
			"the bottom half does not hold position %d" % (i + 1))
	var top6 := str((lock["top"] as Array)[5])
	var bottom0 := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'SPL';",
		[top6])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'SPL';",
		[bottom0])
	var locked = season.record.standings.table("SPL")
	var sixth := ""
	var seventh := ""
	for i in range(locked.size()):
		if str((locked[i] as Dictionary)["club_id"]) == top6:
			sixth = str(int((locked[i] as Dictionary)["position"]))
		if str((locked[i] as Dictionary)["club_id"]) == bottom0:
			seventh = str(int((locked[i] as Dictionary)["position"]))
	assert_eq(sixth, "6", "the sixth-placed club is not position six")
	assert_eq(seventh, "7", "the seventh-placed club is not position seven")


func test_a_simulated_result_can_install_the_split() -> void:
	TwoBandSplit.clear(season, "SPL")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'SPL' AND matchday > 33;")
	var rows := PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = 'SPL' AND matchday <= 33 "
		+ "ORDER BY matchday, id;")
	var last: Dictionary = rows[rows.size() - 1]
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in rows:
		if str(row["id"]) == str(last["id"]):
			continue
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	LeagueSeasonSim.fixture(season, last)
	assert_true(SplitLock.post_installed(season, "SPL", 33),
		"the last simulated fixture did not install the split")


func test_archive_clear_drops_the_split_lock() -> void:
	TwoBandSplit.clear(season, "SPL")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'SPL' AND matchday > 33;")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = 'SPL' AND matchday <= 33;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	assert_true(TwoBandSplit.maybe_apply(season, "SPL"), "the split did not lock")
	assert_false(TwoBandSplit.locked(season.save, "SPL").is_empty(), "the lock is missing")
	SeasonArchive.clear_live(season)
	assert_true(TwoBandSplit.locked(season.save, "SPL").is_empty(),
		"the archive kept the split lock")


func test_the_split_geometry_catches_a_cross_half_fixture() -> void:
	_install_schedule()
	TwoBandSplit.clear(season, "SPL")
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = 'SPL' AND matchday <= 33;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	assert_true(TwoBandSplit.maybe_apply(season, "SPL"), "the split did not install")
	var lock := TwoBandSplit.locked(season.save, "SPL")
	assert_false(lock.is_empty(), "the split did not lock")
	var clean := SeasonGeometryConstraints.scan("split")
	assert_true(bool(clean.get("ok", false)), "the locked split scanned red")
	assert_eq(GeometryScotlandScopes.breaches().size(), 0,
		"the Scottish split owner breaches the locked split")
	var cross_home := str((lock["top"] as Array)[0])
	var cross_away := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES ('spl-cross', 'SPL', 34, '2027-04-10', '', ?, ?, 'pending', "
		+ "0, 0, '', 0, ?);", [cross_home, cross_away, season.save.season_index()])
	var breached := SeasonGeometryConstraints.scan("split")
	assert_false(bool(breached.get("ok", true)), "a cross-half fixture scanned green")
	assert_true(GeometryScotlandScopes.breaches().size() > 0,
		"the Scottish split owner missed the cross-half fixture")
	var ids: Array = []
	for item in breached.get("breaches", []):
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has(SeasonGeometryConstraints.ID_SPLIT),
		"the cross-half fixture did not report C-GEOM-12")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'spl-cross';")


func test_the_playoff_ladder_settles_and_swaps() -> void:
	_install_schedule()
	TestSeasonMint.mark_finished(season)
	season.record.standings.recompute()
	var bracket := LeaguePlayoffs.build(season, "SCH")
	assert_false(bracket.is_empty(), "the Scottish play-off did not build")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 3, "the ladder is not quarter-final, semi-final and final")
	for round in rounds:
		for tie in (round["ties"] as Array):
			assert_eq((tie["legs"] as Array).size(), 2, "a ladder tie is not two legs")
	var final: Dictionary = ((rounds[2] as Dictionary)["ties"] as Array)[0]
	assert_true(str(final.get("decided_by", "")) != "", "the final carries no tie law")
	season.save.reload()
	var brackets := LeaguePlayoffs.build_all(season)
	var movers := LeaguePyramid.movers(season, brackets)
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 1, "the Scottish pair is not one link")
	var link: Dictionary = links[0]
	assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
		"the Scottish swap is not equal")


func test_the_geometry_scans_the_scottish_pair_clean() -> void:
	_install_schedule()
	var breaches := GeometryPyramidScopes.balance_breaches(season.save.actives)
	assert_eq(breaches.size(), 0, "the Scottish pair scanned with a geometry breach")


var greek_settle_slug := ""
var greek_settle_pristine := ""


func _greek_settle_pair():
	if greek_settle_pristine == "":
		var built = TestPristineSeasons.create("_greece_settle_pristine", "generated",
			"fixture_days", 8126, ["GSL", "GSL2"])
		assert_not_null(built, "the Greek pair was not created")
		greek_settle_slug = built.save.slug
		greek_settle_pristine = "greece_settle.sqlite"
		TestSeasonMint.snapshot(built, SAVE_DIR, greek_settle_pristine)
		built.close()
	var other := TestSeasonMint.restore(SAVE_DIR, greek_settle_slug, greek_settle_pristine)
	assert_not_null(other, "the Greek pair did not reopen")
	TestSeasonMint.mark_finished(other)
	return other


func _restore_scottish() -> void:
	if season == null:
		return
	TestPristineSeasons.set_active(season)
	season.save.ensure_open()
	LeagueSave.current = season.save
	PLRepository.shared().invalidate()
	PLDatabase.invalidate_caches()


func _first_filial(competition_id: String) -> String:
	for club_id in PLRepository.shared().club_ids(competition_id):
		if ReserveBTeams.is_filial(str(club_id)):
			return str(club_id)
	return ""


func test_the_direct_swap_skips_a_reserve_side_and_links_both_tiers() -> void:
	var current = _greek_settle_pair()
	assert_true(LeagueDirectSwap.runs(["GSL", "GSL2"]),
		"the Greek pair is not a direct swap")
	var filial := _first_filial("GSL2")
	assert_true(filial != "", "the seed ships no Super League 2 reserve side")
	PLDatabase.execute(
		"UPDATE league_table SET points = 9999, gf = 99, ga = 0 "
		+ "WHERE club_id = ? AND competition_id = 'GSL2';", [filial])
	var movers := LeagueDirectSwap.build(current)
	var link := _greek_link(movers)
	assert_false(link.is_empty(), "the Greek pair produced no direct link")
	assert_eq(str(link.get("top", "")), "GSL", "the link top is not Super League 1")
	assert_eq((link.get("to_top", []) as Array).size(), 2, "the link does not promote two")
	assert_eq((link.get("to_bottom", []) as Array).size(), 2, "the link does not relegate two")
	assert_false((link.get("to_top", []) as Array).has(filial),
		"a reserve B side took a promotion place")
	current.close()
	_restore_scottish()


func test_settle_swaps_the_tiers_drops_a_filial_and_refills_to_sixteen() -> void:
	var current = _greek_settle_pair()
	GreekSplit.clear(current)
	var filial := _first_filial("GSL2")
	var senior := ReserveBTeams.senior_of(filial)
	var other := ""
	for club_id in PLRepository.shared().club_ids("GSL"):
		if str(club_id) != senior and _first_filial_for(str(club_id)) == "":
			other = str(club_id)
			break
	assert_true(senior != "" and other != "", "no parent or second club was found")
	PLDatabase.execute("UPDATE league_table SET points = 1000, gf = 50, ga = 10 "
		+ "WHERE competition_id = 'GSL';")
	PLDatabase.execute("UPDATE league_table SET points = 0, gf = 0, ga = 999 "
		+ "WHERE club_id = ? AND competition_id = 'GSL';", [senior])
	PLDatabase.execute("UPDATE league_table SET points = 0, gf = 0, ga = 998 "
		+ "WHERE club_id = ? AND competition_id = 'GSL';", [other])
	PLDatabase.execute("UPDATE league_table SET points = 1000, gf = 50, ga = 10 "
		+ "WHERE competition_id = 'GSL2';")
	PLDatabase.execute("UPDATE league_table SET points = 9999, gf = 99, ga = 0 "
		+ "WHERE club_id = ? AND competition_id = 'GSL2';", [filial])
	SeasonGeometryConstraints.assert_on_breach = false
	var payload := SeasonSettle.apply(current)
	SeasonGeometryConstraints.assert_on_breach = true
	assert_false(payload.is_empty(), "the Greek pair did not settle")
	assert_false((payload.get("direct_swap", {}) as Dictionary).get("gre_b_drop", {}).is_empty(),
		"the settle did not record the Greek drop")
	assert_eq(str(PLRepository.competition_of(senior)), "GSL2",
		"the senior did not drop into Super League 2")
	assert_eq(int(PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [filial])
		.get("stub", 0)), 1, "the filial is still a playable club")
	assert_false(PLRepository.shared().club_ids("GSL2").has(filial),
		"the filial is still playable in Super League 2")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = 'GFC' "
		+ "AND member_kind = 'club' AND member_id = ?;", [filial]).get("n", 0)), 0,
		"the dropped filial entered the Greek Cup")
	assert_eq(GreeceBTeams.reason(current.save, filial), "SENIOR ENTERED THE TIER",
		"the dropped filial carries no reason")
	var summary := LeagueSeasonSummary.build(current)
	var stamped := false
	for raw_section in (summary.get("competitions", []) as Array):
		var section: Dictionary = raw_section
		if str(section.get("id", "")) != "GSL2":
			continue
		for raw_row in (section.get("relegated", []) as Array):
			var entry: Dictionary = raw_row
			if str(entry.get("club_id", "")) == filial \
					and str(entry.get("reason", "")) == "SENIOR ENTERED THE TIER":
				stamped = true
	assert_true(stamped, "the season summary did not stamp the dropped filial")
	assert_eq(PLRepository.shared().club_ids("GSL2").size(), 16,
		"Super League 2 did not refill to sixteen clubs")
	assert_eq(PLRepository.shared().club_ids("GSL").size(), 14,
		"Super League 1 is not fourteen clubs")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'GSL2';").get("n", 0)), 16,
		"Super League 2 holds extra club rows after the settle")
	assert_false(PLRepository.shared().club_ids("GSL2").has(filial),
		"a reserve side was pulled back into Super League 2")
	assert_eq(GeometryPyramidScopes.filial_breaches(current.save.actives).size(), 0,
		"the settled Greek pair breaches the filial oracle")
	assert_eq(LeagueGeometryScopes.membership_breaches().size(), 0,
		"the settled Greek pair breaches the membership oracle")
	assert_eq(GeometryPyramidScopes.balance_breaches(current.save.actives).size(), 0,
		"the settled Greek pair breaches the balance oracle")
	current.close()
	_restore_scottish()


func _first_filial_for(senior: String) -> String:
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE reserve_of = ? AND stub = 0;", [senior]):
		return str(row["id"])
	return ""


func _greek_link(movers: Dictionary) -> Dictionary:
	for entry in (movers.get("links", []) as Array):
		if str((entry as Dictionary).get("bottom", "")) == "GSL2":
			return entry
	return {}


func test_the_playoff_and_split_guards_read_their_preconditions() -> void:
	assert_true(LeagueLadderPlayoff.format({"playoff_format": "scottish_playoff"}),
		"the ladder format is not recognised")
	assert_false(LeagueLadderPlayoff.format({"playoff_format": ""}), "an empty format matched")
	assert_false(LeagueLadderPlayoff.runs(season, "SPL", LeagueLadderPlayoff.SCOTTISH),
		"the ladder accepted the Premiership")
	assert_false(LeagueLadderPlayoff.runs(season, "SCH", ""), "an unknown ladder ran")
	assert_true(
		LeagueLadderPlayoff.build(season, "SCH", {"playoff_format": ""}).is_empty(),
		"the ladder ignored the format")
	_install_schedule()
	assert_true(
		LeagueLadderPlayoff.build(season, "SCH", {"playoff_format": "scottish_playoff"}).is_empty(),
		"the ladder ran before the fixtures finished")
	var saved := LeagueSave.current
	LeagueSave.current = null
	assert_eq(GeometrySplitScopes.split_breaches().size(), 0, "a missing save breached")
	LeagueSave.current = saved


func _lower_setup() -> void:
	var state := _gd_tools_get_suite_state()
	var cached: Variant = state.get("lower_season", null)
	if cached != null:
		lower_season = cached
		lower_unfinished_empty = bool(state.get("lower_unfinished_empty", false))
		return
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	lower_season = TestPristineSeasons.create("Scottish Four Tiers", "generated",
		"fixture_days", LOWER_SEED, FULL)
	assert_not_null(lower_season, "the Scottish four-tier season was not created")
	lower_unfinished_empty = ScottishLowerPlayoff.build(lower_season, "SL1",
		lower_season.save.rules_for("SL1")).is_empty()
	TestSeasonMint.mark_finished(lower_season)
	lower_season.record.standings.recompute()
	assert_true(TwoBandSplit.maybe_apply(lower_season, "SPL"), "the Scottish split did not install")
	TestSeasonMint.mark_finished(lower_season)
	lower_season.record.standings.recompute()
	state["lower_season"] = lower_season
	state["lower_unfinished_empty"] = lower_unfinished_empty


func _lower_active():
	if lower_season == null:
		_lower_setup()
	return lower_season


func _lower_set_actives(keep: Array) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for cid in FULL:
		PLDatabase.execute(
			"UPDATE save_competition SET active = ? WHERE competition_id = ?;",
			[1 if keep.has(cid) else 0, str(cid)])
	PLDatabase.transaction("COMMIT;")
	lower_season.save.put_meta("competitions", ",".join(PackedStringArray(keep)))
	lower_season.save.reload()
	lower_season.rules_by = lower_season.save.rules_by
	lower_season.rules = lower_season.save.rules
	lower_season.record.standings.recompute()
	PLRepository.shared().invalidate()


func test_the_lower_pyramid_chains_schedules_brackets_and_guards() -> void:
	var current = _lower_active()
	assert_true(lower_unfinished_empty, "the lower bracket ran before the fixtures finished")
	assert_eq(LeagueTiers.chain("Scotland"), FULL, "the Scottish chain lost a tier")
	assert_eq(LeagueTiers.pairs(FULL).size(), 3, "the Scottish pyramid is not three links")
	assert_eq(LeagueTiers.above("SL1"), "SCH", "League One's tier above is wrong")
	assert_eq(LeagueTiers.below("SL2"), "", "League Two has a tier below it")
	for cid in FULL:
		assert_true(ScottishSchedule.handles(cid), "%s is not on the Scottish schedule" % cid)
	for cid in ["SL1", "SL2"]:
		var rows := LeagueSeasonBoot.build_fixtures("generated", LeagueRules.template(cid),
			LOWER_SEED, cid)
		assert_eq(rows.size(), 180, "%s did not build its quadruple round robin" % cid)
		var matchdays := {}
		var pairs := {}
		for raw in rows:
			var row: Dictionary = raw
			matchdays[int(row["matchday"])] = true
			var home := str(row["home"])
			var away := str(row["away"])
			var key := "%s|%s" % [home, away] if home < away else "%s|%s" % [away, home]
			pairs[key] = int(pairs.get(key, 0)) + 1
		assert_eq(matchdays.size(), 36, "%s is not 36 matchdays" % cid)
		assert_eq(pairs.size(), 45, "%s does not pair all ten clubs" % cid)
		for key in pairs.keys():
			assert_eq(int(pairs[key]), 4, "%s does not meet four times per pair" % cid)
	assert_eq(current.save.actives, FULL, "the save lost a Scottish tier")
	assert_eq(current.record.fixtures.all(-1, "SL1").size(), 180,
		"League One did not build its 36-matchday calendar")
	assert_eq(current.record.fixtures.all(-1, "SL2").size(), 180,
		"League Two did not build its 36-matchday calendar")
	assert_eq(current.record.standings.table("SL1").size(), 10, "League One is not ten clubs")
	assert_eq(current.record.standings.table("SL2").size(), 10, "League Two is not ten clubs")
	assert_eq(GeometryPyramidScopes.balance_breaches(FULL).size(), 0,
		"the Scottish pyramid scanned unbalanced")
	assert_eq(GeometryPyramidScopes.ladder_breaches(FULL).size(), 0,
		"the Scottish pyramid tripped C-GEOM-30")
	var report := SeasonGeometryConstraints.scan("pyramid")
	assert_true(bool(report.get("ok", false)),
		"the Scottish pyramid scan reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(LeaguePlayoffs.bracket_for("scottish_lower_playoff"), "scottish_lower",
		"the lower play-off format is not routed to its bracket")
	_assert_lower_bracket(current, "SL1", "SCH")
	_assert_lower_bracket(current, "SL2", "SL1")
	_assert_lower_bracket_determinism(current)
	_assert_lower_bracket_seed_law(current)
	_assert_lower_projection(current)
	_assert_partial_slices(current)
	_lower_set_actives(FULL)
	assert_true(ScottishLowerPlayoff.runs(current, "SL1"),
		"the lower bracket refused its active tier")
	assert_false(ScottishLowerPlayoff.runs(current, "SPL"),
		"the lower bracket accepted the top tier")
	assert_false(ScottishLowerPlayoff.format({"playoff_format": "scottish_playoff"}),
		"the lower format guard read the Championship ladder")
	assert_false(ScottishLowerPlayoff.format({"playoff_format": ""}),
		"the lower format guard accepted an empty format")
	assert_true(ScottishLowerPlayoff.format({"playoff_format": "scottish_lower_playoff"}),
		"the lower format guard dropped its own format")
	assert_true(ScottishLowerPlayoff.build(null, "SL1",
		{"playoff_format": "scottish_lower_playoff"}).is_empty(),
		"a missing season played the lower bracket")
	assert_true(ScottishLowerPlayoff.build(current, "SL1",
		{"playoff_format": "scottish_playoff"}).is_empty(),
		"the lower bracket ran on another format")


func _assert_lower_bracket(current, lower_id: String, upper_id: String) -> Dictionary:
	var bracket := LeaguePlayoffs.build(current, lower_id)
	assert_false(bracket.is_empty(), "%s played no lower play-off bracket" % lower_id)
	assert_eq(str(bracket["format"]), "scottish_lower_playoff",
		"%s is not on the lower play-off bracket" % lower_id)
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 2, "the lower bracket is not semi-finals and final")
	assert_eq(str((rounds[0] as Dictionary)["name"]), "SEMI-FINALS",
		"the first round is not the semi-finals")
	assert_eq(str((rounds[1] as Dictionary)["name"]), "FINAL", "the second round is not the final")
	var upper_table: Array = current.record.standings.table(upper_id)
	var lower_table: Array = current.record.standings.table(lower_id)
	var seeds: Array = [
		str((upper_table[8] as Dictionary)["club_id"]),
		str((lower_table[1] as Dictionary)["club_id"]),
		str((lower_table[2] as Dictionary)["club_id"]),
		str((lower_table[3] as Dictionary)["club_id"]),
	]
	var semis: Array = rounds[0]["ties"]
	assert_eq(semis.size(), 2, "the lower bracket is not two semi-finals")
	var first: Dictionary = semis[0]
	var second: Dictionary = semis[1]
	assert_eq(str(first["label"]), "SEMI-FINAL 1", "the first semi-final label moved")
	assert_eq(str(first["home"]), seeds[0], "the upper ninth is not seed one")
	assert_eq(str(first["away"]), seeds[3], "the lower fourth is not seed four")
	assert_eq(str((first["legs"] as Array)[0]["home"]), seeds[3],
		"the lower seed does not host the first semi-final's first leg")
	assert_eq(str((first["legs"] as Array)[1]["home"]), seeds[0],
		"the higher seed does not host the first semi-final's second leg")
	assert_eq(str(second["home"]), seeds[1], "the lower second is not seed two")
	assert_eq(str(second["away"]), seeds[2], "the lower third is not seed three")
	assert_eq(str((second["legs"] as Array)[0]["home"]), seeds[2],
		"the lower seed does not host the second semi-final's first leg")
	assert_eq(str((second["legs"] as Array)[1]["home"]), seeds[1],
		"the higher seed does not host the second semi-final's second leg")
	_assert_tie_law(first, seeds[0], seeds[3])
	_assert_tie_law(second, seeds[1], seeds[2])
	var final: Dictionary = (rounds[1]["ties"] as Array)[0]
	var ranks := {}
	for i in range(seeds.size()):
		ranks[str(seeds[i])] = i + 1
	var first_winner := str(first["winner_club_id"])
	var second_winner := str(second["winner_club_id"])
	var high := first_winner
	if int(ranks[second_winner]) < int(ranks[first_winner]):
		high = second_winner
	var low := second_winner if high == first_winner else first_winner
	assert_eq(str(final["home"]), high, "the higher-seeded finalist is not first")
	assert_eq(str(final["away"]), low, "the lower-seeded finalist is not second")
	assert_eq(str((final["legs"] as Array)[1]["home"]), high,
		"the higher seed does not host the final's second leg")
	assert_eq(str((final["legs"] as Array)[0]["home"]), low,
		"the lower seed does not host the final's first leg")
	_assert_tie_law(final, high, low)
	var winner := str(final["winner_club_id"])
	var lower_won: bool = winner != str(seeds[0])
	assert_eq(str(bracket["promoted_club_id"]), winner if lower_won else "",
		"the lower bracket promoted the wrong club")
	assert_eq(str(bracket["relegated_club_id"]), seeds[0] if lower_won else "",
		"the lower bracket relegated the wrong club")
	assert_eq(str(bracket["playoff_winner_club_id"]), winner,
		"the lower bracket named the wrong winner")
	return bracket


func _assert_tie_law(tie: Dictionary, high: String, low: String) -> void:
	var label := str(tie["label"])
	var legs: Array = tie["legs"]
	assert_eq(legs.size(), 2, "%s is not two legs" % label)
	var tally := Vector2i.ZERO
	for raw in legs:
		var leg: Dictionary = raw
		var at_high := str(leg["home"]) == high
		var home := int(leg["home_goals"])
		var away := int(leg["away_goals"])
		tally += Vector2i(home, away) if at_high else Vector2i(away, home)
	var high_goals := int(tie["home_goals"])
	var low_goals := int(tie["away_goals"])
	assert_eq(tally, Vector2i(high_goals, low_goals),
		"%s aggregate does not match its legs" % label)
	var decided := str(tie["decided_by"])
	var pens := Vector2i(int(tie["pens_home"]), int(tie["pens_away"]))
	var winner := str(tie["winner_club_id"])
	assert_true(decided in ["aggregate", "extra time", "penalties"],
		"%s settled in an unknown way %s" % [label, decided])
	var extra := bool(tie["extra_time"])
	if high_goals == low_goals:
		assert_eq(decided, "penalties", "%s drew on aggregate without a shoot-out" % label)
		assert_true(extra, "%s skipped extra time" % label)
		assert_true(pens.x >= 0 and pens.y >= 0, "%s has no shoot-out score" % label)
		assert_eq(winner, high if pens.x > pens.y else low,
			"%s shoot-out named the wrong winner" % label)
	else:
		assert_ne(decided, "penalties", "%s took penalties with a clear aggregate" % label)
		assert_eq(winner, high if high_goals > low_goals else low,
			"%s named the wrong winner" % label)
		assert_eq(extra, decided == "extra time", "%s extra time flag drifted" % label)
		if decided == "extra time":
			var last: Dictionary = legs[legs.size() - 1]
			assert_true(bool(last.get("extra_time", false)),
				"%s does not mark its extra-time leg" % label)
		else:
			assert_eq(decided, "aggregate", "%s named an unknown aggregate result" % label)
		assert_eq(pens, Vector2i(-1, -1), "%s took a shoot-out with a clear aggregate" % label)


func _assert_lower_bracket_determinism(current) -> void:
	var first := LeaguePlayoffs.build(current, "SL1")
	var again := LeaguePlayoffs.build(current, "SL1")
	assert_eq(again["rounds"], first["rounds"], "the lower bracket moved between runs of one seed")
	assert_eq(str(again["winner_club_id"]), str(first["winner_club_id"]),
		"the lower bracket's winner moved between runs of one seed")


func _assert_lower_bracket_seed_law(current) -> void:
	var base := int(current.rng.seed)
	var seen := {}
	for iteration in range(30):
		current.rng.seed = base + iteration * 7919
		var pair: Array = [["SL1", "SCH"], ["SL2", "SL1"]][iteration % 2]
		var bracket := LeaguePlayoffs.build(current, str(pair[0]))
		assert_false(bracket.is_empty(), "seed %d produced no bracket" % iteration)
		var rounds: Array = bracket["rounds"]
		var upper_table: Array = current.record.standings.table(str(pair[1]))
		var lower_table: Array = current.record.standings.table(str(pair[0]))
		var seeds: Array = [
			str((upper_table[8] as Dictionary)["club_id"]),
			str((lower_table[1] as Dictionary)["club_id"]),
			str((lower_table[2] as Dictionary)["club_id"]),
			str((lower_table[3] as Dictionary)["club_id"]),
		]
		for round in rounds:
			for raw_tie in (round as Dictionary)["ties"]:
				var tie: Dictionary = raw_tie
				var sides: Array = [str(tie["home"]), str(tie["away"])]
				assert_true(sides[0] != sides[1], "a tie seats one club twice")
				seen[str(tie["decided_by"])] = true
				_assert_tie_law(tie, sides[0], sides[1])
		var final: Dictionary = ((rounds[1] as Dictionary)["ties"] as Array)[0]
		var winner := str(final["winner_club_id"])
		var lower_won: bool = seeds.has(winner) and winner != str(seeds[0])
		assert_eq(str(bracket["promoted_club_id"]), winner if lower_won else "",
			"seed %d promoted the wrong club" % iteration)
		assert_eq(str(bracket["relegated_club_id"]), seeds[0] if lower_won else "",
			"seed %d relegated the wrong club" % iteration)
	current.rng.seed = base
	assert_true(seen.has("aggregate"), "no seeded tie settled on aggregate")
	assert_true(seen.has("extra time") or seen.has("penalties"),
		"no seeded tie reached extra time")


func _assert_lower_projection(current) -> void:
	assert_eq(CompetitionProjectionDomestic.entry_label(
		current.save.rules_for("SL1")), "SEMI-FINALS",
		"the lower play-off band does not enter at the semi-finals")
	var sl1 := CompetitionProjection.project(current, "SL1")
	assert_true(bool(sl1.get("ok", false)), "the League One projection did not render")
	var rows: Array = sl1.get("rows", [])
	assert_eq(str((rows[0] as Dictionary)["band"]), "promotion", "the League One winner is not up")
	assert_eq(str((rows[1] as Dictionary)["band"]), "playoff",
		"the League One runner-up is not in the bracket")
	assert_true(str((rows[1] as Dictionary)["label"]).contains("SEMI-FINALS"),
		"the League One bracket label lost its entry round")
	assert_eq(str((rows[8] as Dictionary)["band"]), "barrage",
		"the League One ninth is not in the lower play-off")
	assert_eq(str((rows[9] as Dictionary)["band"]), "relegation",
		"the League One tenth is not going down")
	assert_true((sl1.get("notes", []) as Array).has(
		"SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS"),
		"the League One notes lost the lower play-off caption")
	var sl2 := CompetitionProjection.project(current, "SL2")
	var sl2_rows: Array = sl2.get("rows", [])
	assert_eq(str((sl2_rows[9] as Dictionary)["band"]), "relegation",
		"League Two's tenth is not on its closed floor")
	assert_false(bool((sl2_rows[9] as Dictionary).get("provisional", true)),
		"League Two's closed floor should not be provisional")
	assert_true((sl2.get("notes", []) as Array).has("SPFL LEAGUE TWO · CLOSED FLOOR OF 1"),
		"League Two lost its closed-floor note")
	assert_true((sl2.get("notes", []) as Array).has(
		"SPFL LOWER PLAY-OFF · UPPER 9TH v LOWER 2ND–4TH · TWO LEGS"),
		"League Two's notes lost the lower play-off caption")
	assert_true((sl2.get("notes", []) as Array).has(
		"SPFL LOWER PLAY-OFF · LOWER WINNER SWAPS WITH UPPER 9TH"),
		"League Two's notes lost the lower play-off swap note")


func _assert_partial_slices(current) -> void:
	for drop in [["SCH", "SL1", "SL2"], ["SL1", "SL2"], ["SL2"]]:
		var keep: Array = []
		for cid in FULL:
			if not drop.has(cid):
				keep.append(cid)
		_lower_set_actives(keep)
		var active: Array = current.save.actives
		assert_eq(active.size(), 4 - drop.size(), "the slice kept %s" % str(drop))
		if not active.has("SL2"):
			assert_false(ScottishLowerPlayoff.runs(current, "SL2"),
				"the lower bracket accepted an inactive tier")
		assert_eq(LeagueTiers.pairs(active).size(), active.size() - 1,
			"the partial Scottish slice lost a link")
		var brackets := LeaguePlayoffs.build_all(current)
		assert_eq(brackets.has("SL1"), active.has("SL1") and active.has("SCH"),
			"League One's bracket presence drifted in the partial slice")
		assert_eq(brackets.has("SL2"), active.has("SL2") and active.has("SL1"),
			"League Two's bracket presence drifted in the partial slice")
		var movers := LeaguePyramid.movers(current, brackets)
		var links: Array = movers.get("links", [])
		assert_eq(links.size(), active.size() - 1, "the partial slice built an extra link")
		var moves: Array = []
		for raw in links:
			var link: Dictionary = raw
			assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
				"a partial Scottish link is not an equal swap")
			moves.append_array(link["to_top"])
			moves.append_array(link["to_bottom"])
		var deepest := str(active[active.size() - 1])
		var table: Array = current.record.standings.table(deepest)
		var bottom_club := str((table[table.size() - 1] as Dictionary)["club_id"])
		assert_false(moves.has(bottom_club),
			"the deepest active tier's bottom club moved in the partial slice")
		for cid in active:
			assert_eq(PLRepository.shared().club_ids(str(cid)).size(),
				12 if str(cid) == "SPL" else 10,
				"%s changed size in the partial slice" % str(cid))
		if active.has("SCH") and not active.has("SL1"):
			var sch := CompetitionProjection.project(current, "SCH")
			var sch_rows: Array = sch.get("rows", [])
			assert_true(bool((sch_rows[8] as Dictionary).get("provisional", false)),
				"the Championship ninth barrage is not provisional without League One")
			assert_true(bool((sch_rows[9] as Dictionary).get("provisional", false)),
				"the Championship tenth is not provisional without League One")
			assert_true(str((sch_rows[9] as Dictionary)["label"]).contains("LINKED TIER INACTIVE"),
				"the Championship tenth lost its inactive-tier label")


func test_the_four_tier_swap_and_geometry_oracle() -> void:
	var current = _lower_active()
	var brackets := LeaguePlayoffs.build_all(current)
	assert_true(brackets.has("SCH"), "the Championship play-off ladder did not build")
	assert_true(brackets.has("SL1"), "League One's lower bracket did not build")
	assert_true(brackets.has("SL2"), "League Two's lower bracket did not build")
	var movers := LeaguePyramid.movers(current, brackets)
	var links: Array = movers.get("links", [])
	assert_eq(links.size(), 3, "the four-tier swap is not three links")
	for raw in links:
		var link: Dictionary = raw
		assert_eq((link["to_top"] as Array).size(), (link["to_bottom"] as Array).size(),
			"a Scottish link is not an equal swap")
		var bracket: Dictionary = brackets.get(str(link["bottom"]), {})
		var promoted := str(bracket.get("promoted_club_id", ""))
		var relegater := str(bracket.get("relegated_club_id", ""))
		if promoted != "":
			assert_eq((link["to_top"] as Array).size(), 2,
				"%s did not take its automatic and play-off clubs" % str(link["bottom"]))
			assert_true((link["to_top"] as Array).has(promoted),
				"the lower play-off winner did not go up")
			assert_eq((link["to_bottom"] as Array).size(), 2,
				"%s did not drop two clubs" % str(link["top"]))
			assert_true((link["to_bottom"] as Array).has(relegater),
				"the upper ninth did not go down")
		else:
			assert_eq((link["to_top"] as Array).size(), 1,
				"an upper-tier bracket win still cost the lower tier a place")
			assert_eq((link["to_bottom"] as Array).size(), 1,
				"an upper-tier bracket win still relegated a club")
	SeasonSettle.apply(current)
	assert_eq(PLRepository.shared().club_ids("SPL").size(), 12, "the Premiership changed size")
	assert_eq(PLRepository.shared().club_ids("SCH").size(), 10, "the Championship changed size")
	assert_eq(PLRepository.shared().club_ids("SL1").size(), 10, "League One changed size")
	assert_eq(PLRepository.shared().club_ids("SL2").size(), 10, "League Two changed size")
	assert_eq(GeometryPyramidScopes.balance_breaches(current.save.actives).size(), 0,
		"the settled four-tier pyramid scanned unbalanced")
	assert_eq(GeometryPyramidScopes.ladder_breaches(current.save.actives).size(), 0,
		"the settled four-tier pyramid tripped C-GEOM-30")
	PLDatabase.execute(
		"UPDATE league_rules SET promotion_playoff_places = promotion_playoff_places - 1 "
		+ "WHERE competition_id = 'SL1';")
	PLDatabase.invalidate_caches()
	var found := GeometryPyramidScopes.ladder_breaches(FULL)
	assert_eq(found.size(), 1, "the drifted lower play-off reported %d breaches" % found.size())
	assert_eq(str((found[0] as Dictionary).get("id", "")),
		SeasonGeometryConstraints.ID_SCOTTISH_LOWER,
		"the drifted lower play-off reported another predicate")
	var saved_assert := SeasonGeometryConstraints.assert_on_breach
	SeasonGeometryConstraints.assert_on_breach = false
	var report := SeasonGeometryConstraints.scan("pyramid")
	SeasonGeometryConstraints.assert_on_breach = saved_assert
	assert_false(bool(report.get("ok", true)), "the drifted Scottish pyramid scanned green")
