extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_auto_advance")
var CACHE_DIR := TestScratch.dir("cache_auto_advance")
const SEED := 1638

var pristine := ""
var opened: Array = []
var asked: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	ConstraintOracles.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("Auto Advance", "generated", "", SEED)
	assert_not_null(built, "the auto-advance pristine was not created")
	LeagueInterest.set_setup_done(built.save, false)
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	ConstraintOracles.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _club_without_fixture(season: LeagueSeason) -> String:
	if season == null or season.save == null:
		return ""
	var today := str(season.save.current_date())
	var club := str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))
	if club == "":
		return ""
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff = ? AND (home_club_id = ? OR away_club_id = ?);",
		[today, club, club])
	season.record.standings.recompute()
	return club


func _club_with_fixture_later(season: LeagueSeason) -> String:
	if season == null or season.save == null:
		return ""
	return str(PLDatabase.row(
		"SELECT id FROM club WHERE competition_id = 'PL' ORDER BY name LIMIT 1;").get("id", ""))


func _fixture_today(season: LeagueSeason) -> Dictionary:
	if season == null or season.save == null:
		return {}
	var rows := season.record.fixtures.on(str(season.save.current_date()))
	return rows[0] if not rows.is_empty() else {}


func _note_match(_home: String, _away: String, fixture_id: String) -> void:
	asked.append(fixture_id)


func test_a_new_save_starts_with_auto_advance_on_and_setup_open() -> void:
	var season := _fresh("defaults")
	LeagueInterest.set_auto_advance(season.save, true)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"the Auto advance value did not persist")
	assert_eq(LeagueInterest.count(season.save), 0, "a new save followed a club")
	assert_false(LeagueInterest.active(season.save),
		"Auto advance was active with an empty shortlist")
	var club := _club_with_fixture_later(season)
	assert_true(club != "", "the seed has no club to follow")
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	assert_true(LeagueInterest.active(season.save),
		"Auto advance stayed inactive after following a club")
	LeagueInterest.set_auto_advance(season.save, false)
	assert_false(LeagueInterest.active(season.save), "Auto advance stayed active after being turned off")


func test_existing_saves_default_from_the_shortlist_once() -> void:
	var season := _fresh("migration")
	var club := _club_with_fixture_later(season)
	season.set_interest(club, true)
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.AUTO_KEY])
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.SETUP_KEY])
	season.save.meta.erase(LeagueInterest.AUTO_KEY)
	season.save.meta.erase(LeagueInterest.SETUP_KEY)
	LeagueInterest.ensure_defaults(season.save)
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"an existing save with teams of interest did not default Auto advance on")
	assert_true(LeagueInterest.setup_done(season.save),
		"an existing save was sent back through setup")
	PLDatabase.execute("DELETE FROM league_interest;")
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [LeagueInterest.AUTO_KEY])
	season.save.meta.erase(LeagueInterest.AUTO_KEY)
	LeagueInterest.ensure_defaults(season.save)
	assert_eq(LeagueInterest.auto_advance(season.save), "off",
		"an existing save with no teams defaulted Auto advance on")


