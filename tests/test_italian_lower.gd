extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_italian_lower")
var CACHE_DIR := TestScratch.dir("cache_test_italian_lower")
const SEED := 7319
const CHAIN := ["SA", "SB", "SC3", "SD"]
const PRISTINE := "_pristine.sqlite"
const SETTLED := "_settled.sqlite"

var season = null
var slug := ""


func before_all() -> void:
	TestItalyProbe.allow_breach(false)
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = TestItalyProbe.create_season("Italian Lower", "generated", "fixture_days",
		SEED, CHAIN)
	assert_not_null(season, "the four-tier Italian season was not created")
	slug = season.save.slug
	_finish(season)
	TestSeasonMint.snapshot(season, SAVE_DIR, PRISTINE)
	var settled_payload := TestItalyProbe.settle_apply(season)
	assert_false(settled_payload.is_empty(), "the Italian lower settle returned no payload")
	TestSeasonMint.snapshot(season, SAVE_DIR, SETTLED)
	season.close()
	season = null


func after_all() -> void:
	TestItalyProbe.allow_breach(true)
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _finish(built) -> void:
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', "
		+ "home_goals = CASE WHEN home_club_id < away_club_id THEN 2 ELSE 0 END, "
		+ "away_goals = CASE WHEN away_club_id < home_club_id THEN 2 ELSE 0 END "
		+ "WHERE status <> 'played';")
	built.record.standings.recompute()
	built.save.set_status("complete")
	built.save.reload()


func _snapshot(owner, name: String) -> void:
	TestSeasonMint.snapshot(owner, SAVE_DIR, name)


func _restore(name: String = PRISTINE):
	season = TestSeasonMint.restore(SAVE_DIR, slug, name, season)
	assert_not_null(season, "the %s Italian save did not reopen" % name)
	return season


func _fresh():
	return _restore(PRISTINE)


func _active(cid: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[cid]).get("n", 0))


func _sorted(values: Array) -> Array:
	var out: Array = values.duplicate()
	out.sort()
	return out


func _ids(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		out.append(str((raw as Dictionary)["club_id"]))
	return out


func _groups_match_regional(cid: String, rules: Dictionary) -> void:
	var expected := LeagueGroups.regional_groups(cid, rules)
	var groups := LeagueGroups.groups_of(cid)
	assert_eq(groups.size(), expected.size(), "%s lost a regional group" % cid)
	for i in range(expected.size()):
		var held := _sorted(LeagueGroups.members(cid, str(groups[i])))
		var want := _sorted(expected[i] as Array)
		assert_eq(held, want, "%s group %s does not match its region chunk"
			% [cid, str(groups[i])])


func test_the_four_tier_save_builds_every_group_and_calendar() -> void:
	var current = _fresh()
	assert_eq(_sorted(current.save.competition_ids()), _sorted(CHAIN),
		"the save lost an Italian tier")
	assert_eq(current.record.fixtures.all(-1, "SC3").size(), 1140,
		"Serie C is not 3 x 380 matchdays")
	assert_eq(current.record.fixtures.all(-1, "SD").size(), 2754,
		"Serie D is not 9 x 306 matchdays")
	assert_eq(current.record.standings.table("SC3").size(), 60,
		"the Serie C table is not 60 clubs")
	assert_eq(current.record.standings.table("SD").size(), 162,
		"the Serie D table is not 162 clubs")
	for spec in [["SC3", 3, 20], ["SD", 9, 18]]:
		var cid := str(spec[0])
		assert_eq(LeagueGroups.groups_of(cid).size(), int(spec[1]),
			"%s has the wrong group count" % cid)
		for group in LeagueGroups.groups_of(cid):
			assert_eq(LeagueGroups.members(cid, str(group)).size(), int(spec[2]),
				"%s group %s is the wrong size" % [cid, str(group)])
		_groups_match_regional(cid, current.save.rules_for(cid))
	for group in LeagueGroups.groups_of("SD"):
		var regions := {}
		for club in LeagueGroups.members("SD", str(group)):
			var row := PLDatabase.row("SELECT region FROM club WHERE id = ?;", [str(club)])
			regions[str(row.get("region", ""))] = true
		assert_eq(regions.size(), 1, "SD group %s mixes regions" % str(group))
	var seated := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_seat s JOIN club c ON c.id = s.club_id "
		+ "WHERE c.competition_id IN ('SC3', 'SD') AND c.stub = 0 "
		+ "AND s.state = 'seated' AND s.manager_id <> '';").get("n", 0))
	assert_eq(seated, 222, "the Italian lower tiers did not seat every manager")
	var academies := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_academy a JOIN club c ON c.id = a.club_id "
		+ "WHERE c.competition_id IN ('SC3', 'SD') AND c.stub = 0;").get("n", 0))
	assert_eq(academies, 222, "the Italian lower tiers did not seed every academy")
	current.close()


