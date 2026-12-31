extends GdToolsTest


var save_dir := ""
var cache_dir := ""
var opened: Array = []


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_window_flow")
	cache_dir = TestScratch.new_dir("cache_friendlies_window_flow")
	FriendliesWindowFixture.bind(save_dir, cache_dir)


func after_all() -> void:
	for season in opened:
		if season != null:
			season.close()
	opened.clear()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	FriendliesWindowFixture.unbind()


func _create_plain(name: String, comps: Array, epoch: String, seed: int):
	FriendliesWindowFixture.reset_database()
	var job = FriendliesWindowFixture.begin_epoch(name, "generated", comps, false, [],
		false, false, false, epoch, seed)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	assert_false(job.failed, "%s create failed: %s" % [name, job.error])
	var season = job.result
	opened.append(season)
	return season


func test_advance_to_date_stops_on_the_followed_friendly_day() -> void:
	var season = _create_plain("fw_stop", ["PL", "LL"], "europe", 1002)
	var first := PLDatabase.row(
		"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND f.status <> 'played' "
		+ "ORDER BY f.kickoff, f.kickoff_time, f.id LIMIT 1;")
	assert_false(first.is_empty(), "the July world has no friendly to follow")
	var friendly_day := str(first["kickoff"])
	assert_eq(str(season.save.current_date()), friendly_day,
		"the save did not open on the first friendly day")
	assert_true(season.set_interest(str(first["home_club_id"]), true),
		"the friendly club was not followed")
	var held := LeagueSeasonAdvance._preseason_stop(season, friendly_day,
		FriendliesWindowFixture.add_days(friendly_day, 1))
	assert_eq(str(held.get("kickoff", "")), friendly_day,
		"the modern advance did not stop on the friendly day")
	var started: Dictionary = LeagueSeasonAdvance.to_date(season,
		FriendliesWindowFixture.add_days(friendly_day, 2)).run_to_end()
	assert_true(bool(started.get("stopped", false)),
		"an advance started on the friendly day did not stop")
	assert_eq(str(started.get("date", "")), friendly_day,
		"an advance started on the friendly day moved past it")
	assert_eq(str(PLDatabase.row(
		"SELECT status FROM league_fixture WHERE id = ?;", [str(first["id"])]).get("status", "")),
		"pending", "an advance started on the friendly day auto-simulated it")
	var before := FriendliesWindowFixture.add_days(friendly_day, -1)
	season.save.set_date(before)
	season.save.set_matchday(season.matchday_of(before))
	assert_true(LeagueSeasonAdvance._preseason_stop(season, before, friendly_day).is_empty(),
		"the modern advance stopped on the starting day instead of the friendly day")
	var landed: Dictionary = LeagueSeasonAdvance.to_date(season,
		FriendliesWindowFixture.add_days(friendly_day, 1)).run_to_end()
	assert_true(bool(landed.get("stopped", false)), "advancing skipped the followed friendly")
	assert_eq(str(landed.get("date", "")), friendly_day,
		"the advance landed before the followed friendly day")
	assert_eq(str(season.save.current_date()), friendly_day,
		"the clock did not land on the friendly day")
	assert_eq(str(PLDatabase.row(
		"SELECT status FROM league_fixture WHERE id = ?;", [str(first["id"])]).get("status", "")),
		"pending", "the stopped advance simulated the followed friendly")


