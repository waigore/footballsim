extends GdToolsTest


var save_dir := ""
var cache_dir := ""
var opened: Array = []


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_windows")
	cache_dir = TestScratch.new_dir("cache_friendlies_windows")
	FriendliesWindowFixture.bind(save_dir, cache_dir)


func after_all() -> void:
	for season in opened:
		if season != null:
			season.close()
	opened.clear()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	FriendliesWindowFixture.unbind()


func _create(name: String, comps: Array, epoch: String, seed: int, cups: bool = true):
	FriendliesWindowFixture.reset_database()
	var countries := FriendliesWindowFixture.cup_countries() if cups else []
	var job = FriendliesWindowFixture.begin_epoch(name, "generated", comps, cups,
		countries, true, true, false, epoch, seed)
	while not job.finished():
		job.step(LeagueBusyJob.BUDGET_USEC)
	assert_false(job.failed, "%s create failed: %s" % [name, job.error])
	var season = job.result
	opened.append(season)
	return season


func _friendly_rows() -> Array:
	return PLDatabase.rows(
		"SELECT f.id, f.competition_id, f.kickoff, f.home_club_id, f.away_club_id, f.venue "
		+ "FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' ORDER BY f.id;")


func test_july_world_uses_league_windows_and_skips_midseason_clubs() -> void:
	var season = _create("fw_july", ["PL", "BSA"], "europe", 777)
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "the July world did not record a Premier League window")
	assert_false(windows.has("BSA"), "the mid-season Brasileirao received a pre-season window")
	var pl_window: Dictionary = windows["PL"]
	assert_eq(str(pl_window.get("start", "")), "2026-07-25",
		"the Premier League window did not open 21 days before matchweek one")
	assert_eq(str(pl_window.get("end", "")), "2026-08-14",
		"the Premier League window did not end before matchweek one")
	assert_eq(str(pl_window.get("mw1", "")), "2026-08-15",
		"the Premier League window named another first match")
	var midseason := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "JOIN club h ON h.id = f.home_club_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%' "
		+ "AND h.competition_id = 'BSA';").get("n", 0))
	assert_eq(midseason, 0, "a mid-season Brasil club played a season-1 friendly")
	var comps := Friendlies.competition_ids()
	assert_true(comps.has(Friendlies.HOSTED_PREFIX + "PL"),
		"England did not install its hosted friendly cup")
	assert_false(comps.has(Friendlies.HOSTED_PREFIX + "BSA"),
		"the mid-season Brasileirao nation installed a hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(comps.has(tour), "%s was not minted in the European pre-season" % tour)
	for row in _friendly_rows():
		var date := str(row["kickoff"])
		assert_true(date >= "2026-07-25" and date <= "2026-08-14",
			"%s fell outside the opening window" % str(row["id"]))
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the July windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))
	assert_eq(str(season.save.current_date()),
		str(PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played';")
			.get("d", "")), "the opening clock did not sit on the earliest unplayed fixture")
	assert_true(bool(FriendliesMint.run(season).get("skipped", false)),
		"a second mint in the same season was not skipped")
	MatchStorylines.clear_cache()
	assert_false(MatchStorylines.pre_season("2026-07-25"),
		"a modern pre-season date still used the legacy date range")
	var friendly_day := MatchStorylines.day("2026-07-25")
	assert_true(friendly_day is Dictionary, "a staggered pre-season day did not render")
	var friendly_fx := PLDatabase.row(
		"SELECT f.* FROM league_fixture f JOIN competition c ON c.id = f.competition_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' ORDER BY f.id LIMIT 1;")
	assert_eq(str(MatchStorylines.story(friendly_fx, []).get("text", "")), "",
		"a friendly fixture emitted a story")
	var competitive_fx := PLDatabase.row(
		"SELECT * FROM league_fixture WHERE competition_id = 'PL' AND status <> 'played' "
		+ "ORDER BY kickoff, id LIMIT 1;")
	var roundup := MatchStorylines.roundup([{"fixture": competitive_fx, "events": []}])
	assert_true(roundup is Dictionary, "a competitive fixture report was dropped")


func test_january_world_clips_windows_at_the_epoch() -> void:
	var season = _create("fw_jan", ["BSA", "APD"], "south_america", 778)
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("BSA") and windows.has("APD"),
		"the January South American leagues did not receive opening windows")
	for league in ["BSA", "APD"]:
		var win: Dictionary = windows[league]
		assert_true(str(win["start"]) >= "2026-01-01",
			"%s's pre-season window started before the January epoch" % league)
		assert_true(str(win["end"]) < str(win["mw1"]),
			"%s's window ran into matchweek one" % league)
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the January windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted in the primary January cycle" % tour)
	assert_true(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' "
		+ "AND kickoff < '2026-01-01';").get("n", 0)) == 0,
		"an unplayed fixture sat before the January epoch")


func test_windowed_minting_is_deterministic() -> void:
	var first = _create_plain("fw_det_a", ["PL", "LL"], "europe", 888)
	var rows_first := JSON.stringify(_friendly_rows())
	var windows_first := JSON.stringify(FriendliesWindowFixture.windows(first))
	var second = _create_plain("fw_det_b", ["PL", "LL"], "europe", 888)
	var rows_second := JSON.stringify(_friendly_rows())
	var windows_second := JSON.stringify(FriendliesWindowFixture.windows(second))
	assert_eq(rows_first, rows_second, "the same seed minted two different friendly calendars")
	assert_eq(windows_first, windows_second, "the same seed minted two different windows")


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