func test_the_italian_rules_and_u23_eligibility() -> void:
	var current = _fresh()
	var sc3: Dictionary = current.save.rules_for("SC3")
	var sd: Dictionary = current.save.rules_for("SD")
	assert_eq(str(sc3.get("playoff_format", "")), "serie_c_twelve",
		"Serie C is not on the twelve-club play-off")
	assert_eq(int(sc3.get("groups", 0)), 3, "Serie C is not three groups")
	assert_eq(int(sc3.get("playout_places", 0)), 4, "Serie C lost its play-outs")
	assert_eq(int(sd.get("groups", 0)), 9, "Serie D is not nine groups")
	assert_eq(int(sd.get("floor_places", 0)), 2, "Serie D lost its closed floor")
	assert_true(LeagueItalyPyramid.eligible("ITA-ATU1", "SB", "SA"),
		"an U23 with a Serie A parent can reach Serie B")
	assert_false(LeagueItalyPyramid.eligible("ITA-ATU1", "SB", "SB"),
		"an U23 with a Serie B parent reached Serie B")
	assert_false(LeagueItalyPyramid.eligible("ITA-ATU1", "SC3", "SC3"),
		"an U23 shares its parent's Serie C tier")
	assert_true(LeagueItalyPyramid.eligible("ITA-ATU1", "SC3", "SB"),
		"an U23 with a Serie B parent can sit in Serie C")
	assert_false(LeagueItalyPyramid.eligible("ITA-ATU1", "SC3", "SD"),
		"an U23 climbed to Serie C above a Serie D parent")
	assert_false(LeagueItalyPyramid.eligible("ITA-ATU1", "SA", "SA"),
		"an U23 entered Serie A")
	assert_true(LeagueItalyPyramid.eligible("ITA-ALE1", "SB", ""),
		"a senior club is eligible for Serie B")
	assert_true(LeagueItalyPyramid.eligible("ITA-ALE1", "SA", ""),
		"a senior club is eligible for Serie A")
	assert_false(LeagueItalyPyramid.eligible("ITA-ATU1", "SA", "SB"),
		"an U23 reached Serie A with a parent in Serie B")
	var seeds := LeagueItalyLadder.group_seeds(current, "SC3", sc3)
	assert_eq(seeds.size(), 12, "the Serie C bracket did not seed twelve clubs")
	var groups := {}
	for raw in seeds:
		groups[str((raw as Dictionary)["group"])] = true
	assert_eq(groups.size(), 3, "the Serie C seeds did not cover every group")
	assert_true(_ids(seeds).has("ITA-ATU1"),
		"an eligible Serie A U23 missed its play-off seed")
	var blocked := LeagueItalyLadder.group_seeds(current, "SC3", sc3, {"ITA-ATA1": "SB"})
	assert_eq(blocked.size(), 12, "a blocked U23 shrank the Serie C seeding")
	assert_false(_ids(blocked).has("ITA-ATU1"), "a blocked U23 kept its play-off seed")
	assert_true(_ids(blocked).has("ITA-BRE2"),
		"the next eligible Serie C club did not slide into the seed")
	var bracket := TestItalyProbe.playoff_build(current, "SC3")
	assert_false(bracket.is_empty(), "a finished Serie C has no bracket")
	assert_eq(str(bracket["format"]), "serie_c_twelve", "Serie C is on another bracket")
	var rounds: Array = bracket["rounds"]
	assert_eq(rounds.size(), 4, "the Serie C bracket is not four rounds")
	assert_eq(str(rounds[0]["name"]), "ROUND 1", "the first round is not Round 1")
	var first: Array = rounds[0]["ties"]
	assert_eq(first.size(), 4, "Round 1 is not four ties")
	for i in range(4):
		var tie: Dictionary = first[i]
		var high: Dictionary = seeds[4 + i]
		var low: Dictionary = seeds[11 - i]
		assert_eq(str(tie["home"]), str(high["club_id"]), "Round 1 is not seeded high first")
		assert_eq(str(tie["away"]), str(low["club_id"]), "Round 1 is not seeded low second")
		var legs: Array = tie["legs"]
		assert_eq(legs.size(), 2, "a Round 1 tie is not two legs")
		assert_eq(str(legs[0]["home"]), str(tie["away"]),
			"the higher seed did not host the second leg")
		assert_eq(str(legs[1]["home"]), str(tie["home"]),
			"the lower seed did not host the first leg")
		assert_true(str(tie["decided_by"]) in ["aggregate", "extra time", "higher place"],
			"a Round 1 tie went to penalties")
	var qf_in: Array = seeds.slice(0, 4)
	for tie in first:
		qf_in.append(LeagueTie.side(seeds, str((tie as Dictionary)["winner_club_id"])))
	qf_in.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["position"]) < int(b["position"])
	)
	var qf: Array = rounds[1]["ties"]
	assert_eq(qf.size(), 4, "the quarter-finals are not four ties")
	for i in range(4):
		assert_eq(str((qf[i] as Dictionary)["home"]), str((qf_in[i] as Dictionary)["club_id"]),
			"a quarter-final did not pair the highest remaining seed")
		assert_eq(str((qf[i] as Dictionary)["away"]),
			str((qf_in[7 - i] as Dictionary)["club_id"]),
			"a quarter-final did not pair the lowest remaining seed")
	var final: Dictionary = (rounds[3]["ties"] as Array)[0]
	assert_eq((final["legs"] as Array).size(), 2, "the Serie C final is not two legs")
	assert_true(str(bracket["winner_club_id"]) != "", "the Serie C bracket named no winner")
	assert_eq(str(bracket["winner_club_id"]), str(final["winner_club_id"]),
		"the bracket winner is not the final winner")
	assert_eq(bracket.get("promoted", []), [str(final["winner_club_id"])],
		"the Serie C bracket did not promote its winner")
	var again := TestItalyProbe.playoff_build(current, "SC3")
	assert_eq(again["rounds"], bracket["rounds"], "the Serie C bracket moved on one seed")
	current.close()


func test_the_nation_scope_owns_the_italian_pyramid_breaches() -> void:
	for pair in [["SA", "SB"], ["SB", "SC3"], ["SC3", "SD"]]:
		assert_true(GeometryItalyScopes.is_pair(str(pair[0]), str(pair[1])),
			"%s and %s are not an Italian pair" % [str(pair[0]), str(pair[1])])
	for pair in [["SA", "SC3"], ["SA", "SD"], ["SB", "SD"], ["LL2", "LL3"]]:
		assert_false(GeometryItalyScopes.is_pair(str(pair[0]), str(pair[1])),
			"%s and %s were read as an Italian pair" % [str(pair[0]), str(pair[1])])
	assert_eq(GeometryItalyScopes.pyramid_breaches(["SB"]), [],
		"a lone Italian tier reported pyramid breaches")
	var current = _fresh()
	assert_eq(GeometryItalyScopes.pyramid_breaches(current.save.actives), [],
		"the clean four-tier Italian pyramid reported breaches")
	PLDatabase.execute(
		"UPDATE league_rules SET relegation_places = 4 WHERE competition_id = 'SA';")
	var found := GeometryItalyScopes.pyramid_breaches(current.save.actives)
	var ids: Array = []
	for raw in found:
		var row: Dictionary = raw
		ids.append(str(row.get("id", "")))
	assert_true(ids.has("C-GEOM-04"),
		"an unbalanced Serie A drop was not reported under balance: %s" % JSON.stringify(found))
	assert_true(ids.has("C-GEOM-29"),
		"an unbalanced Serie A drop was not reported under Italy: %s" % JSON.stringify(found))
	current.close()