func test_scoped_rollover_uses_the_cycle_season_index() -> void:
	var season = _create_plain("fw_cycle_index", ["PL", "BSA"], "europe", 1003)
	var bsa_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;"))
	assert_eq(int(Friendlies.rules(Friendlies.HOSTED_PREFIX + "PL").get("season_index", -1)), 0,
		"the opening hosted cup was not stamped with season zero")
	season.save.put_meta("season_index_europe", "1")
	var minted := FriendliesMint.run(season, "europe")
	assert_true(bool(minted.get("ok", false)), "the scoped Europe rollover failed")
	assert_false(bool(minted.get("skipped", false)),
		"the scoped Europe rollover skipped a cycle that had already minted")
	var scoped_id := FriendliesWindowFixture.one_off_id("europe")
	assert_true(Friendlies.competition_ids().has(scoped_id),
		"the scoped Europe one-off pool was not minted")
	assert_eq(int(Friendlies.rules(scoped_id).get("season_index", -1)), 1,
		"the scoped one-off pool used the global season index")
	assert_eq(int(Friendlies.rules(Friendlies.HOSTED_PREFIX + "PL").get("season_index", -1)), 1,
		"the re-minted hosted cup used the global season index")
	assert_eq(int(PLDatabase.row(
		"SELECT season_index FROM league_fixture WHERE competition_id = ? ORDER BY id LIMIT 1;",
		[scoped_id]).get("season_index", -1)), 1,
		"the scoped friendly fixtures kept season zero")
	assert_eq(season.save.season_index(), 0, "the scoped rollover moved the global season index")
	assert_eq(bsa_before, JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;")), "the scoped Europe rollover touched the live Brasileirao fixtures")


func test_tour_cups_use_the_earliest_opening_cycle_without_europe() -> void:
	var season = _create_plain("fw_tour_sa", ["ALM", "BSA", "APD"], "south_america", 1005)
	var windows := FriendliesWindowFixture.windows(season)
	assert_false(windows.has("ALM"), "the mid-season A-League received a window")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_false(rules.is_empty(), "%s was not minted in the opening cycle" % tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s did not ride the earliest opening cycle" % tour)
	var start := str((windows.get("BSA", {}) as Dictionary).get("start", ""))
	var end := str((windows.get("BSA", {}) as Dictionary).get("end", ""))
	for row in PLDatabase.rows(
			"SELECT kickoff FROM league_fixture WHERE competition_id IN (?, ?, ?);",
			[Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]):
		var date := str(row["kickoff"])
		assert_true(date >= start and date <= end,
			"a tour cup fixture fell outside the opening window")


func test_a_supply_guest_cup_fixture_simulates_in_auto_and_plays_in_watch() -> void:
	var season = _create_plain("fw_supply_flow", ["PL", "LL"], "europe", 1007)
	var full := {}
	for raw in season.save.full_actives():
		full[str(raw)] = true
	var leagues := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club ORDER BY id;"):
		leagues[str(row["id"])] = str(row["competition_id"])
	var auto_fx := _supply_cup_fixture(leagues, full, Friendlies.TOUR_EMIRATES, false)
	assert_false(auto_fx.is_empty(),
		"the Emirates Cup had no supply guest to simulate in AUTO")
	var auto_report := LeagueSeasonSim.fixture(season, auto_fx)
	assert_true(auto_report.has("score"),
		"a supply guest friendly returned no score: %s" % str(auto_report))
	var auto_row := PLDatabase.row("SELECT status, result_kind FROM league_fixture WHERE id = ?;",
		[str(auto_fx["id"])])
	assert_eq(str(auto_row.get("status", "")), "played",
		"the AUTO supply guest friendly stayed pending")
	assert_ne(str(auto_row.get("result_kind", "")), MatchFloor.REASON_SIDE,
		"a supply guest friendly forfeited instead of simulating")
	var watch_fx := _supply_cup_fixture(leagues, full, Friendlies.TOUR_AUDI, true)
	assert_false(watch_fx.is_empty(), "the Audi Cup had no supply guest to watch")
	var table_before := str(PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;"))
	assert_true(season.set_watch(str(watch_fx["id"]), true),
		"a supply guest friendly refused Watch")
	var watch: Dictionary = season.start_watch(str(watch_fx["id"]))
	assert_eq(str(watch.get("fixture_id", "")), str(watch_fx["id"]),
		"the supply guest friendly watch did not open")
	TestMatchEnvelope.finish_friendly(season, TestFriendliesFixture.SEED + 31,
		str(watch["home"]), str(watch["away"]), 4, 3, 0)
	var stored: Dictionary = season.record.fixtures.one(str(watch_fx["id"]))
	assert_eq(str(stored.get("status", "")), "played",
		"the watched supply guest friendly stayed pending")
	assert_eq(int(stored.get("pens_home", -1)), 4,
		"the watched supply guest friendly lost its kicks")
	assert_eq(int(stored.get("pens_away", -1)), 3,
		"the watched supply guest friendly lost its kicks")
	assert_eq(int(stored.get("home_goals", 0)), 1,
		"the watched supply guest friendly lost its score")
	assert_eq(int(stored.get("away_goals", 0)), 1,
		"the watched supply guest friendly lost its score")
	assert_eq(int(stored.get("extra_time", 1)), 0,
		"the watched supply guest friendly recorded extra time")
	assert_eq(str(PLDatabase.rows(
		"SELECT * FROM league_table ORDER BY club_id, competition_id;")), table_before,
		"the watched supply guest friendly moved the league table")
	var ids := Friendlies.competition_ids()
	if not ids.is_empty():
		var marks := ConstraintCommon.marks(ids.size())
		var stats := PLDatabase.row(
			"SELECT COUNT(*) AS n FROM league_player_stat WHERE competition_id IN ("
			+ marks + ");", ids)
		assert_eq(int(stats.get("n", -1)), 0,
			"the watched supply guest friendly wrote season player stats")


func _supply_cup_fixture(leagues: Dictionary, full: Dictionary, cid: String,
		knockout: bool) -> Dictionary:
	for row in PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? AND status <> 'played' "
			+ "ORDER BY kickoff, id;", [cid]):
		if knockout and not Friendlies.is_knockout_fixture(row):
			continue
		for key in ["home_club_id", "away_club_id"]:
			var club := str(row.get(key, ""))
			var league := str(leagues.get(club, ""))
			if league != "" and not full.has(league):
				return row
	return {}


func test_scoped_cycle_remint_keeps_other_cycle_fixtures() -> void:
	var season = _create_plain("fw_scope", ["PL", "BSA"], "europe", 999)
	var bsa_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;"))
	season.save.put_meta("season_index", "1")
	var minted := FriendliesMint.run(season, "europe")
	assert_true(bool(minted.get("ok", false)), "the scoped Europe remint failed")
	var bsa_after := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;"))
	assert_eq(bsa_before, bsa_after, "the Europe remint touched live Brasileirao fixtures")
	var scoped_id := FriendliesWindowFixture.one_off_id("europe")
	assert_true(Friendlies.rules(scoped_id).get("cycle", "") == "europe",
		"the scoped one-off pool lost its cycle tag")
	assert_eq(int(Friendlies.rules(scoped_id).get("season_index", -1)), 1,
		"the scoped one-off pool kept an old season index")
	assert_true(Friendlies.competition_ids().has(Friendlies.ONE_OFF_ID),
		"the original mixed one-off pool was cleared by the scoped remint")
	assert_false(FriendliesQuery.is_tournament(scoped_id),
		"the scoped one-off pool was treated as a tournament")
	var report := FriendliesConstraints.scan("friendlies")
	var ids: Array = []
	for item in report.get("breaches", []):
		ids.append(str((item as Dictionary).get("id", "")))
	assert_false(ids.has("C-FRIEND-10"),
		"the scoped remint broke the cycle tags: %s" % JSON.stringify(ids))


