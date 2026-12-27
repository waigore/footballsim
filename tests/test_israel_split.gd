extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_israel_split")
var CACHE_DIR := TestScratch.dir("cache_test_israel_split")
const SEED := 2569
const PAIR := ["IPL", "IL2"]
const SNAP := "_israel_pair.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	TestIsraelMint.invalidate()
	season = TestIsraelMint.create("Israel Split", SEED, PAIR, false, [], false)
	assert_not_null(season, "the Israeli pair was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	TestIsraelMint.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "israel-pair-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Israeli pair did not restore")
	TestIsraelMint.bind_save(season.save)
	TestIsraelMint.invalidate()


func _ids(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY id;",
			[competition_id]):
		out.append(str(row["id"]))
	return out


func _rank(competition_id: String, order: Array) -> void:
	PLDatabase.execute(
		"UPDATE league_table SET points = 100, gf = 10, ga = 10 WHERE competition_id = ?;",
		[competition_id])
	for i in range(order.size()):
		PLDatabase.execute(
			"UPDATE league_table SET points = ? WHERE club_id = ? AND competition_id = ?;",
			[900 - i, str(order[i]), competition_id])


func _play_to(competition_id: String, last_md: int) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture WHERE competition_id = ? "
			+ "AND matchday <= ? AND status <> 'played';", [competition_id, last_md]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var home_win := home < away
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [2 if home_win else 0, 0 if home_win else 2, str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func _post_rows(competition_id: String, after: int) -> Array:
	return PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > ?;", [competition_id, after])


func _position_of(competition_id: String, club_id: String) -> int:
	for row in season.record.standings.table(competition_id):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func _league_of(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		.get("competition_id", ""))


func _band_fixtures(rows: Array, members: Array) -> Array:
	var out: Array = []
	for raw in rows:
		var row: Dictionary = raw
		if members.has(str(row["home_club_id"])) and members.has(str(row["away_club_id"])):
			out.append(row)
	return out


func test_the_israeli_schedules_build_the_agreed_shapes() -> void:
	_fresh()
	for spec in [["IPL", 182, 26, 13], ["IL2", 240, 30, 15]]:
		var cid := str(spec[0])
		var row := PLDatabase.row(
			"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
			+ "WHERE competition_id = ?;", [cid])
		assert_eq(int(row["n"]), int(spec[1]), "%s is not %d pre-split fixtures" % [cid,
			int(spec[1])])
		assert_eq(int(row["last"]), int(spec[2]), "%s ran past its pre-split matchday" % cid)
		var pairs := {}
		var homes := {}
		var away_sides := {}
		for raw in PLDatabase.rows(
				"SELECT home_club_id, away_club_id FROM league_fixture "
				+ "WHERE competition_id = ?;", [cid]):
			var row2: Dictionary = raw
			var home := str(row2["home_club_id"])
			var away := str(row2["away_club_id"])
			homes[home] = int(homes.get(home, 0)) + 1
			away_sides[away] = int(away_sides.get(away, 0)) + 1
			var key := home + "|" + away if home < away else away + "|" + home
			pairs[key] = int(pairs.get(key, 0)) + 1
		for key in pairs.keys():
			assert_eq(int(pairs[key]), 2, "%s %s does not meet twice" % [cid, str(key)])
		for club_id in _ids(cid):
			assert_eq(int(homes.get(club_id, 0)), int(spec[3]),
				"%s %s does not host %d pre-split matches" % [cid, club_id, int(spec[3])])
			assert_eq(int(away_sides.get(club_id, 0)), int(spec[3]),
				"%s %s does not travel %d times" % [cid, club_id, int(spec[3])])


func test_the_ipl_split_locks_six_and_eight_bands() -> void:
	_fresh()
	_play_to("IPL", 26)
	var before: Array = season.record.standings.table("IPL")
	var points := {}
	for raw in before:
		var row: Dictionary = raw
		points[str(row["club_id"])] = int(row["points"])
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not install")
	assert_false(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split installed twice")
	assert_eq(LeagueStandingsLocks.meta_of("IPL"), "ipl_split_lock",
		"the IPL lock key moved")
	var lock := IsraeliSplit.locked(season.save, "IPL")
	var top: Array = lock["top"]
	var bottom: Array = lock["bottom"]
	assert_eq(top.size(), 6, "the IPL Championship Group is not six")
	assert_eq(bottom.size(), 8, "the IPL Relegation Group is not eight")
	var order: Array = top + bottom
	assert_eq(order.size(), 14, "the IPL bands do not hold fourteen clubs")
	for i in range(14):
		assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
			"place %d moved at the lock" % (i + 1))
		assert_eq(int(season.record.standings.table("IPL")[i]["points"]),
			int(points[str(order[i])]), "place %d lost points at the lock" % (i + 1))
	var post := _post_rows("IPL", 26)
	assert_eq(post.size(), 58, "the IPL split is not 30 + 28 fixtures")
	var top_post := _band_fixtures(post, top)
	var bottom_post := _band_fixtures(post, bottom)
	assert_eq(top_post.size(), 30, "the Championship Group holds %d fixtures, not 30"
		% top_post.size())
	assert_eq(bottom_post.size(), 28, "the Relegation Group holds %d fixtures, not 28"
		% bottom_post.size())
	assert_eq(_matchdays(top_post).size(), 10, "the Championship Group is not ten matchdays")
	assert_eq(_matchdays(bottom_post).size(), 7, "the Relegation Group is not seven matchdays")
	var top_days := _matchdays(top_post)
	var last_bottom := 0
	for md in _matchdays(bottom_post):
		last_bottom = maxi(last_bottom, int(md))
	assert_eq(last_bottom, 33, "the Relegation Group ran past matchday 33")
	assert_eq(int(top_days.max()), 36, "the Championship Group ran past matchday 36")
	assert_eq(GeometryIsraeliScopes.split_breaches().size(), 0,
		"the installed IPL split breached C-GEOM-12")
	var sixth := str(top[5])
	var seventh := str(bottom[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'IPL';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'IPL';",
		[seventh])
	assert_eq(_position_of("IPL", sixth), 6, "a Championship Group club fell below sixth")
	assert_eq(_position_of("IPL", seventh), 7, "a Relegation Group club rose above seventh")


func _matchdays(rows: Array) -> Array:
	var out: Array = []
	for raw in rows:
		var md := int((raw as Dictionary)["matchday"])
		if not out.has(md):
			out.append(md)
	out.sort()
	return out


func test_the_ipl_bands_meet_and_host_as_agreed() -> void:
	_fresh()
	_play_to("IPL", 26)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	var lock := IsraeliSplit.locked(season.save, "IPL")
	var top: Array = lock["top"]
	var bottom: Array = lock["bottom"]
	var post := _post_rows("IPL", 26)
	var top_post := _band_fixtures(post, top)
	var bottom_post := _band_fixtures(post, bottom)
	var top_pairs := {}
	var top_homes := {}
	for raw in top_post:
		var row: Dictionary = raw
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		top_homes[home] = int(top_homes.get(home, 0)) + 1
		var key := home + "|" + away if home < away else away + "|" + home
		top_pairs[key] = int(top_pairs.get(key, 0)) + 1
	for key in top_pairs.keys():
		assert_eq(int(top_pairs[key]), 2,
			"the Championship Group pair %s does not meet twice" % str(key))
	for club_id in top:
		assert_eq(int(top_homes.get(str(club_id), 0)), 5,
			"Championship Group %s does not host five" % str(club_id))
	var rank := {}
	for i in range(bottom.size()):
		rank[str(bottom[i])] = i
	var bottom_pairs := {}
	for raw in bottom_post:
		var row: Dictionary = raw
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var key := home + "|" + away if home < away else away + "|" + home
		bottom_pairs[key] = int(bottom_pairs.get(key, 0)) + 1
		assert_true(int(rank.get(home, 99)) < int(rank.get(away, 99)),
			"the higher-placed Relegation Group club did not host %s v %s" % [home, away])
	for key in bottom_pairs.keys():
		assert_eq(int(bottom_pairs[key]), 1,
			"the Relegation Group pair %s does not meet once" % str(key))
	for raw in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = 'IPL';"):
		var row2: Dictionary = raw
		var home := str(row2["home_club_id"])
		var away := str(row2["away_club_id"])
		var together := top.has(home) == top.has(away)
		var own := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'IPL' "
			+ "AND home_club_id = ? AND away_club_id = ?;", [home, away]).get("n", 0))
		var flipped := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'IPL' "
			+ "AND home_club_id = ? AND away_club_id = ?;", [away, home]).get("n", 0))
		if together and top.has(home):
			assert_eq(own, 2, "%s does not host %s twice across the season" % [home, away])
			assert_eq(flipped, 2, "%s does not host %s twice across the season" % [away, home])
		elif together:
			assert_eq(own + flipped, 3,
				"%s and %s do not meet three times across the season" % [home, away])