func test_the_sc3_playouts_settle_six_ties() -> void:
	var fresh = _fresh()
	var playouts := LeagueItalyLadder.playouts(fresh)
	assert_eq(playouts.size(), 6, "Serie C did not settle six play-out ties")
	var by_group := {}
	for raw in playouts:
		var tie: Dictionary = raw
		var group := str(tie["group"])
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append(tie)
		var legs: Array = tie["legs"]
		assert_eq(legs.size(), 2, "a Serie C play-out is not two legs")
		assert_eq(str(legs[0]["home"]), str(tie["low_club_id"]),
			"the lower place did not host the first leg")
		assert_eq(str(legs[1]["home"]), str(tie["high_club_id"]),
			"the higher place did not host the second leg")
		assert_true(str(tie["decided_by"]) in ["aggregate", "higher place"],
			"a Serie C play-out went past the aggregate")
		assert_true(str(tie["winner_club_id"]) != str(tie["relegated_club_id"]),
			"a play-out named one club twice")
		assert_false(bool(tie.get("extra_time", false)),
			"a Serie C play-out played extra time")
	assert_eq(by_group.size(), 3, "the play-outs did not cover three groups")
	for group in by_group.keys():
		var ties: Array = by_group[group]
		assert_eq(ties.size(), 2, "a group does not play two play-out ties")
		assert_eq(int((ties[0] as Dictionary)["high_position"]), 16,
			"the first play-out is not 16th v 19th")
		assert_eq(int((ties[0] as Dictionary)["low_position"]), 19,
			"the first play-out is not 16th v 19th")
		assert_eq(int((ties[1] as Dictionary)["high_position"]), 17,
			"the second play-out is not 17th v 18th")
		assert_eq(int((ties[1] as Dictionary)["low_position"]), 18,
			"the second play-out is not 17th v 18th")
	fresh.close()
	var current = _restore(SETTLED)
	var payload := TestItalyProbe.stored_payload(current)
	assert_false(payload.is_empty(), "the settled Italian save lost its payload")
	var stored: Array = payload.get("serie_c_playouts", [])
	assert_eq(stored.size(), 6, "the settle payload lost the Serie C play-outs")
	assert_eq(str((stored[0] as Dictionary)["id"]), str((playouts[0] as Dictionary)["id"]),
		"the settle payload stored another play-out")
	assert_eq(str((stored[0] as Dictionary).get("relegated_club_id", "")),
		str((playouts[0] as Dictionary).get("relegated_club_id", "")),
		"a reloaded play-out changed its relegated club")
	current.close()


func test_the_four_tier_pyramid_swaps_every_pair() -> void:
	var fresh = _fresh()
	var playouts := LeagueItalyLadder.playouts(fresh)
	var sc3_rules: Dictionary = fresh.save.rules_for("SC3")
	var sd_rules: Dictionary = fresh.save.rules_for("SD")
	var parent_tiers := LeagueItalyPyramid.parent_tiers(fresh, CHAIN, playouts)
	var sc3_auto := LeagueItalyPyramid.automatic(fresh, "SC3", sc3_rules, parent_tiers)
	var sc3_winner := str(TestItalyProbe.playoff_build(fresh, "SC3").get("winner_club_id", ""))
	var sd_up := LeagueItalyPyramid.automatic(fresh, "SD", sd_rules, parent_tiers)
	var sb_tie := LeagueSerieB.playout(fresh, "SB", fresh.save.rules_for("SB"))
	var sb_rows: Array = fresh.record.standings.table("SB")
	var sb_down: Array = []
	for i in range(17, 20):
		sb_down.append(str((sb_rows[i] as Dictionary)["club_id"]))
	sb_down.append(str(sb_tie.get("relegated_club_id", "")))
	var sc3_down: Array = []
	for group in LeagueGroups.groups_of("SC3"):
		var table := LeagueGroups.table("SC3", str(group))
		sc3_down.append(str((table[table.size() - 1] as Dictionary)["club_id"]))
	for tie in playouts:
		sc3_down.append(str((tie as Dictionary)["relegated_club_id"]))
	var sb_up: Array = []
	for i in range(2):
		sb_up.append(str((sb_rows[i] as Dictionary)["club_id"]))
	sb_up.append(str(TestItalyProbe.playoff_build(fresh, "SB").get("winner_club_id", "")))
	fresh.close()
	var current = _restore(SETTLED)
	var payload := TestItalyProbe.stored_payload(current)
	assert_false(payload.is_empty(), "the settled four-tier season lost its payload")
	var pyramid: Dictionary = payload.get("pyramid", {})
	assert_true(bool(pyramid.get("applied", false)), "the Italian pyramid was never applied")
	var links: Array = pyramid.get("links", [])
	assert_eq(links.size(), 3, "the four-tier Italian pyramid is not three links")
	var by_top := {}
	for raw in links:
		by_top[str((raw as Dictionary)["top"])] = raw
	var sa_sb: Dictionary = by_top.get("SA", {})
	var sb_sc3: Dictionary = by_top.get("SB", {})
	var sc3_sd: Dictionary = by_top.get("SC3", {})
	assert_eq((sa_sb.get("to_top", []) as Array).size(), 3, "Serie A swaps fewer than three")
	assert_eq((sa_sb.get("to_bottom", []) as Array).size(), 3, "Serie A drops fewer than three")
	assert_eq((sb_sc3.get("to_top", []) as Array).size(), 4, "Serie B does not bring four up")
	assert_eq(_sorted(sb_sc3.get("to_bottom", []) as Array), _sorted(sb_down),
		"Serie B does not send 18-20 and its play-out loser down")
	var expected_sc3_up: Array = sc3_auto.duplicate()
	if sc3_winner != "" and not expected_sc3_up.has(sc3_winner):
		expected_sc3_up.append(sc3_winner)
	assert_eq(_sorted(sb_sc3.get("to_top", []) as Array), _sorted(expected_sc3_up),
		"Serie C does not promote its three winners and the play-off winner")
	assert_eq((sc3_sd.get("to_top", []) as Array).size(), 9, "Serie D does not send nine up")
	assert_eq(_sorted(sc3_sd.get("to_top", []) as Array), _sorted(sd_up),
		"Serie D does not send its nine eligible group winners")
	assert_eq(_sorted(sc3_sd.get("to_bottom", []) as Array), _sorted(sc3_down),
		"Serie C does not relegate its 20ths and six play-out losers")
	assert_eq(_sorted(sa_sb.get("to_top", []) as Array), _sorted(sb_up),
		"Serie B does not promote its two automatic clubs and bracket winner")
	for top in ["SA", "SB", "SC3"]:
		for club in (by_top[top] as Dictionary)["to_top"]:
			assert_eq(TestItalyProbe.competition_of(str(club)), top, "%s did not go up" % club)
		for club in (by_top[top] as Dictionary)["to_bottom"]:
			assert_eq(TestItalyProbe.competition_of(str(club)), TestItalyProbe.tier_below(top),
				"%s did not go down" % club)
	for spec in [["SA", 20], ["SB", 20], ["SC3", 60], ["SD", 162]]:
		assert_eq(_active(str(spec[0])), int(spec[1]),
			"%s changed size after the swaps" % str(spec[0]))
	var u23_sa := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'SA' AND reserve_of <> '' "
		+ "AND stub = 0;").get("n", 0))
	assert_eq(u23_sa, 0, "an Italian U23 entered Serie A")
	var clashes := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.stub = 0 AND c.reserve_of <> '' AND c.competition_id = p.competition_id;"
		+ "").get("n", 0))
	assert_eq(clashes, 0, "an Italian U23 shares its parent's tier after the swaps")
	current.close()