func test_followed_clubs_get_default_alerts_and_remove_them() -> void:
	var season := _fresh("alerts")
	var club := _club_with_fixture_later(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var mask := LeagueInterestAlerts.mask_for(season.save, club)
	assert_eq(mask, LeagueInterestAlerts.DEFAULT_MASK, "the default mask changed")
	assert_true(LeagueInterestAlerts.allows_kind(mask, "signed"),
		"completed deals were off by default")
	assert_false(LeagueInterestAlerts.allows_kind(mask, "rumour"),
		"rumours were on by default")
	var flipped := LeagueInterestAlerts.flip(mask, LeagueInterestAlerts.BIT_RUMOUR)
	assert_true(LeagueInterestAlerts.set_mask(season.save, club, flipped),
		"the alert mask did not save")
	assert_true(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"the rumour toggle did not stick")
	assert_true(LeagueInterestAlerts.reset(season.save, club), "the alert mask did not reset")
	assert_false(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"reset kept rumours on")
	season.set_interest(club, false)
	assert_true(PLDatabase.row(
		"SELECT club_id FROM league_interest_alerts WHERE club_id = ?;", [club]).is_empty(),
		"unfollowing left the alert row behind")


func test_auto_advance_skips_days_until_a_followed_fixture() -> void:
	var season := _fresh("skip_days")
	var club := _club_without_fixture(season)
	assert_true(club != "", "the seed has no club free on the first day")
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var start := str(season.save.current_date())
	var result: Dictionary = LeagueSeasonAdvance.auto(season, true).run_to_end()
	var landed := str(season.save.current_date())
	assert_eq(str(result.get("stop", "")), "fixtures",
		"the run stopped for another reason: %s" % str(result.get("stop", "")))
	assert_true(landed > start, "the run did not skip a day without a followed fixture")
	var attention := 0
	for fx in season.record.fixtures.on(landed):
		if int((fx as Dictionary).get("watched", 0)) == 1 \
				and str((fx as Dictionary).get("status", "")) != "played":
			attention += 1
	assert_gt(attention, 0, "the run stopped on a day with no followed fixture")
	for fx in season.record.fixtures.all():
		if str(fx["kickoff"]) < landed:
			assert_eq(str(fx["status"]), "played",
				"the run left %s unplayed before %s" % [str(fx["id"]), landed])


func test_setup_start_seeks_the_next_followed_fixture() -> void:
	var season := _fresh("setup_seek")
	var club := _club_without_fixture(season)
	assert_true(club != "", "the seed has no club free on the first day")
	LeagueInterest.set_auto_advance(season.save, true)
	LeagueInterest.set_setup_done(season.save, false)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var start := str(season.save.current_date())
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = "setup"
	screen.visible = true
	screen.refresh()
	screen.click("setup:start")
	assert_true(LeagueInterest.setup_done(season.save), "START did not close setup")
	assert_true(screen.busy, "START did not seek past a day without followed fixtures")
	LeagueBusy.run_to_end(screen)
	var landed := str(season.save.current_date())
	assert_true(landed > start, "START did not skip a day without a followed fixture")
	var attention := 0
	for fx in season.record.fixtures.on(landed):
		if int((fx as Dictionary).get("watched", 0)) == 1 \
				and str((fx as Dictionary).get("status", "")) != "played":
			attention += 1
	assert_gt(attention, 0, "START stopped on a day with no followed fixture")
	screen.queue_free()


func test_seek_interest_stays_when_followed_fixtures_are_due() -> void:
	var season := _fresh("setup_stay")
	var fx := _fixture_today(season)
	assert_false(fx.is_empty(), "the opening day has no fixture")
	var club := str(fx["home_club_id"])
	LeagueInterest.set_auto_advance(season.save, true)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	var date := str(season.save.current_date())
	assert_false(LeagueSeasonDoors.seek_interest(screen),
		"seek jumped away from a followed fixture day")
	assert_false(screen.busy, "seek started a busy job on a followed day")
	assert_eq(str(season.save.current_date()), date, "seek moved the clock on a followed day")
	screen.queue_free()


func test_seek_interest_guards_and_player_brief_continue() -> void:
	var season := _fresh("seek_guards")
	var club := _club_without_fixture(season)
	assert_true(club != "", "the seed has no club free on the first day")
	LeagueInterest.set_auto_advance(season.save, true)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	assert_false(LeagueSeasonDoors.seek_interest(null), "a null screen sought interest")
	var screen := LeagueScreen.new()
	add_child(screen)
	assert_false(LeagueSeasonDoors.seek_interest(screen), "an empty screen sought interest")
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	screen.season.finishing = true
	assert_false(LeagueSeasonDoors.seek_interest(screen), "a finishing season sought interest")
	screen.season.finishing = false
	assert_true(LeagueBusy.claim(screen, LeagueBusy.CONTINUE), "the busy claim failed")
	assert_false(LeagueSeasonDoors.seek_interest(screen), "a busy screen sought interest")
	LeagueBusy.release(screen)
	var date := str(season.save.current_date())
	assert_true(LeagueInterestEvent.add(season.save, "injury", "knock", date, club, "",
		"P-SEEK", "", "absence", "seek-news", "{}", "seek-news"), "the news event did not save")
	assert_false(LeagueSeasonDoors.seek_interest(screen), "unviewed news still sought fixtures")
	assert_eq(LeagueInterestEvent.mark_viewed(season.save, date), 1, "the news mark failed")
	screen.mode = LeagueScreen.MODE_PLAYER_BRIEF
	screen.refresh()
	LeagueSaveDoors.close_brief(screen, true)
	assert_eq(screen.mode, LeagueScreen.MODE_PLAYER_INTEREST,
		"OPEN INTEREST did not leave the brief for Players of Interest")
	assert_false(screen.busy, "OPEN INTEREST sought the next ToI stop")
	screen.mode = LeagueScreen.MODE_PLAYER_BRIEF
	screen.refresh()
	LeagueSaveDoors.close_brief(screen, false)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "CONTINUE did not leave the brief for the hub")
	assert_true(screen.busy, "CONTINUE from the brief did not seek the next ToI stop")
	LeagueBusy.run_to_end(screen)
	assert_true(str(season.save.current_date()) > date,
		"CONTINUE from the brief did not skip a quiet day")
	screen.queue_free()


