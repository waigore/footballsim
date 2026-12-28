extends GdToolsTest


var save_dir := ""
var cache_dir := ""
var opened: Array = []


func before_all() -> void:
	save_dir = TestScratch.new_dir("saves_friendlies_windows")
	cache_dir = TestScratch.new_dir("cache_friendlies_windows")
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()


func after_all() -> void:
	for season in opened:
		if season != null:
			(season as LeagueSeasonCore).close()
	opened.clear()
	TestScratch.clear(save_dir)
	TestScratch.clear(cache_dir)
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()


func _create(name: String, comps: Array, epoch: String, seed: int, cups: bool = true):
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	PLRepository.shared().invalidate()
	var countries := LeagueCup.countries() if cups else []
	var job := LeagueSeasonBoot.begin_create(name, "generated", "", seed, comps, cups,
		countries, true, true, epoch, [], false, [])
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
	var windows := Friendlies.windows(season)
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
	var pre_friendly := PLDatabase.row(
		"SELECT kickoff FROM league_fixture WHERE competition_id = 'FR' ORDER BY kickoff, id LIMIT 1;")
	if not pre_friendly.is_empty():
		var before := FixtureCalendar.add_days(str(pre_friendly["kickoff"]), -1)
		var held := LeagueSeasonAdvance._preseason_stop(season, before, str(pre_friendly["kickoff"]))
		assert_true(held is Dictionary, "the modern pre-season stop did not return a result")


func test_january_world_clips_windows_at_the_epoch() -> void:
	var season = _create("fw_jan", ["BSA", "APD"], "south_america", 778)
	var windows := Friendlies.windows(season)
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
	var first = _create("fw_det_a", ["PL", "LL"], "europe", 888)
	var rows_first := JSON.stringify(_friendly_rows())
	var windows_first := JSON.stringify(Friendlies.windows(first))
	var second = _create("fw_det_b", ["PL", "LL"], "europe", 888)
	var rows_second := JSON.stringify(_friendly_rows())
	var windows_second := JSON.stringify(Friendlies.windows(second))
	assert_eq(rows_first, rows_second, "the same seed minted two different friendly calendars")
	assert_eq(windows_first, windows_second, "the same seed minted two different windows")


func test_scoped_cycle_remint_keeps_other_cycle_fixtures() -> void:
	var season = _create("fw_scope", ["PL", "BSA"], "europe", 999)
	var bsa_before := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;"))
	season.save.put_meta("season_index", "1")
	var minted := FriendliesMint.run(season, SeasonHemisphere.EUROPE)
	assert_true(bool(minted.get("ok", false)), "the scoped Europe remint failed")
	var bsa_after := JSON.stringify(PLDatabase.rows(
		"SELECT id, kickoff, status FROM league_fixture WHERE competition_id = 'BSA' "
		+ "ORDER BY id;"))
	assert_eq(bsa_before, bsa_after, "the Europe remint touched live Brasileirao fixtures")
	var scoped_id := Friendlies.one_off_id(SeasonHemisphere.EUROPE)
	assert_true(Friendlies.rules(scoped_id).get("cycle", "") == SeasonHemisphere.EUROPE,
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
