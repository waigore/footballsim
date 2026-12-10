extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_scotland_pyramid")
var CACHE_DIR := TestScratch.dir("cache_test_scotland_pyramid")
const SEED := 9090
const SCOTTISH := ["SPL", "SCH"]

var season: LeagueSeason = null


func before_all() -> void:
	SeasonGeometryConstraints.assert_on_breach = false
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	season = LeagueSeason.create("Scottish Pair", "generated", "fixture_days", SEED, SCOTTISH)
	assert_not_null(season, "the Scottish pair season was not created")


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


func test_the_seed_ships_the_scottish_pair() -> void:
	for cid in SCOTTISH:
		assert_true(PLCompetitions.exists(cid), "the seed carries no %s" % cid)
	assert_eq(int(PLCompetitions.clubs("SPL")), 12, "the Premiership is not twelve clubs")
	assert_eq(int(PLCompetitions.clubs("SCH")), 10, "the Championship is not ten clubs")
	for cid in SCOTTISH:
		for club_id in TeamData.team_ids(cid):
			var team := TeamData.get_team(str(club_id))
			assert_eq((team["starters"] as Array).size(), 11, "%s has no XI" % club_id)
			assert_true(str(team.get("stadium", "")) != "", "%s has no ground" % club_id)


func test_the_tier_graph_chains_scotland() -> void:
	assert_eq(LeagueTiers.chain("Scotland"), ["SPL", "SCH"], "the Scottish chain is wrong")
	assert_eq(LeagueTiers.country_of("SCH"), "Scotland", "the Championship does not read Scotland")
	assert_eq(LeagueTiers.above("SCH"), "SPL", "the Championship's tier above is wrong")
	assert_eq(LeagueTiers.below("SPL"), "SCH", "the Premiership's tier below is wrong")
	assert_eq(LeagueTiers.pairs(SCOTTISH), [["SPL", "SCH"]], "the Scottish pair is not one link")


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
	assert_eq(int(sch["floor_places"]), 2, "the Championship floor band is not two")
	assert_eq(str(sch["playoff_format"]), "scottish_playoff", "the Championship bracket changed")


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
	assert_eq(LeagueRules.zone(9, sch), "relegation", "the ninth is not on the floor")
	assert_eq(LeagueRules.zone(10, sch), "relegation", "the tenth is not on the floor")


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
	var table := season.record.standings.table("SPL")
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
	var locked := season.record.standings.table("SPL")
	var sixth := ""
	var seventh := ""
	for i in range(locked.size()):
		if str((locked[i] as Dictionary)["club_id"]) == top6:
			sixth = str(int((locked[i] as Dictionary)["position"]))
		if str((locked[i] as Dictionary)["club_id"]) == bottom0:
			seventh = str(int((locked[i] as Dictionary)["position"]))
	assert_eq(sixth, "6", "the sixth-placed club is not position six")
	assert_eq(seventh, "7", "the seventh-placed club is not position seven")
	var divide := LeagueTableView._split_divider({"rules": {"split_after": 33}},
		LeagueTableSort.new(), locked)
	assert_true(bool(divide.get("locked", false)), "the locked divider does not read locked")
	assert_eq(str(divide.get("label", "")), "TOP SIX / BOTTOM SIX",
		"the locked divider lost its caption")
	var clean := SeasonGeometryConstraints.scan("split")
	assert_true(bool(clean.get("ok", false)), "the locked split scanned red")
	var cross_home := str((lock["top"] as Array)[0])
	var cross_away := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO league_fixture (id, competition_id, matchday, kickoff, "
		+ "kickoff_time, home_club_id, away_club_id, status, watched, suggested, stage, leg, "
		+ "season_index) VALUES ('spl-cross', 'SPL', 34, '2027-04-10', '', ?, ?, 'pending', "
		+ "0, 0, '', 0, 0);", [cross_home, cross_away])
	var breached := SeasonGeometryConstraints.scan("split")
	assert_false(bool(breached.get("ok", true)), "a cross-half fixture scanned green")
	var ids: Array = []
	for item in breached.get("breaches", []):
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has(SeasonGeometryConstraints.ID_SPLIT),
		"the cross-half fixture did not report C-GEOM-12")
	PLDatabase.execute("DELETE FROM league_fixture WHERE id = 'spl-cross';")


func test_the_split_table_emits_its_divider() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "T%d" % i, "position": i + 1, "played": 0, "won": 0,
			"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0, "club_name": "T%d" % i})
	var items := LeagueTableLayout.rows(rows, {}, {}, {"rules": {"split_after": 33}}, 0.0,
		20.0, 100.0, 6, 18.0, "TOP SIX / BOTTOM SIX", true)
	var dividers: Array = []
	for item in items:
		if str((item as Dictionary).get("kind", "")) == "divider":
			dividers.append(item)
	assert_eq(dividers.size(), 1, "the split table emits no single divider")
	assert_eq(str((dividers[0] as Dictionary).get("label", "")), "TOP SIX / BOTTOM SIX",
		"the locked divider lost its caption")
	assert_eq((dividers[0] as Dictionary).get("rect", Rect2()).position.y, 120.0,
		"the divider is not between the sixth and seventh rows")
	var seventh: Dictionary = items[7]
	assert_eq((seventh.get("rect", Rect2()) as Rect2).position.y, 138.0,
		"the seventh row did not move below the divider")
	var view := {"rules": {"split_after": 33}}
	var split := LeagueTableView._split_divider(view, LeagueTableSort.new(), rows)
	assert_eq(int(split.get("after", -1)), 6, "the default sort lost its divider")
	var sorted := LeagueTableSort.new()
	sorted.key = "points"
	assert_true(LeagueTableView._split_divider(view, sorted, rows).is_empty(),
		"a non-position sort kept the divider")


func test_the_playoff_ladder_settles_and_swaps() -> void:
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
	var actives: Array = season.save.actives
	var breaches := GeometryPyramidScopes.balance_breaches(actives)
	assert_eq(breaches.size(), 0, "the Scottish pair scanned with a geometry breach")