func test_single_cycle_midseason_save_mints_friendlies_on_its_first_rollover() -> void:
	var season = _create_plain("fw_mid_roll", ["PL"], "south_america", 1007)
	assert_true(FriendliesWindowFixture.windows(season).is_empty(),
		"the mid-season Premier League got a season-one window")
	assert_eq(int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id WHERE c.rules LIKE '%\"kind\":\"friendly\"%';").get("n", 0)),
		0, "the mid-season Premier League played season-one friendlies")
	TestSeasonMint.mark_finished(season)
	var rolled := SeasonRollover.apply(season)
	assert_true(bool(rolled.get("ok", false)), "the single-cycle rollover failed")
	assert_eq(season.save.season_index(), 1, "the rollover did not open season two")
	var windows := FriendliesWindowFixture.windows(season)
	assert_true(windows.has("PL"), "season two left the Premier League without a window")
	var win: Dictionary = windows["PL"]
	assert_true(str(win["start"]) >= "2026-01-01" and str(win["start"]) <= str(win["end"])
		and str(win["end"]) < str(win["mw1"]),
		"the season-two window ran outside the new calendar")
	assert_true(Friendlies.competition_ids().has(Friendlies.HOSTED_PREFIX + "PL"),
		"season two skipped the English hosted friendly cup")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		assert_true(Friendlies.competition_ids().has(tour),
			"%s was not minted for season two" % tour)
	var played := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture f JOIN competition c "
		+ "ON c.id = f.competition_id JOIN club h ON h.id = f.home_club_id "
		+ "WHERE c.rules LIKE '%\"kind\":\"friendly\"%' AND h.competition_id = 'PL';").get("n", 0))
	assert_gte(played, 3, "the Premier League clubs did not enter the pre-season band")
	var report := FriendliesConstraints.scan("friendlies")
	assert_true(bool(report.get("ok", false)),
		"the season-two windows tripped the oracle: %s" % JSON.stringify(report.get("breaches")))


func _tour_snapshot() -> String:
	return JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, home_club_id, away_club_id, venue FROM league_fixture "
		+ "WHERE competition_id IN (?, ?, ?) ORDER BY id;",
		[Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]))


func _finish_competition(season, competition_id: String) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for row in PLDatabase.rows(
			"SELECT id, home_club_id, away_club_id FROM league_fixture "
			+ "WHERE competition_id = ? AND status <> 'played';", [competition_id]):
		var home := str(row["home_club_id"])
		var away := str(row["away_club_id"])
		PLDatabase.execute(
			"UPDATE league_fixture SET status = 'played', home_goals = ?, away_goals = ? "
			+ "WHERE id = ?;", [3 if home < away else 1, 1 if home < away else 3,
				str(row["id"])])
	PLDatabase.transaction("COMMIT;")
	season.record.standings.recompute()


func test_scoped_rollover_without_europe_keeps_the_tour_cycle_tours() -> void:
	var season = _create_plain("fw_no_eu_tour", ["ALM", "BSA"], "south_america", 1009)
	assert_eq(str(Friendlies.rules(Friendlies.TOUR_AUDI).get("cycle", "")), "south_america",
		"the opening tours did not ride the South American cycle")
	var tours_before := _tour_snapshot()
	_finish_competition(season, "ALM")
	var australia_roll := SeasonRollover.apply(season)
	assert_true(bool(australia_roll.get("ok", false)), "the Australian rollover failed")
	assert_eq(str(australia_roll.get("hemisphere", "")), "australia",
		"the wrong cycle rolled")
	assert_true(FriendliesWindowFixture.windows(season).has("ALM"),
		"the rolled A-League got no pre-season window")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s was stolen by the Australian rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 0,
			"%s was re-minted by the non-tour rollover" % tour)
	assert_eq(_tour_snapshot(), tours_before,
		"the Australian rollover overwrote the South American tour cups")
	var alm_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;"))
	_finish_competition(season, "BSA")
	var south_roll := SeasonRollover.apply(season)
	assert_true(bool(south_roll.get("ok", false)), "the South American rollover failed")
	assert_eq(str(south_roll.get("hemisphere", "")), "south_america",
		"the wrong cycle rolled second")
	for tour in [Friendlies.TOUR_AUDI, Friendlies.TOUR_EMIRATES, Friendlies.TOUR_ICC]:
		var rules := Friendlies.rules(tour)
		assert_eq(str(rules.get("cycle", "")), "south_america",
			"%s lost its tour cycle on the tour-cycle rollover" % tour)
		assert_eq(int(rules.get("season_index", -1)), 1,
			"%s was not re-minted on the tour-cycle rollover" % tour)
	assert_eq(alm_before, JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'ALM' "
		+ "ORDER BY id;")), "the South American rollover touched live A-League fixtures")


func test_the_resumable_flow_rejects_a_missing_season() -> void:
	var state := FriendliesWindowFlow.begin(null)
	assert_false(bool(state.get("ok", true)), "the window flow accepted a null season")
	assert_eq(str(state.get("reason", "")), "no_season", "the window flow named another reason")
	assert_eq(str(FriendliesWindowFlow.run(null).get("reason", "")), "no_season",
		"the synchronous flow lost its missing-season reason")
	var legacy := FriendliesMint.begin_state(null)
	assert_false(bool(legacy.get("ok", true)), "the mint step accepted a null season")
	assert_false(bool(legacy.get("pending", true)), "a failed mint stayed pending")
	assert_eq(str(FriendliesMint.run(null).get("reason", "")), "no_season",
		"the synchronous mint lost its missing-season reason")