func test_unviewed_interest_news_stops_auto_advance() -> void:
	var season := _fresh("news_stop")
	var club := _club_with_fixture_later(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var date := str(season.save.current_date())
	assert_true(LeagueInterestEvent.add(season.save, "injury", "muscle", date, club,
		"", "P-NEWS", "", "absence", "news-1", "{}"), "the news event did not save")
	assert_eq(LeagueInterestEvent.unviewed(season.save, date).size(), 1,
		"the inbox did not hold the unviewed event")
	var result: Dictionary = LeagueSeasonAdvance.auto(season, false).run_to_end()
	assert_eq(str(result.get("stop", "")), "news", "the run ignored unviewed news")
	assert_eq(str(season.save.current_date()), date, "the run moved before showing the news")
	assert_eq(LeagueInterestEvent.mark_viewed(season.save, date), 1,
		"the viewed mark did not land")
	assert_eq(LeagueInterestEvent.unviewed(season.save, date).size(), 0,
		"the event stayed unviewed")
	var again: Dictionary = LeagueSeasonAdvance.auto(season, false).run_to_end()
	assert_ne(str(again.get("stop", "")), "news", "Auto advance re-stopped on viewed news")


func test_a_stop_lands_on_a_clean_day_and_keeps_the_flags() -> void:
	var season := _fresh("stop")
	var club := _club_without_fixture(season)
	assert_true(club != "", "the seed has no club free on the first day")
	assert_true(season.set_interest(club, true),
		"the save did not take the follow %s" % club)
	var start := str(season.save.current_date())
	var interests := season.record.interest.interests()
	var job := LeagueSeasonAdvance.auto(season, true)
	var guard := 0
	while not job.finished() and guard < 3:
		job.step(LeagueBusyJob.BUDGET_USEC)
		guard += 1
	job.request_stop()
	var result: Dictionary = job.run_to_end()
	var landed := str(season.save.current_date())
	assert_true(bool(result.get("stopped", false)), "a stop did not report stopped")
	assert_true(landed >= start, "a stop moved before its start")
	assert_eq(season.record.interest.interests(), interests, "a stop changed the shortlist")
	assert_eq(LeagueInterest.auto_advance(season.save), "on", "a stop changed Auto advance")
	for fx in season.record.fixtures.all():
		if str(fx["kickoff"]) < landed:
			assert_eq(str(fx["status"]), "played",
				"a stopped run left %s unplayed before %s" % [str(fx["id"]), landed])


func test_a_drained_season_stops_on_the_podium() -> void:
	var season := _fresh("podium")
	var club := _club_with_fixture_later(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0;")
	season.record.standings.recompute()
	var result: Dictionary = LeagueSeasonAdvance.auto(season, true).run_to_end()
	assert_true(bool(result.get("complete", false)), "the drained season did not complete")
	assert_eq(str(result.get("stop", "")), "podium", "the run did not stop on the podium")
	assert_eq(str(season.save.status()), "complete", "the save did not close")


func test_the_continue_door_morphs_into_a_live_stop() -> void:
	var season := _fresh("ui_stop")
	var club := _club_without_fixture(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	var door := _item(screen.buttons, "continue")
	assert_false(door.is_empty(), "the hub did not draw Continue")
	var start := str(season.save.current_date())
	assert_eq(str(door.get("label", "")), "CONTINUE", "the idle door named another action")
	screen.click("continue")
	assert_true(screen.busy, "Continue did not take the busy door")
	assert_eq(str(screen.busy_door), LeagueBusy.CONTINUE, "Continue took another door")
	assert_true(bool(screen.get_meta("busy_stop_ok", false)), "Auto advance did not arm the stop")
	var label := str(_item(screen.buttons, "continue").get("label", ""))
	assert_true(label.begins_with("STOP · "), "the door did not morph into a stop: %s" % label)
	assert_true(bool(_item(screen.buttons, "back").get("disabled", false)),
		"BACK stayed live during Auto advance")
	LeagueBusy.tick(screen, 0.0)
	screen.click(LeagueBusy.ADVANCE)
	assert_true(bool(screen.busy_stop), "the stop press did not land")
	assert_eq(str(_item(screen.buttons, "continue").get("label", "")),
		"%s STOPPING" % ChromeRhythm.PENDING, "the stopping door named another action")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "the stopped run never released the door")
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"the stopped run lost its landing line")
	assert_true(str(season.save.current_date()) >= start, "the stop moved before its start")
	screen.queue_free()


func _item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_the_busy_door_flags_and_stop_hit() -> void:
	var season := _fresh("busy_flags")
	var club := _club_without_fixture(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	assert_false(LeagueBusy.can_stop(screen), "an idle screen offered a stop")
	assert_eq(LeagueBusy.stop_hit(screen, Vector2(10, 10)), "", "an idle stop hit answered")
	screen.click("continue")
	assert_true(bool(screen.get_meta("busy_stop_ok", false)), "the busy door did not arm")
	var door := _item(screen.buttons, "continue")
	assert_eq(LeagueBusy.stop_hit(screen, (door["rect"] as Rect2).get_center()),
		LeagueBusy.ADVANCE, "the continue stop hit lost its id")
	assert_true(LeagueBusy.auto_label(screen).begins_with("STOP · "),
		"the auto label lost its date")
	screen.set("busy_stop", true)
	assert_eq(LeagueBusy.auto_label(screen), "%s STOPPING" % ChromeRhythm.PENDING,
		"the stopping label read another action")
	LeagueBusy.run_to_end(screen)
	screen.queue_free()


func test_back_press_recognises_continue() -> void:
	var season := _fresh("back_continue")
	var club := _club_without_fixture(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	assert_true(LeagueBusy.claim(screen, LeagueBusy.CONTINUE), "the continue door did not claim")
	var game := FakeBackGame.new()
	game.screen = screen
	assert_eq(BackPress.press(game), "advance", "the phone Back key did not stay quiet")
	LeagueBusy.release(screen)
	screen.queue_free()


func test_finish_auto_routes_the_stop_kinds() -> void:
	var season := _fresh("finish_auto")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.visible = true
	screen.refresh()
	LeagueSeasonDoors.finish_auto(screen, _result_job({"complete": true}))
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "the podium stop was dropped")
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()
	LeagueSeasonDoors.finish_auto(screen, _result_job({"stop": "news"}))
	assert_eq(screen.mode, LeagueScreen.MODE_INTEREST_NEWS,
		"the news stop landed elsewhere")
	LeagueSeasonDoors.finish_auto(screen, _result_job({"stop": "stopped",
		"end": str(season.save.current_date())}))
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"the stopped stop lost its notice")
	screen.queue_free()


func test_watched_today_reads_reports_and_pending() -> void:
	var season := _fresh("watched_today")
	var date := str(season.save.current_date())
	assert_eq(LeagueSeasonDoors._watched_today(null), [], "a null season read a watch day")
	var rows := season.record.fixtures.on(date)
	assert_true(rows.size() >= 2, "the day holds too few fixtures")
	var first := str((rows[0] as Dictionary)["id"])
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', watched = 1, "
		+ "home_goals = 1, away_goals = 0 WHERE id = ?;", [first])
	season.record.standings.recompute()
	var reports := LeagueSeasonDoors._watched_today(season)
	assert_eq(reports.size(), 1, "the watched day did not read its played fixture")
	var second := str((rows[1] as Dictionary)["id"])
	PLDatabase.execute("UPDATE league_fixture SET status = 'pending', watched = 1 WHERE id = ?;",
		[second])
	assert_eq(LeagueSeasonDoors._watched_today(season), [],
		"a pending watch still read a result")