func test_u23_cohabitation_auto_drops_with_replacement() -> void:
	var current = _fresh()
	assert_eq(LeagueItalyPyramid.resolve_filials(current).size(), 0,
		"a clean Italian season auto-dropped an U23")
	PLDatabase.execute("UPDATE club SET competition_id = 'SC3' WHERE id = 'ITA-ATA1';")
	var sa_club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'SC3' AND stub = 0 "
		+ "AND reserve_of = '' AND id <> 'ITA-ATU1' ORDER BY id LIMIT 1;").get("id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'SA' WHERE id = ?;", [sa_club])
	PLDatabase.invalidate_caches()
	var dropped := LeagueItalyPyramid.resolve_filials(current)
	assert_eq(dropped.size(), 1, "the cohabitation did not auto-drop the U23")
	var entry: Dictionary = dropped[0]
	assert_eq(str(entry.get("club", "")), "ITA-ATU1", "the wrong U23 was auto-dropped")
	assert_eq(str(entry.get("from", "")), "SC3", "the drop started in the wrong tier")
	assert_eq(str(entry.get("to", "")), "SD", "the U23 did not drop one tier")
	assert_eq(str(entry.get("reason", "")), "SENIOR ENTERED THE TIER",
		"the drop lost its reason")
	var replacement := str(entry.get("replacement", ""))
	assert_true(replacement != "", "the drop did not promote a replacement")
	assert_eq(TestItalyProbe.competition_of("ITA-ATU1"), "SD", "the U23 stayed in Serie C")
	assert_eq(TestItalyProbe.competition_of(replacement), "SC3",
		"the replacement did not fill Serie C")
	assert_eq(_active("SC3"), 60, "Serie C lost its exact size on the auto-drop")
	assert_eq(_active("SD"), 162, "Serie D lost its exact size on the auto-drop")
	assert_eq(ReserveBTeams.reason_any(current.save, "ITA-ATU1"), "SENIOR ENTERED THE TIER",
		"the save meta lost the U23 drop reason")
	var clashes := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.stub = 0 AND c.reserve_of <> '' AND c.competition_id = p.competition_id;"
		+ "").get("n", 0))
	assert_eq(clashes, 0, "an U23 still shares its parent's tier")
	current.close()
	var second = _fresh()
	PLDatabase.execute("UPDATE club SET competition_id = 'SD' WHERE id = 'ITA-ATU1';")
	var sd_club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'SD' AND stub = 0 ORDER BY id LIMIT 1;"
		).get("id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'SC3' WHERE id = ?;", [sd_club])
	PLDatabase.execute("UPDATE club SET competition_id = 'SD' WHERE id = 'ITA-ATA1';")
	var sa_club2 := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'SD' AND stub = 0 AND id <> ? "
		+ "ORDER BY id LIMIT 1;", [sd_club]).get("id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'SA' WHERE id = ?;", [sa_club2])
	PLDatabase.invalidate_caches()
	var expelled := LeagueItalyPyramid.resolve_filials(second)
	assert_eq(expelled.size(), 1, "the Serie D cohabitation did not expel the U23")
	var expelled_entry: Dictionary = expelled[0]
	var stub := str(expelled_entry.get("activated", ""))
	assert_true(stub != "", "the Serie D expulsion activated no reserve stub")
	var stub_row := PLDatabase.row(
		"SELECT competition_id, stub, reserve_of FROM club WHERE id = ?;", [stub])
	assert_eq(str(stub_row.get("competition_id", "")), "SD",
		"the activated reserve stub is not in Serie D")
	assert_eq(int(stub_row.get("stub", 1)), 0, "the activated reserve stub is still inactive")
	assert_eq(str(stub_row.get("reserve_of", "")), "", "the reserve stub points at a senior")
	var u23_row := PLDatabase.row("SELECT stub FROM club WHERE id = 'ITA-ATU1';")
	assert_eq(int(u23_row.get("stub", 0)), 1, "the expelled U23 stayed active")
	assert_eq(_active("SD"), 162, "Serie D changed size on the reserve expulsion")
	assert_eq(ReserveBTeams.reason_any(second.save, "ITA-ATU1"), "SENIOR ENTERED THE TIER",
		"the Serie D expulsion lost its reason")
	second.close()


func test_two_u23_cohabitations_pick_distinct_replacements() -> void:
	var current = _fresh()
	var pairs := [["ITA-ATA1", "ITA-ATU1"], ["ITA-JUV1", "ITA-JNG1"]]
	for raw in pairs:
		var pair: Array = raw
		PLDatabase.execute("UPDATE club SET competition_id = 'SC3' WHERE id = ?;",
			[str(pair[0])])
		var displaced := str(PLDatabase.row(
			"SELECT id FROM club WHERE competition_id = 'SC3' AND stub = 0 "
			+ "AND reserve_of = '' AND id <> ? ORDER BY id LIMIT 1;", [str(pair[1])]
			).get("id", ""))
		PLDatabase.execute("UPDATE club SET competition_id = 'SA' WHERE id = ?;",
			[displaced])
	PLDatabase.invalidate_caches()
	var dropped := LeagueItalyPyramid.resolve_filials(current)
	assert_eq(dropped.size(), 2, "two cohabitations did not both auto-drop")
	var replacements: Array = []
	for raw in dropped:
		var entry: Dictionary = raw
		assert_eq(str(entry.get("from", "")), "SC3", "a drop started in the wrong tier")
		assert_eq(str(entry.get("to", "")), "SD", "a Serie C U23 did not drop to Serie D")
		replacements.append(str(entry.get("replacement", "")))
	assert_true(replacements[0] != "" and replacements[1] != "",
		"a cohabitation promotion was missing")
	assert_true(replacements[0] != replacements[1],
		"two U23 drops promoted the same replacement twice")
	for raw in replacements:
		assert_eq(TestItalyProbe.competition_of(str(raw)), "SC3",
			"a replacement did not fill Serie C")
	for raw in pairs:
		assert_eq(TestItalyProbe.competition_of(str((raw as Array)[1])), "SD",
			"a cohabiting U23 stayed in Serie C")
	assert_eq(_active("SC3"), 60, "Serie C lost its exact size on two auto-drops")
	assert_eq(_active("SD"), 162, "Serie D lost its exact size on two auto-drops")
	var clashes := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.stub = 0 AND c.reserve_of <> '' AND c.competition_id = p.competition_id;"
		+ "").get("n", 0))
	assert_eq(clashes, 0, "an U23 still shares its parent's tier after two auto-drops")
	current.close()