func test_the_il2_split_locks_eight_and_eight_bands() -> void:
	_fresh()
	_play_to("IL2", 30)
	var before: Array = season.record.standings.table("IL2")
	var points := {}
	for raw in before:
		var row: Dictionary = raw
		points[str(row["club_id"])] = int(row["points"])
	assert_true(IsraeliSplit.maybe_apply(season, "IL2"), "the IL2 split did not install")
	assert_false(IsraeliSplit.maybe_apply(season, "IL2"), "the IL2 split installed twice")
	assert_eq(LeagueStandingsLocks.meta_of("IL2"), "il2_split_lock",
		"the IL2 lock key moved")
	var lock := IsraeliSplit.locked(season.save, "IL2")
	var top: Array = lock["top"]
	var bottom: Array = lock["bottom"]
	assert_eq(top.size(), 8, "the IL2 Promotion Group is not eight")
	assert_eq(bottom.size(), 8, "the IL2 Relegation Group is not eight")
	for i in range(16):
		var member := str(top[i]) if i < 8 else str(bottom[i - 8])
		assert_eq(member, str((before[i] as Dictionary)["club_id"]),
			"IL2 place %d moved at the lock" % (i + 1))
		assert_eq(int(season.record.standings.table("IL2")[i]["points"]),
			int(points[member]), "IL2 place %d lost points at the lock" % (i + 1))
	var post := _post_rows("IL2", 30)
	assert_eq(post.size(), 56, "the IL2 split is not 28 + 28 fixtures")
	var top_post := _band_fixtures(post, top)
	var bottom_post := _band_fixtures(post, bottom)
	assert_eq(top_post.size(), 28, "the Promotion Group holds %d fixtures, not 28"
		% top_post.size())
	assert_eq(bottom_post.size(), 28, "the IL2 Relegation Group holds %d fixtures, not 28"
		% bottom_post.size())
	assert_eq(_matchdays(top_post).size(), 7, "the Promotion Group is not seven matchdays")
	assert_eq(_matchdays(bottom_post).size(), 7, "the IL2 Relegation Group is not seven")
	var top_rank := {}
	for i in range(top.size()):
		top_rank[str(top[i])] = i
	var bottom_rank := {}
	for i in range(bottom.size()):
		bottom_rank[str(bottom[i])] = i
	for raw in top_post:
		var row2: Dictionary = raw
		assert_true(int(top_rank.get(str(row2["home_club_id"]), 99)) \
			< int(top_rank.get(str(row2["away_club_id"]), 99)),
			"the higher-placed Promotion Group club did not host")
	for raw in bottom_post:
		var row3: Dictionary = raw
		assert_true(int(bottom_rank.get(str(row3["home_club_id"]), 99)) \
			< int(bottom_rank.get(str(row3["away_club_id"]), 99)),
			"the higher-placed IL2 Relegation Group club did not host")
	assert_eq(GeometryIsraeliScopes.split_breaches().size(), 0,
		"the installed IL2 split breached C-GEOM-12")
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'IL2';",
		[str(top[7])])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'IL2';",
		[str(bottom[0])])
	assert_eq(_position_of("IL2", str(top[7])), 8,
		"a Promotion Group club fell below eighth")
	assert_eq(_position_of("IL2", str(bottom[0])), 9,
		"an IL2 Relegation Group club rose above ninth")