func test_continue_day_marks_news_viewed() -> void:
	var season := _fresh("continue_news")
	var club := _club_with_fixture_later(season)
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueInterest.set_auto_advance(season.save, false)
	LeagueInterestEvent.add(season.save, "injury", "knock", str(season.save.current_date()),
		club, "", "P1", "", "absence", "continue-news", "{}", "continue-news")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = "interest_news"
	screen.visible = true
	LeagueSeasonDoors.continue_day(screen)
	assert_eq(LeagueInterestEvent.unviewed(season.save,
		str(season.save.current_date())).size(), 0, "Continue did not mark the news viewed")
	screen.queue_free()


func test_resume_opens_same_day_watched_fixtures_while_internal_steps_wait() -> void:
	var season := _fresh("resume_auto")
	var fx := _fixture_today(season)
	assert_false(fx.is_empty(), "the opening day has no fixture")
	var club := str(fx["home_club_id"])
	assert_true(season.set_interest(club, true), "the save did not take the follow")
	LeagueInterest.set_auto_advance(season.save, true)
	var paused := LeagueSeasonAdvance.auto(season, false).run_to_end()
	assert_eq(str(paused.get("stop", "")), "fixtures", "an internal step ignored the watched fixture")
	assert_eq((paused.get("pending", []) as Array).size(), 0, "an internal step queued a watch")
	assert_false(bool(paused.get("play", false)), "an internal step asked to open a watch")
	var resumed := LeagueSeasonAdvance.auto(season, true).run_to_end()
	assert_eq(str(resumed.get("stop", "")), "fixtures", "resume left the stopped fixture")
	var pending: Array = resumed.get("pending", [])
	assert_eq(pending.size(), 1, "resume did not hold the watched fixture")
	assert_eq(str((pending[0] as Dictionary)["id"]), str(fx["id"]),
		"resume held another fixture")
	assert_true(bool(resumed.get("play", false)), "resume did not ask to open the watch")