func test_a_cohabitation_replacement_keeps_its_cup_entries() -> void:
	var current = _fresh()
	for filial in ["ITA-JNG1", "ITA-MIF1", "ITA-INU1"]:
		PLDatabase.execute("UPDATE club SET competition_id = 'SD' WHERE id = ?;",
			[str(filial)])
	PLDatabase.execute("UPDATE club SET competition_id = 'SB' WHERE id = 'ITA-ATU1';")
	PLDatabase.execute("UPDATE club SET competition_id = 'SB' WHERE id = 'ITA-ATA1';")
	PLDatabase.invalidate_caches()
	var entries: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = 'SC3' AND stub = 0 ORDER BY id;"):
		entries.append(["CI", str((row as Dictionary)["id"]), "PR"])
	LeagueMembership.add_roles(entries)
	var dropped := LeagueItalyPyramid.resolve_filials(current)
	assert_eq(dropped.size(), 1, "the Serie B cohabitation did not auto-drop the U23")
	var entry: Dictionary = dropped[0]
	assert_eq(str(entry.get("club", "")), "ITA-ATU1", "the wrong U23 was auto-dropped")
	var replacement := str(entry.get("replacement", ""))
	assert_true(replacement != "", "no Serie C replacement was promoted")
	assert_eq(TestItalyProbe.competition_of("ITA-ATU1"), "SC3",
		"the U23 did not drop into Serie C")
	assert_eq(TestItalyProbe.competition_of(replacement), "SB",
		"the replacement did not fill Serie B")
	var kept := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM competition_member WHERE competition_id = 'CI' "
		+ "AND member_kind = 'club' AND member_id = ?;", [replacement])
	assert_eq(int(kept.get("n", 0)), 1,
		"the promoted replacement lost its Coppa Italia entry")
	current.close()


func test_u23_cohabitation_in_the_deepest_active_tier_expels_the_u23() -> void:
	var current = _fresh()
	current.save.actives = ["SA", "SB", "SC3"]
	PLDatabase.execute("UPDATE club SET competition_id = 'SC3' WHERE id = 'ITA-ATA1';")
	var displaced := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'SC3' AND stub = 0 "
		+ "AND reserve_of = '' AND id <> 'ITA-ATU1' ORDER BY id LIMIT 1;").get("id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'SA' WHERE id = ?;", [displaced])
	PLDatabase.invalidate_caches()
	var dropped := LeagueItalyPyramid.resolve_filials(current)
	assert_eq(dropped.size(), 1, "the three-tier cohabitation did not resolve")
	var entry: Dictionary = dropped[0]
	assert_eq(str(entry.get("club", "")), "ITA-ATU1", "the wrong U23 was expelled")
	assert_eq(str(entry.get("to", "")), "SC3", "the expulsion landed in the wrong tier")
	var stub := str(entry.get("activated", ""))
	assert_true(stub != "", "the deepest active tier activated no reserve stub")
	var stub_row := PLDatabase.row(
		"SELECT competition_id, stub, reserve_of FROM club WHERE id = ?;", [stub])
	assert_eq(str(stub_row.get("competition_id", "")), "SC3",
		"the reserve stub did not fill Serie C")
	assert_eq(int(stub_row.get("stub", 1)), 0, "the reserve stub stayed inactive")
	assert_eq(str(stub_row.get("reserve_of", "")), "", "the reserve stub is a reserve side")
	var u23_row := PLDatabase.row("SELECT stub FROM club WHERE id = 'ITA-ATU1';")
	assert_eq(int(u23_row.get("stub", 0)), 1, "the expelled U23 stayed active")
	assert_eq(_active("SC3"), 60, "Serie C lost its exact size in the three-tier save")
	assert_eq(ReserveBTeams.reason_any(current.save, "ITA-ATU1"), "SENIOR ENTERED THE TIER",
		"the three-tier expulsion lost its reason")
	var clashes := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.stub = 0 AND c.reserve_of <> '' AND c.competition_id = p.competition_id;"
		+ "").get("n", 0))
	assert_eq(clashes, 0, "an U23 still shares its parent's tier in the three-tier save")
	current.close()


