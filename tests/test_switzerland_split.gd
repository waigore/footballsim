extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_switzerland_split")
var CACHE_DIR := TestScratch.dir("cache_test_switzerland_split")
const SEED := 2558
const PAIR := ["SSL", "SCL"]
const SNAP := "_swiss_pair.sqlite"

var season = null
var _restores := 0


func before_all() -> void:
	DirAccess.make_dir_recursive_absolute(SAVE_DIR)
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()
	season = TestSwissMint.create("Swiss Split", SEED, PAIR, false, [], false)
	assert_not_null(season, "the Swiss pair was not created")
	TestSeasonMint.snapshot(season, SAVE_DIR, SNAP)


func after_all() -> void:
	if season != null:
		season.close()
		season = null
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	GreeceSplitHarness.invalidate()


func _clean() -> void:
	if not DirAccess.dir_exists_absolute(SAVE_DIR):
		return
	for name in DirAccess.get_files_at(SAVE_DIR):
		if name.ends_with(".sqlite"):
			DirAccess.remove_absolute(SAVE_DIR.path_join(name))


func _fresh() -> void:
	_restores += 1
	season = TestSeasonMint.restore(SAVE_DIR, "swiss-pair-%d" % _restores, SNAP, season)
	assert_not_null(season, "the Swiss pair did not restore")
	GreeceSplitHarness.bind_save(season.save)
	GreeceSplitHarness.invalidate()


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


func _post_rows(competition_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, matchday FROM league_fixture "
		+ "WHERE competition_id = ? AND matchday > 33;", [competition_id])


func _position_of(competition_id: String, club_id: String) -> int:
	for row in season.record.standings.table(competition_id):
		if str((row as Dictionary)["club_id"]) == club_id:
			return int((row as Dictionary)["position"])
	return -1


func _league_of(club_id: String) -> String:
	return str(PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
		.get("competition_id", ""))


func test_the_swiss_schedules_build_the_agreed_shapes() -> void:
	_fresh()
	var ssl := PLDatabase.row(
		"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
		+ "WHERE competition_id = 'SSL';")
	assert_eq(int(ssl["n"]), 198, "the Super League pre-split field is not 198")
	assert_eq(int(ssl["last"]), 33, "the Super League pre-split ran past matchday 33")
	var scl := PLDatabase.row(
		"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
		+ "WHERE competition_id = 'SCL';")
	assert_eq(int(scl["n"]), 180, "the Challenge League field is not 180")
	assert_eq(int(scl["last"]), 36, "the Challenge League is not 36 matchdays")
	for cid in PAIR:
		var pairs := {}
		var homes := {}
		var days := {}
		for row in PLDatabase.rows(
				"SELECT home_club_id, away_club_id, matchday FROM league_fixture "
				+ "WHERE competition_id = ?;", [cid]):
			var home := str(row["home_club_id"])
			var away := str(row["away_club_id"])
			days[int(row["matchday"])] = true
			homes[home] = int(homes.get(home, 0)) + 1
			var key := home + "|" + away if home < away else away + "|" + home
			var cell: Dictionary = pairs.get(key, {})
			cell[home] = int(cell.get(home, 0)) + 1
			pairs[key] = cell
		var want := 3 if cid == "SSL" else 4
		var want_home: Array = [16, 17] if cid == "SSL" else [18]
		assert_eq(days.size(), 33 if cid == "SSL" else 36,
			"%s is not the agreed matchday count" % cid)
		for key in pairs.keys():
			var cell: Dictionary = pairs[key]
			var sides: Array = key.split("|")
			assert_eq(int(cell.get(sides[0], 0)) + int(cell.get(sides[1], 0)), want,
				"%s %s does not meet %d times" % [cid, str(key), want])
			if cid == "SCL":
				assert_eq(int(cell.get(sides[0], 0)), 2,
					"%s %s is not 2H/2A" % [cid, str(key)])
				assert_eq(int(cell.get(sides[1], 0)), 2,
					"%s %s is not 2H/2A" % [cid, str(key)])
		for club_id in _ids(cid):
			assert_true(want_home.has(int(homes.get(club_id, 0))),
				"%s %s hosts %d" % [cid, club_id, int(homes.get(club_id, 0))])