func test_the_splits_wait_for_their_matchdays() -> void:
	_fresh()
	_play_to("IPL", 25)
	assert_false(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split locked before M26")
	assert_true(IsraeliSplit.locked(season.save, "IPL").is_empty(), "an IPL lock was written early")
	assert_eq(_post_rows("IPL", 26).size(), 0, "IPL post-split fixtures appeared early")
	_play_to("IPL", 26)
	assert_true(LeagueSplits.maybe_apply_for(season, "IPL"),
		"maybe_apply_for did not install the IPL split")
	assert_eq(_post_rows("IPL", 26).size(), 58, "maybe_apply_for did not install 58 IPL fixtures")
	_play_to("IL2", 29)
	assert_false(IsraeliSplit.maybe_apply(season, "IL2"), "the IL2 split locked before M30")
	assert_eq(_post_rows("IL2", 30).size(), 0, "IL2 post-split fixtures appeared early")
	_play_to("IL2", 30)
	assert_true(LeagueSplits.maybe_apply_for(season, "IL2"),
		"maybe_apply_for did not install the IL2 split")
	assert_eq(_post_rows("IL2", 30).size(), 56, "maybe_apply_for did not install 56 IL2 fixtures")


func test_the_splits_recover_clear_and_settle() -> void:
	_fresh()
	_play_to("IPL", 26)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'IPL' AND matchday > 26;")
	LeagueSplits.recover(season)
	assert_eq(_post_rows("IPL", 26).size(), 58, "reopen did not restore 58 IPL fixtures")
	assert_true(bool(IsraeliSplit.locked(season.save, "IPL").get("settled", false)),
		"reopen did not settle the IPL lock")
	assert_false(LeagueSplits.settle(season), "the IPL lock settled twice")
	TestIsraelMint.archive_clear(season)
	assert_true(IsraeliSplit.locked(season.save, "IPL").is_empty(),
		"the archive kept the IPL lock")


func test_the_split_oracle_catches_a_cross_band_fixture() -> void:
	_fresh()
	_play_to("IPL", 26)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	var lock := IsraeliSplit.locked(season.save, "IPL")
	var row: Dictionary = _post_rows("IPL", 26)[0]
	var home := str(row["home_club_id"])
	var bottom: Array = lock["bottom"]
	var outsider := str(bottom[0]) if (lock["top"] as Array).has(home) else str(
		(lock["top"] as Array)[0])
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = ? WHERE id = ?;",
		[outsider, str(row["id"])])
	var found := GeometryIsraeliScopes.split_breaches()
	var caught := false
	for item in found:
		if str((item as Dictionary).get("id", "")) == "C-GEOM-12":
			caught = true
	assert_true(caught, "a fixture across the IPL groups passed C-GEOM-12")