func test_live_coppa_pool_selects_four_sc3_clubs() -> void:
	var current = _restore(SETTLED)
	TestItalyProbe.archive_write(current, 0)
	var rows := TestItalyProbe.cup_rows("Italy", 0, {}, {})
	var ci: Array = []
	for raw in rows:
		if str((raw as Dictionary)["comp"]) == "CI":
			ci.append(raw)
	assert_eq(ci.size(), 44, "the Coppa Italia field is not 44 clubs")
	var roles := {}
	var pr_sb := 0
	var pr_sc3 := 0
	var used := {}
	for raw in ci:
		var row: Dictionary = raw
		var role := str(row["role"])
		roles[role] = int(roles.get(role, 0)) + 1
		var club := str(row["club"])
		assert_false(used.has(club), "%s entered the Coppa Italia twice" % club)
		used[club] = true
		var info := PLDatabase.row(
			"SELECT competition_id, reserve_of FROM club WHERE id = ?;", [club])
		assert_eq(str(info.get("reserve_of", "")), "",
			"a reserve side entered the Coppa Italia")
		var cid := str(info.get("competition_id", ""))
		if role == "PR":
			if cid == "SB":
				pr_sb += 1
			elif cid == "SC3":
				pr_sc3 += 1
	assert_eq(roles.get("PR", 0), 8, "the Coppa Italia preliminary round is not eight")
	assert_eq(roles.get("R1", 0), 28, "the Coppa Italia round one is not 28")
	assert_eq(roles.get("R16", 0), 8, "the Coppa Italia round of sixteen is not eight")
	assert_eq(pr_sb, 4, "the preliminary round lost an eligible Serie B club")
	assert_eq(pr_sc3, 4, "the preliminary round lost a live Serie C qualifier")
	var archive := TestItalyProbe.archive_table(0, "SC3")
	assert_eq(archive.size(), 60, "the Serie C archive lost its clubs")
	var groups := {}
	for raw in archive:
		groups[str((raw as Dictionary).get("group_id", ""))] = true
	assert_eq(groups.size(), 3, "the Serie C archive lost its groups")
	for group in groups.keys():
		assert_true(str(group) != "", "a Serie C archive row carries no group")
	current.close()
	var second = _restore(SETTLED)
	TestItalyProbe.archive_write(second, 0)
	PLDatabase.execute("UPDATE club SET competition_id = 'SB' WHERE id = 'ITA-ATU1';")
	var displaced := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'SB' AND stub = 0 AND id <> 'ITA-ATU1' "
		+ "ORDER BY id LIMIT 1;").get("id", ""))
	PLDatabase.execute("UPDATE club SET competition_id = 'SC3' WHERE id = ?;", [displaced])
	PLDatabase.invalidate_caches()
	var adjusted := TestItalyProbe.cup_rows("Italy", 0, {}, {})
	var adjusted_ci: Array = []
	var adjusted_sc3 := 0
	var adjusted_r1_sc3 := 0
	for raw in adjusted:
		var row: Dictionary = raw
		if str(row["comp"]) != "CI":
			continue
		adjusted_ci.append(row)
		var info := PLDatabase.row(
			"SELECT competition_id, reserve_of FROM club WHERE id = ?;", [str(row["club"])])
		assert_eq(str(info.get("reserve_of", "")), "",
			"the U23 in Serie B entered the Coppa Italia")
		if str(info.get("competition_id", "")) == "SC3":
			adjusted_sc3 += 1
			if str(row["role"]) == "R1":
				adjusted_r1_sc3 += 1
	assert_eq(adjusted_ci.size(), 44, "an U23 in Serie B shrank the Coppa Italia field")
	assert_eq(adjusted_sc3, 5, "the next Serie C club did not enter the Coppa Italia")
	assert_eq(adjusted_r1_sc3, 1, "the extra Serie C club did not enter round one")
	second.close()
	var third = _fresh()
	PLDatabase.execute(
		"UPDATE save_competition SET active = 0 WHERE competition_id = 'SC3';")
	var fallback := TestItalyProbe.cup_rows("Italy", -1, {}, {})
	var names: Array = []
	var fallback_count := 0
	for raw in fallback:
		var row: Dictionary = raw
		if str(row["comp"]) != "CI":
			continue
		fallback_count += 1
		if str(row["role"]) == "PR":
			var club := str(row["club"])
			var info := PLDatabase.row(
				"SELECT competition_id, name FROM club WHERE id = ?;", [club])
			if str(info.get("competition_id", "")) == "SC3":
				names.append(str(info.get("name", "")))
	assert_eq(fallback_count, 44, "an inactive Serie C shrank the Coppa Italia field")
	assert_eq(_sorted(names), _sorted(["Catania", "Potenza", "Ravenna", "Union Brescia"]),
		"the inactive Serie C fallback lost its seeded preliminary clubs")
	third.close()


func test_the_rollover_rewrites_the_groups_and_keeps_tiers() -> void:
	var current = _restore(SETTLED)
	var result := TestItalyProbe.rollover_apply(current)
	assert_true(bool(result.get("ok", false)), "the Italian rollover refused the season")
	assert_eq(current.save.season_index(), 1, "the rollover did not open season two")
	for spec in [["SA", 20], ["SB", 20], ["SC3", 60], ["SD", 162]]:
		assert_eq(_active(str(spec[0])), int(spec[1]),
			"%s changed size on rollover" % str(spec[0]))
	assert_eq(current.record.fixtures.all(-1, "SC3").size(), 1140,
		"Serie C lost its next calendar")
	assert_eq(current.record.fixtures.all(-1, "SD").size(), 2754,
		"Serie D lost its next calendar")
	for cid in ["SC3", "SD"]:
		_groups_match_regional(cid, current.save.rules_for(cid))
		for group in LeagueGroups.groups_of(cid):
			for raw in LeagueGroups.members(cid, str(group)):
				var club := str(raw)
				var info := PLDatabase.row(
					"SELECT competition_id, reserve_of FROM club WHERE id = ?;", [club])
				assert_eq(str(info.get("competition_id", "")), cid,
					"%s sits in a %s group but plays elsewhere" % [club, cid])
	var cross := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f "
		+ "JOIN group_member h ON h.competition_id = f.competition_id "
		+ "AND h.club_id = f.home_club_id "
		+ "JOIN group_member a ON a.competition_id = f.competition_id "
		+ "AND a.club_id = f.away_club_id "
		+ "WHERE f.competition_id IN ('SC3', 'SD') AND h.group_id <> a.group_id;"
		).get("n", 0))
	assert_eq(cross, 0, "a next-season group fixture crossed two groups")
	var archived := TestItalyProbe.archive_table(0, "SC3")
	assert_eq(archived.size(), 60, "the Serie C season archive is not 60 clubs")
	var by_group := {}
	for raw in archived:
		var row: Dictionary = raw
		var group := str(row.get("group_id", ""))
		if not by_group.has(group):
			by_group[group] = []
		(by_group[group] as Array).append(int(row.get("position", 0)))
	assert_eq(by_group.size(), 3, "the Serie C archive lost its three groups")
	for group in by_group.keys():
		var positions: Array = by_group[group]
		positions.sort()
		assert_eq(positions.size(), 20, "a Serie C archive group is not 20 clubs")
		assert_eq(int(positions[0]), 1, "a Serie C archive group does not start at first")
		assert_eq(int(positions[positions.size() - 1]), 20,
			"a Serie C archive group does not end at twentieth")
	var sd_archive := TestItalyProbe.archive_table(0, "SD")
	var sd_groups := {}
	for raw in sd_archive:
		var group := str((raw as Dictionary).get("group_id", ""))
		if not sd_groups.has(group):
			sd_groups[group] = 0
		sd_groups[group] = int(sd_groups[group]) + 1
	assert_eq(sd_groups.size(), 9, "the Serie D archive lost its nine groups")
	for group in sd_groups.keys():
		assert_eq(int(sd_groups[group]), 18, "a Serie D archive group is not 18 clubs")
	var u23_sa := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = 'SA' AND reserve_of <> '' "
		+ "AND stub = 0;").get("n", 0))
	assert_eq(u23_sa, 0, "an Italian U23 entered Serie A on rollover")
	var clashes := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club c JOIN club p ON p.id = c.reserve_of "
		+ "WHERE c.stub = 0 AND c.reserve_of <> '' AND c.competition_id = p.competition_id;"
		+ "").get("n", 0))
	assert_eq(clashes, 0, "an Italian U23 shares its parent's tier on rollover")
	for scope in ["league", "pyramid"]:
		var report := TestItalyProbe.geometry_scan(str(scope))
		assert_true(bool(report.get("ok", false)),
			"the rolled Italian %s scan reported %s"
			% [str(scope), JSON.stringify(report.get("breaches"))])
	current.close()