func test_the_super_league_split_locks_and_rebuilds() -> void:
	_fresh()
	_play_to("SSL", 33)
	var before: Array = season.record.standings.table("SSL")
	var points := {}
	for row in before:
		points[str((row as Dictionary)["club_id"])] = int((row as Dictionary)["points"])
	assert_true(TwoBandSplit.maybe_apply(season, "SSL"), "the Super League split did not install")
	assert_false(TwoBandSplit.maybe_apply(season, "SSL"), "the Super League split installed twice")
	assert_eq(LeagueStandingsLocks.meta_of("SSL"), "ssl_split_lock",
		"the Super League lock key moved")
	var lock := TwoBandSplit.locked(season.save, "SSL")
	var order: Array = (lock["top"] as Array) + (lock["bottom"] as Array)
	assert_eq(lock["top"].size(), 6, "the Championship Group is not six")
	assert_eq(lock["bottom"].size(), 6, "the Relegation Group is not six")
	for i in range(12):
		assert_eq(str(order[i]), str((before[i] as Dictionary)["club_id"]),
			"place %d moved at the lock" % (i + 1))
		assert_eq(int(season.record.standings.table("SSL")[i]["points"]),
			int(points[str(order[i])]), "place %d lost points at the lock" % (i + 1))
	var post := _post_rows("SSL")
	assert_eq(post.size(), 30, "the Super League split is not thirty fixtures")
	var days := {}
	var seen := {}
	for row in post:
		days[int(row["matchday"])] = true
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		assert_eq(lock["top"].has(home), lock["top"].has(away),
			"%s and %s meet across the split" % [home, away])
		var key := home + "|" + away if home < away else away + "|" + home
		seen[key] = int(seen.get(key, 0)) + 1
	assert_eq(days.size(), 5, "the Super League split is not five matchdays")
	for key in seen.keys():
		assert_eq(int(seen[key]), 1, "%s meets %d times after the split"
			% [str(key), int(seen[key])])
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = 'SSL';"):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		var top: Array = lock["top"]
		var together := top.has(home) == top.has(away)
		var flipped := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'SSL' "
			+ "AND home_club_id = ? AND away_club_id = ?;", [away, home]).get("n", 0))
		var own := int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'SSL' "
			+ "AND home_club_id = ? AND away_club_id = ?;", [home, away]).get("n", 0))
		if together:
			assert_eq(own, 2, "%s does not host %s twice across the season" % [home, away])
			assert_eq(flipped, 2, "%s does not host %s twice across the season" % [away, home])
		else:
			assert_eq(own + flipped, 3,
				"%s and %s do not meet three times across the split" % [home, away])
	assert_eq(GeometrySplitScopes.split_breaches().size(), 0,
		"the installed Super League split breached C-GEOM-12")
	assert_eq(GeometrySwissScopes.split_breaches().size(), 0,
		"the Swiss split owner breached C-GEOM-12")
	var sixth := str((lock["top"] as Array)[5])
	var seventh := str((lock["bottom"] as Array)[0])
	PLDatabase.execute(
		"UPDATE league_table SET points = 0 WHERE club_id = ? AND competition_id = 'SSL';",
		[sixth])
	PLDatabase.execute(
		"UPDATE league_table SET points = 999 WHERE club_id = ? AND competition_id = 'SSL';",
		[seventh])
	assert_eq(_position_of("SSL", sixth), 6, "a Championship Group club fell below sixth")
	assert_eq(_position_of("SSL", seventh), 7, "a Relegation Group club rose above seventh")


func test_the_split_waits_for_matchday_33() -> void:
	_fresh()
	_play_to("SSL", 32)
	assert_false(TwoBandSplit.maybe_apply(season, "SSL"), "the split locked before matchday 33")
	assert_true(TwoBandSplit.locked(season.save, "SSL").is_empty(), "a lock was written early")
	assert_eq(_post_rows("SSL").size(), 0, "post-split fixtures appeared early")
	_play_to("SSL", 33)
	assert_true(LeagueSplits.maybe_apply_for(season, "SSL"),
		"maybe_apply_for did not install the split")
	assert_eq(_post_rows("SSL").size(), 30, "maybe_apply_for did not install thirty fixtures")


func test_the_split_recovers_from_the_lock_and_clears_on_archive() -> void:
	_fresh()
	_play_to("SSL", 33)
	assert_true(TwoBandSplit.maybe_apply(season, "SSL"), "the Super League split did not lock")
	PLDatabase.execute(
		"DELETE FROM league_fixture WHERE competition_id = 'SSL' AND matchday > 33;")
	LeagueSplits.recover(season)
	assert_eq(_post_rows("SSL").size(), 30, "reopen did not restore thirty fixtures")
	assert_true(bool(TwoBandSplit.locked(season.save, "SSL").get("settled", false)),
		"reopen did not settle the lock")
	TestSwissMint.archive_clear(season)
	assert_true(TwoBandSplit.locked(season.save, "SSL").is_empty(),
		"the archive kept the Super League lock")


