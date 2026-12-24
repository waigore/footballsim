extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_pyramid")
const SEED := 9090
const SCOTTISH := ["SPL", "SCH"]

var season = null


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
	assert_true(ScottishSplit.pre_split_complete(season), "the pre-split field is not complete")
	assert_true(ScottishSplit.maybe_apply(season), "the split did not install")
	var lock := ScottishSplit.locked(season.save, "SPL")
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
	ScottishSplit.settle(season)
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
	ScottishSplit.clear(season)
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
	assert_true(ScottishSplit.post_installed(season),
		"the last simulated fixture did not install the split")


func test_archive_clear_drops_the_split_lock() -> void:
	ScottishSplit.clear(season)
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
	assert_true(ScottishSplit.maybe_apply(season), "the split did not lock")
	assert_false(ScottishSplit.locked(season.save, "SPL").is_empty(), "the lock is missing")
	SeasonArchive.clear_live(season)
	assert_true(ScottishSplit.locked(season.save, "SPL").is_empty(),
		"the archive kept the split lock")


func test_the_split_geometry_catches_a_cross_half_fixture() -> void:
	_install_schedule()
	ScottishSplit.clear(season)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id FROM league_fixture WHERE competition_id = 'SPL' AND matchday <= 33;"):
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = 2, away_goals = 1 "
			+ "WHERE id = ?;", [str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()
	assert_true(ScottishSplit.maybe_apply(season), "the split did not install")
	var lock := ScottishSplit.locked(season.save, "SPL")
	assert_false(lock.is_empty(), "the split did not lock")
	var clean := SeasonGeometryConstraints.scan("split")
	assert_true(bool(clean.get("ok", false)), "the locked split scanned red")
	var cross_home := str((lock["top"] as Array)[0])
	var cross_away := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES ('spl-cross', 'SPL', 34, '2027-04-10', '', ?, ?, 'pending', "
		+ "0, 0, '', 0, ?);", [cross_home, cross_away, season.save.season_index()])
	var breached := SeasonGeometryConstraints.scan("split")
	assert_false(bool(breached.get("ok", true)), "a cross-half fixture scanned green")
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