func test_the_projection_matches_the_italian_outcomes_without_writing() -> void:
	var current = _fresh()
	var stamp := PLDatabase.write_stamp
	var sc3_rules: Dictionary = current.save.rules_for("SC3")
	var sc3 := TestItalyProbe.project(current, "SC3")
	assert_true(bool(sc3.get("ok", false)), "Serie C did not project")
	var rows: Array = sc3.get("rows", [])
	assert_eq(rows.size(), 60, "the Serie C projection lost clubs")
	var promoted: Array = []
	var playoff: Array = []
	var playout: Array = []
	var relegated: Array = []
	var u23_band := ""
	for raw in rows:
		var row: Dictionary = raw
		var band := str(row.get("band", ""))
		if band == "promotion":
			promoted.append(str(row["club_id"]))
		elif band == "playoff":
			playoff.append(str(row["club_id"]))
		elif band == "playout":
			playout.append(str(row["club_id"]))
		elif band == "relegation":
			relegated.append(str(row["club_id"]))
		if str(row["club_id"]) == "ITA-ATU1":
			u23_band = str(row.get("label", ""))
	assert_eq(_sorted(promoted), _sorted(LeagueItalyPyramid.automatic(current, "SC3", sc3_rules)),
		"the projection does not match Serie C's automatic promotions")
	assert_eq(_sorted(playoff),
		_sorted(_ids(LeagueItalyLadder.group_seeds(current, "SC3", sc3_rules))),
		"the projection does not match the serie_c_twelve seeds")
	assert_eq(relegated.size(), 3, "the projection does not relegate each Serie C twentieth")
	assert_eq(playout.size(), 12, "the projection does not band every Serie C play-out club")
	var ties := LeagueItalyLadder.playouts(current)
	var tie_clubs: Array = []
	for raw in ties:
		var tie: Dictionary = raw
		tie_clubs.append(str(tie["high_club_id"]))
		tie_clubs.append(str(tie["low_club_id"]))
	assert_eq(_sorted(playout), _sorted(tie_clubs),
		"the projection play-out band does not match the six play-outs")
	assert_true(u23_band.contains("PROMOTION PLAY-OFF"),
		"an eligible Serie A U23 lost its normal projection band")
	var sd_rules: Dictionary = current.save.rules_for("SD")
	var parent_tiers := LeagueItalyPyramid.parent_tiers(current, CHAIN,
		LeagueItalyLadder.playouts(current))
	var sd := TestItalyProbe.project(current, "SD")
	assert_true(bool(sd.get("ok", false)), "Serie D did not project")
	var sd_rows: Array = sd.get("rows", [])
	assert_eq(sd_rows.size(), 162, "the Serie D projection lost clubs")
	var sd_up: Array = []
	var sd_floor: Array = []
	for raw in sd_rows:
		var row: Dictionary = raw
		var band := str(row.get("band", ""))
		if band == "promotion":
			sd_up.append(str(row["club_id"]))
		elif band == "relegation":
			sd_floor.append(str(row["club_id"]))
	assert_eq(_sorted(sd_up),
		_sorted(LeagueItalyPyramid.automatic(current, "SD", sd_rules, parent_tiers)),
		"the projection does not match Serie D's nine group winners")
	assert_eq(sd_floor.size(), 18, "the projection does not band Serie D's closed floor")
	var sb := TestItalyProbe.project(current, "SB")
	assert_true(bool(sb.get("ok", false)), "Serie B did not project")
	var sb_playout := 0
	var sb_relegated := 0
	for raw in sb.get("rows", []):
		var row: Dictionary = raw
		if str(row.get("band", "")) == "playout":
			sb_playout += 1
		elif str(row.get("band", "")) == "relegation":
			sb_relegated += 1
	assert_eq(sb_playout, 2, "the projection lost Serie B's two play-out places")
	assert_eq(sb_relegated, 3, "the projection lost Serie B's three direct relegations")
	assert_eq(PLDatabase.write_stamp, stamp, "the Italian projection wrote to the save")
	PLDatabase.execute("UPDATE club SET competition_id = 'SB' WHERE id = 'ITA-ATA1';")
	PLDatabase.invalidate_caches()
	var blocked := TestItalyProbe.project(current, "SC3")
	var blocked_band := ""
	for raw in blocked.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == "ITA-ATU1":
			blocked_band = str(row.get("band", ""))
	assert_eq(blocked_band, "filial", "a blocked U23 kept a Serie B promotion band")
	current.close()


func test_a_u23_follows_its_promoted_parent_into_serie_b() -> void:
	var current = _fresh()
	var base := LeagueItalyPyramid.base_parent_tiers(current, current.save.actives)
	assert_eq(str(base.get("ITA-ARE1", "")), "SA",
		"Serie B's first automatic club did not move to Serie A")
	assert_eq(str(base.get("ITA-ASC1", "")), "SA",
		"Serie B's second automatic club did not move to Serie A")
	PLDatabase.execute("UPDATE club SET reserve_of = 'ITA-ARE1' WHERE id = 'ITA-ATU1';")
	PLDatabase.invalidate_caches()
	var rules: Dictionary = current.save.rules_for("SC3")
	var seeds := LeagueItalyLadder.group_seeds(current, "SC3", rules)
	assert_true(_ids(seeds).has("ITA-ATU1"),
		"a U23 whose parent wins automatic promotion to Serie A stayed blocked")
	var projected := TestItalyProbe.project(current, "SC3")
	var band := ""
	for raw in projected.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == "ITA-ATU1":
			band = str(row.get("band", ""))
	assert_eq(band, "playoff",
		"the projection still blocked a U23 whose parent wins automatic promotion")
	current.close()