func test_the_split_oracle_catches_a_cross_band_fixture() -> void:
	_fresh()
	_play_to("SSL", 33)
	assert_true(TwoBandSplit.maybe_apply(season, "SSL"), "the Super League split did not lock")
	var lock := TwoBandSplit.locked(season.save, "SSL")
	var row: Dictionary = _post_rows("SSL")[0]
	var outsider := str((lock["bottom"] as Array)[0]) \
		if (lock["top"] as Array).has(str(row["home_club_id"])) else str((lock["top"] as Array)[0])
	PLDatabase.execute("UPDATE league_fixture SET away_club_id = ? WHERE id = ?;",
		[outsider, str(row["id"])])
	assert_true(GeometrySplitScopes.split_breaches().size() > 0,
		"a fixture across the Swiss groups passed the oracle")
	assert_true(GeometrySwissScopes.split_breaches().size() > 0,
		"the Swiss split owner missed a fixture across the groups")


func test_the_tiebreak_counts_away_games_in_direct_encounters() -> void:
	_fresh()
	var fixture := PLDatabase.row(
		"SELECT id, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE competition_id = 'SSL' ORDER BY id LIMIT 1;")
	var home := str(fixture["home_club_id"])
	var away := str(fixture["away_club_id"])
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 1 "
		+ "WHERE id = ?;", [str(fixture["id"])])
	var rules: Dictionary = season.save.rules_for("SSL")
	var mini := LadderTiebreak.mini_table("SSL", [{"club_id": home}, {"club_id": away}], rules)
	assert_eq(int(mini[home]["away_games"]), 0, "the home club counted an away game")
	assert_eq(int(mini[away]["away_games"]), 1, "the away club lost its away game count")
	assert_eq(LadderTiebreak.value("h2h_away_games", {"club_id": away},
		{"mini": mini}), 1.0, "the away-games tiebreak token reads zero")
	var picked := CompetitionProjectionTiebreakers.pick("SSL", rules)
	assert_true(picked.has("AWAY GAMES IN DIRECT ENCOUNTERS"),
		"the projection does not name away games in direct encounters")


func test_the_barrage_plays_eleventh_against_second_over_two_legs() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ssl := _ids("SSL")
	var scl := _ids("SCL")
	_rank("SSL", ssl)
	_rank("SCL", scl)
	assert_true(SwissBarrage.format(season.save.rules_for("SCL")), "the Barrage format is unknown")
	var settle := TestSwissMint.settle_build(season)
	var bracket: Variant = (settle.get("playoffs", {}) as Dictionary).get("SCL", {})
	assert_true(bracket is Dictionary and not (bracket as Dictionary).is_empty(),
		"the Swiss Barrage did not build")
	assert_eq(str(bracket.get("format", "")), SwissBarrage.FORMAT, "the bracket lost its format")
	var tie: Dictionary = (bracket["rounds"][0]["ties"] as Array)[0]
	var eleventh := str(ssl[10])
	var second := str(scl[1])
	assert_eq(str(tie["home"]), eleventh, "the Barrage is not SSL 11th against SCL 2nd")
	assert_eq(str(tie["away"]), second, "the Barrage is not SSL 11th against SCL 2nd")
	var legs: Array = tie["legs"]
	assert_eq(legs.size(), 2, "the Barrage is not two legs")
	assert_eq(str(legs[0]["home"]), second, "the SCL 2nd did not host leg one")
	assert_eq(str(legs[1]["home"]), eleventh, "the SSL 11th did not host leg two")
	var winner := str(tie["winner_club_id"])
	var promoted: Array = bracket["promoted_club_ids"]
	var relegated: Array = bracket["relegated_club_ids"]
	if winner == second:
		assert_eq(promoted, [second], "the lower winner did not promote the SCL 2nd")
		assert_eq(relegated, [eleventh], "the lower winner did not relegate the SSL 11th")
		assert_eq(str(bracket["promoted_club_id"]), second, "the single promoted id is wrong")
		assert_eq(str(bracket["relegated_club_id"]), eleventh, "the single relegated id is wrong")
	else:
		assert_eq(winner, eleventh, "the Barrage winner is not one of the two clubs")
		assert_eq(promoted, [], "an upper-tier Barrage win promoted a club")
		assert_eq(relegated, [], "an upper-tier Barrage win relegated a club")
	var links: Array = (settle.get("pyramid", {}) as Dictionary).get("links", [])
	assert_eq(links.size(), 1, "the Swiss pair is not one link")
	assert_eq((links[0]["to_top"] as Array).size(), (links[0]["to_bottom"] as Array).size(),
		"the Swiss Barrage swap is not equal")
	var expected := 2 if winner == second else 1
	assert_eq((links[0]["to_top"] as Array).size(), expected,
		"the Swiss Barrage branch moved the wrong number of clubs")
	assert_eq(GeometryPyramidScopes.balance_breaches(season.save.actives).size(), 0,
		"the Swiss pair breaches the balance check")