func test_every_resume_screen_continues_same_day_watched_fixtures() -> void:
	var modes := ["hub", "interest_news", "report", "cups", "cup", "bracket",
		"europe", "conmebol"]
	var season: LeagueSeason = null
	for mode in modes:
		asked.clear()
		season = TestSeasonMint.restore(SAVE_DIR, "resume_" + str(mode), pristine, season)
		assert_not_null(season, "%s was not restored" % mode)
		LeagueInterest.set_auto_advance(season.save, true)
		var fx := _fixture_today(season)
		assert_false(fx.is_empty(), "the opening day has no fixture for %s" % mode)
		var club := str(fx["home_club_id"])
		assert_true(season.set_interest(club, true), "the save did not take the follow")
		if mode == "interest_news":
			assert_true(LeagueInterestEvent.add(season.save, "injury", "knock",
				str(season.save.current_date()), club, "", "P-RESUME", "", "absence",
				"resume-news", "{}", "resume-news"), "the news event did not save")
		var screen := LeagueScreen.new()
		add_child(screen)
		screen.season = season
		screen.mode = str(mode)
		screen.match_requested.connect(_note_match)
		var job := LeagueSeasonDoors.continue_day(screen)
		assert_not_null(job, "%s Continue returned no job" % mode)
		job.run_to_end()
		var finish: Callable = screen.busy_finish
		screen.set("busy_finish", Callable())
		assert_true(finish.is_valid(), "%s Continue lost its finish" % mode)
		finish.call(job)
		assert_eq(asked, [str(fx["id"])],
			"%s Continue did not open the watched fixture" % mode)
		if mode == "interest_news":
			assert_eq(LeagueInterestEvent.unviewed(season.save,
				str(season.save.current_date())).size(), 0,
				"interest_news Continue did not mark the news viewed")
		screen.match_requested.disconnect(_note_match)
		screen.queue_free()
	if season != null:
		opened.append(season)


func test_the_auto_helpers_cover_their_edges() -> void:
	var season := _fresh("auto_edges")
	var date := str(season.save.current_date())
	assert_eq(LeagueSeasonAdvance._attention(null, date), [], "a null season drew attention")
	assert_eq(LeagueSeasonAdvance._news_after_day({"auto": false, "season": season}, date, []),
		{}, "an inactive run stopped for news")
	var club := _club_with_fixture_later(season)
	season.set_interest(club, true)
	LeagueInterestEvent.add(season.save, "injury", "knock", date, club, "", "P1", "",
		"absence", "auto-edge", "{}", "auto-edge")
	var ctx := {"auto": true, "season": season, "result": {}}
	var news := LeagueSeasonAdvance._news_after_day(ctx, date, [{"id": "x"}])
	assert_eq(str((news.get("result", {}) as Dictionary).get("stop", "")), "news",
		"the post-day news stop was dropped")
	var job := LeagueBusyJob.new()
	var ctx2 := {"auto": true, "season": season, "days": 399, "first": true,
		"result": {}}
	var step := LeagueSeasonAdvance._auto_step(ctx2, job, date, [])
	assert_true(bool(((step.get("result", {}) as Dictionary)).get("stopped", false)),
		"the 400-day guard did not stop")


func _result_job(result: Dictionary) -> LeagueBusyJob:
	var job := LeagueBusyJob.new()
	job.result = result
	return job


class FakeBackGame:
	var prematch = null
	var wiki_host = null
	var select_open := false
	var input = null
	var replay = null
	var menus := FakeBackMenus.new()
	var screen = null:
		set(value):
			screen = value
			menus.league = null if value == null else FakeBackLeague.new()
			if value != null:
				(menus.league as FakeBackLeague).screen = value

class FakeBackMenus:
	var league = null
	var opened := 0

	func active() -> bool:
		return false

	func open_menu() -> void:
		opened += 1


class FakeBackLeague:
	var screen = null
