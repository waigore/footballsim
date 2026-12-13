extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_auto_advance")
var CACHE_DIR := TestScratch.dir("cache_auto_advance")
const SEED := 1638

var pristine := ""
var opened: Array = []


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


func test_a_new_save_starts_with_auto_advance_on_and_setup_open() -> void:
	var season := _fresh("defaults")
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"a new save did not start with Auto advance on")
	assert_false(LeagueInterest.setup_done(season.save),
		"a new save skipped the setup step")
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
	assert_true(bool(screen.state.busy_stop_ok), "Auto advance did not arm the stop")
	var label := str(_item(screen.buttons, "continue").get("label", ""))
	assert_true(label.begins_with("STOP · "), "the door did not morph into a stop: %s" % label)
	assert_true(bool(_item(screen.buttons, "back").get("disabled", false)),
		"BACK stayed live during Auto advance")
	LeagueBusy.tick(screen, 0.0)
	screen.click("continue")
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