func test_the_barrage_settles_and_moves_equal_sizes() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ssl := _ids("SSL")
	var scl := _ids("SCL")
	_rank("SSL", ssl)
	_rank("SCL", scl)
	var payload := TestSwissMint.settle_apply(season)
	assert_false(payload.is_empty(), "the Swiss pair did not settle")
	var stored: Variant = (payload.get("playoffs", {}) as Dictionary).get("SCL", {})
	assert_true(stored is Dictionary and not (stored as Dictionary).is_empty(),
		"the settle payload lost the Swiss Barrage")
	var winner := str((stored as Dictionary).get("winner_club_id", ""))
	var eleventh := str(ssl[10])
	var twelfth := str(ssl[11])
	var first := str(scl[0])
	var second := str(scl[1])
	assert_eq(_league_of(twelfth), "SCL", "the SSL 12th did not drop to the Challenge League")
	assert_eq(_league_of(first), "SSL", "the SCL 1st did not promote to the Super League")
	if winner == second:
		assert_eq(_league_of(eleventh), "SCL", "the SSL 11th did not drop after the Barrage")
		assert_eq(_league_of(second), "SSL", "the SCL 2nd did not promote after the Barrage")
	assert_eq(_ids("SSL").size(), 12, "the Super League changed size")
	assert_eq(_ids("SCL").size(), 10, "the Challenge League changed size")


func test_the_barrage_skips_an_ssl_only_save() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	var ssl := _ids("SSL")
	_rank("SSL", ssl)
	_rank("SCL", _ids("SCL"))
	season.save.actives = ["SSL"]
	assert_false(SwissBarrage.runs(season, "SCL"), "the Barrage ran without the Challenge League")
	var settle := TestSwissMint.settle_build(season)
	var brackets: Variant = settle.get("playoffs", {})
	assert_true(not (brackets is Dictionary) or (brackets as Dictionary).is_empty(),
		"an SSL-only save built a Barrage bracket")
	assert_eq(GeometryPyramidScopes.balance_breaches(season.save.actives).size(), 0,
		"an SSL-only save scanned unbalanced")


func test_the_swiss_season_rolls_over_cleanly() -> void:
	_fresh()
	TestSeasonMint.mark_finished(season)
	assert_true(TwoBandSplit.maybe_apply(season, "SSL"), "the Super League split did not lock")
	TestSeasonMint.mark_finished(season)
	assert_eq(season.record.fixtures.unplayed(), 0, "the Swiss season did not finish")
	var payload := TestSwissMint.settle_apply(season)
	assert_false(payload.is_empty(), "the Swiss season did not settle")
	var archived := TestSwissMint.archive_write(season, 0)
	assert_gt(int(archived.get("clubs", 0)), 0, "the Swiss archive wrote no clubs")
	var result := TestSwissMint.rollover_apply(season)
	assert_true(bool(result.get("ok", false)), "the Swiss rollover refused the finished season")
	assert_eq(season.save.season_index(), 1, "the save did not move to season two")
	assert_eq(season.save.status(), "in_progress", "season two did not open")
	assert_true(TwoBandSplit.locked(season.save, "SSL").is_empty(),
		"the rollover kept season one's Super League lock")
	var ssl := PLDatabase.row(
		"SELECT COUNT(*) AS n, MAX(matchday) AS last FROM league_fixture "
		+ "WHERE competition_id = 'SSL';")
	assert_eq(int(ssl["n"]), 198, "season two lost the Super League pre-split field")
	assert_eq(int(ssl["last"]), 33, "season two's Super League calendar ran past matchday 33")
	var scl := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'SCL';")
	assert_eq(int(scl["n"]), 180, "season two lost the Challenge League calendar")