func test_the_projection_scopes_filials_to_their_group() -> void:
	var current = _fresh()
	var sc3 := TestItalyProbe.project(current, "SC3")
	var bands := {}
	for raw in sc3.get("rows", []):
		var row: Dictionary = raw
		bands[str(row["club_id"])] = str(row.get("band", ""))
	assert_eq(str(bands.get("ITA-ATU1", "")), "playoff",
		"the top-five U23 lost its Serie C play-off band")
	for club in ["ITA-INU1", "ITA-JNG1", "ITA-MIF1"]:
		assert_eq(str(bands.get(club, "")), "",
			"an eligible mid-table U23 outside the top five was tagged as a filial skip")
	PLDatabase.execute(
		"UPDATE league_table SET points = points - 1000 "
		+ "WHERE club_id = 'ITA-INU1' AND competition_id = 'SC3';")
	PLDatabase.invalidate_caches()
	var dropped := TestItalyProbe.project(current, "SC3")
	var dropped_band := ""
	for raw in dropped.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == "ITA-INU1":
			dropped_band = str(row.get("band", ""))
	assert_eq(dropped_band, "relegation",
		"a relegated U23 was tagged as a skipped filial instead of relegated")
	current.close()
	var second = _fresh()
	var group := LeagueGroups.group_of("SC3", "ITA-JNG1")
	var table := LeagueGroups.table("SC3", group)
	var cut := int((table[16] as Dictionary).get("points", 0)) - 1
	PLDatabase.execute(
		"UPDATE league_table SET points = ? WHERE club_id = 'ITA-JNG1' "
		+ "AND competition_id = 'SC3';", [cut])
	PLDatabase.invalidate_caches()
	var pouter := TestItalyProbe.project(second, "SC3")
	var pouter_band := ""
	for raw in pouter.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == "ITA-JNG1":
			pouter_band = str(row.get("band", ""))
	assert_eq(pouter_band, "playout",
		"a play-out U23 was tagged as a skipped filial instead of in the play-out")
	second.close()


func test_the_projection_cohabitation_reads_the_tier_above() -> void:
	var current = _fresh()
	var group := LeagueGroups.group_of("SC3", "ITA-ALE1")
	var sc3_table := LeagueGroups.table("SC3", group)
	var senior := str((sc3_table[15] as Dictionary)["club_id"])
	var sd_group := str(LeagueGroups.groups_of("SD")[0])
	var sd_table := LeagueGroups.table("SD", sd_group)
	var filial := str((sd_table[9] as Dictionary)["club_id"])
	PLDatabase.execute("UPDATE club SET reserve_of = ? WHERE id = ?;", [senior, filial])
	PLDatabase.invalidate_caches()
	var sd := TestItalyProbe.project(current, "SD")
	var sd_band := ""
	var sd_label := ""
	for raw in sd.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == filial:
			sd_band = str(row.get("band", ""))
			sd_label = str(row.get("label", ""))
	assert_eq(sd_band, "cohabitation",
		"Serie D did not flag a U23 whose parent sits in the Serie C drop zone")
	assert_eq(sd_label, "COHABITATION DROP", "the Serie D cohabitation lost its label")
	current.close()
	var second = _fresh()
	var sa_table: Array = second.record.standings.table("SA")
	var sa_parent := str((sa_table[15] as Dictionary)["club_id"])
	var sb_table: Array = second.record.standings.table("SB")
	var sb_filial := str((sb_table[9] as Dictionary)["club_id"])
	PLDatabase.execute("UPDATE club SET reserve_of = ? WHERE id = ?;",
		[sa_parent, sb_filial])
	PLDatabase.invalidate_caches()
	var sb := TestItalyProbe.project(second, "SB")
	var sb_band := ""
	for raw in sb.get("rows", []):
		var row: Dictionary = raw
		if str(row["club_id"]) == sb_filial:
			sb_band = str(row.get("band", ""))
	assert_eq(sb_band, "", "Serie B used its own drop zone instead of Serie A's")
	second.close()


func test_the_italian_scope_owner_splits_pyramid_and_cup_checks() -> void:
	assert_true(GeometryItalyScopes.is_pair("SA", "SB"), "Serie A to Serie B is not an Italian pair")
	assert_true(GeometryItalyScopes.is_pair("SB", "SC3"), "Serie B to Serie C is not an Italian pair")
	assert_true(GeometryItalyScopes.is_pair("SC3", "SD"), "Serie C to Serie D is not an Italian pair")
	assert_false(GeometryItalyScopes.is_pair("SA", "SC3"), "Serie A to Serie C was read as a pair")
	assert_false(GeometryItalyScopes.is_pair("SD", "SA"), "Serie D to Serie A was read as a pair")
	var current = _fresh()
	var actives: Array = LeagueGeometryScopes.active_leagues()
	assert_eq(GeometryItalyScopes.pyramid_breaches(actives), [],
		"the clean Italian pyramid owner reported a breach")
	PLDatabase.execute("UPDATE league_rules SET clubs = 19 WHERE competition_id = 'SA';")
	PLDatabase.invalidate_caches()
	var ids: Array = []
	for raw in GeometryItalyScopes.pyramid_breaches(actives):
		ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(ids.has("C-GEOM-29"),
		"the Serie A club-count drift was not reported by the Italian owner")
	current.close()
	var second = _restore(SETTLED)
	TestItalyProbe.archive_write(second, 0)
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = 'CI' AND member_kind = 'club';")
	for raw in TestItalyProbe.cup_rows("Italy", 0, {}, {}):
		var row: Dictionary = raw
		if str(row["comp"]) != "CI":
			continue
		PLDatabase.execute(
			"INSERT OR REPLACE INTO competition_member "
			+ "(competition_id, member_kind, member_id, role) VALUES ('CI', 'club', ?, ?);",
			[str(row["club"]), str(row["role"])])
	PLDatabase.invalidate_caches()
	assert_eq(GeometryItalyScopes.cup_breaches(), [],
		"the clean Coppa Italia owner reported a breach")
	var slot := str(PLDatabase.row(
		"SELECT member_id FROM competition_member WHERE competition_id = 'CI' "
		+ "AND member_kind = 'club' AND role = 'PR' ORDER BY member_id LIMIT 1;").get(
		"member_id", ""))
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = 'CI' AND member_id = ?;",
		[slot])
	PLDatabase.invalidate_caches()
	assert_false(GeometryItalyScopes.cup_breaches().is_empty(),
		"a short Coppa Italia preliminary round was not reported by the Italian owner")
	second.close()