func test_the_israel_split_plant_trips_c_geom_12() -> void:
	_fresh()
	_play_to("IPL", 26)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	assert_eq(GeometryIsraeliScopes.split_breaches().size(), 0,
		"the clean split scan reported a breach")
	assert_true(TestIsraelMint.apply_geometry_plant("israel_split_cross_band"),
		"the corpus lost its Israel split plant")
	var ids: Array = []
	for item in GeometryIsraeliScopes.split_breaches():
		ids.append(str((item as Dictionary).get("id", "")))
	assert_true(ids.has("C-GEOM-12"), "the planted Israel cross-band fixture was not caught")


func test_the_split_oracle_catches_missing_lock_and_post_fixtures() -> void:
	_fresh()
	_play_to("IPL", 26)
	assert_true(_split_details().has("the IPL field is complete but no group lock was written"),
		"a complete IPL pre-split field without a lock was not reported")
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'IPL' AND matchday > 26;")
	assert_true(_split_details().has("the IPL split is locked but not installed"),
		"a locked IPL split without post fixtures was not reported")
	_fresh()
	_play_to("IPL", 26)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	var lock := IsraeliSplit.locked(season.save, "IPL")
	var top: Array = (lock["top"] as Array).duplicate()
	var bottom: Array = (lock["bottom"] as Array).duplicate()
	top[5] = str(bottom[0])
	lock["top"] = top
	season.save.put_meta("ipl_split_lock", JSON.stringify(lock))
	assert_true(_split_details().has("%s sits in both IPL groups" % str(bottom[0])),
		"an IPL club in both bands was not reported")


func _split_details() -> Array:
	var out: Array = []
	for item in GeometryIsraeliScopes.split_breaches():
		out.append(str((item as Dictionary).get("detail", "")))
	return out


func test_the_israeli_pair_swaps_two_up_and_two_down() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ipl := _ids("IPL")
	var il2 := _ids("IL2")
	_rank("IPL", ipl)
	_rank("IL2", il2)
	var payload := TestIsraelMint.settle_build(season)
	var direct: Dictionary = payload.get("direct_swap", {})
	var links: Array = direct.get("links", [])
	assert_eq(links.size(), 1, "the Israeli pair is not one direct swap link")
	assert_eq(str((links[0] as Dictionary)["top"]), "IPL", "the swap top is not IPL")
	assert_eq(str((links[0] as Dictionary)["bottom"]), "IL2", "the swap bottom is not IL2")
	assert_eq((links[0] as Dictionary)["to_top"], [il2[0], il2[1]],
		"the swap does not promote IL2 1st and 2nd")
	assert_eq((links[0] as Dictionary)["to_bottom"], [ipl[12], ipl[13]],
		"the swap does not relegate IPL 13th and 14th")
	var settled := TestIsraelMint.settle_apply(season)
	assert_false(settled.is_empty(), "the Israeli pair did not settle")
	assert_eq(_league_of(str(il2[0])), "IPL", "IL2 1st did not promote")
	assert_eq(_league_of(str(il2[1])), "IPL", "IL2 2nd did not promote")
	assert_eq(_league_of(str(ipl[12])), "IL2", "IPL 13th did not relegate")
	assert_eq(_league_of(str(ipl[13])), "IL2", "IPL 14th did not relegate")
	assert_eq(_league_of(str(il2[14])), "IL2", "IL2 15th left its closed floor")
	assert_eq(_league_of(str(il2[15])), "IL2", "IL2 16th left its closed floor")
	assert_eq(_ids("IPL").size(), 14, "Ligat Ha'Al changed size")
	assert_eq(_ids("IL2").size(), 16, "Liga Leumit changed size")
	assert_eq(GeometryIsraeliScopes.league_breaches().size(), 0,
		"the swapped Israeli pyramid breaches the membership oracle")
	assert_eq(GeometryIsraeliScopes.pyramid_breaches().size(), 0,
		"the swapped Israeli pyramid breaches the balance oracle")


func test_an_ipl_only_save_swaps_nobody() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	_rank("IPL", _ids("IPL"))
	_rank("IL2", _ids("IL2"))
	season.save.actives = ["IPL"]
	var payload := TestIsraelMint.settle_build(season)
	var direct: Variant = payload.get("direct_swap", {})
	assert_true(not (direct is Dictionary) or (direct as Dictionary).is_empty(),
		"an IPL-only save built a swap link")
	var rules: Dictionary = season.save.rules_for("IPL")
	var outcomes := CompetitionProjectionDomestic.outcomes(season, "IPL", rules,
		season.record.standings.table("IPL"))
	var last_row: Dictionary = {}
	for raw in outcomes:
		var row: Dictionary = raw
		if int(row.get("position", 0)) == 14:
			last_row = row
	assert_eq(str(last_row.get("label", "")), "RELEGATED · LINKED TIER INACTIVE",
		"IPL 14th does not read its linked tier inactive")


func test_the_israeli_season_rolls_over_cleanly() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
	assert_true(IsraeliSplit.maybe_apply(season, "IL2"), "the IL2 split did not lock")
	TestSeasonMint.mark_finished(season)
	assert_eq(season.record.fixtures.unplayed(), 0, "the Israeli season did not finish")
	var payload := TestIsraelMint.settle_apply(season)
	assert_false(payload.is_empty(), "the Israeli season did not settle")
	var archived := TestIsraelMint.archive_write(season, 0)
	assert_gt(int(archived.get("clubs", 0)), 0, "the Israeli archive wrote no clubs")
	var result := TestIsraelMint.rollover_apply(season)
	assert_true(bool(result.get("ok", false)), "the rollover refused the finished season")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	assert_eq(season.save.status(), "in_progress", "season two did not open")
	for cid in PAIR:
		assert_true(IsraeliSplit.locked(season.save, str(cid)).is_empty(),
			"the rollover kept season one's %s lock" % str(cid))
	var ipl := PLDatabase.row(
		"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
		+ "WHERE competition_id = 'IPL';")
	assert_eq(int(ipl["n"]), 182, "season two lost the IPL pre-split field")
	assert_eq(int(ipl["last"]), 26, "season two's IPL calendar ran past matchday 26")
	var il2 := PLDatabase.row(
		"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
		+ "WHERE competition_id = 'IL2';")
	assert_eq(int(il2["n"]), 240, "season two lost the IL2 pre-split field")
	assert_eq(int(il2["last"]), 30, "season two's IL2 calendar ran past matchday 30")


func test_seeded_band_fuzz_agrees_with_the_oracle() -> void:
	for seed in range(SEED, SEED + 6):
		_fresh()
		_play_to("IPL", 26)
		assert_true(IsraeliSplit.maybe_apply(season, "IPL"), "the IPL split did not lock")
		var rng := RandomNumberGenerator.new()
		rng.seed = seed
		var pending: Array = _post_rows("IPL", 26)
		while not pending.is_empty():
			var pick := rng.randi_range(0, pending.size() - 1)
			var row: Dictionary = pending[pick]
			pending.remove_at(pick)
			PLDatabase.execute(
				"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
				+ "WHERE id = ?;", [rng.randi_range(0, 4), rng.randi_range(0, 4), str(row["id"])])
		season.record.standings.recompute()
		assert_eq(GeometryIsraeliScopes.split_breaches().size(), 0,
			"seeded post-split fuzz seed %d breached C-GEOM-12" % seed)
		var table: Array = season.record.standings.table("IPL")
		var lock := IsraeliSplit.locked(season.save, "IPL")
		var top: Array = lock["top"]
		for i in range(6):
			assert_true(top.has(str((table[i] as Dictionary)["club_id"])),
				"seed %d: a Relegation Group club rose into place %d" % [seed, i + 1])
		for i in range(6, 14):
			assert_false(top.has(str((table[i] as Dictionary)["club_id"])),
				"seed %d: a Championship Group club fell to place %d" % [seed, i + 1])
