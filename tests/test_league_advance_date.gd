extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_advance_date_1102")
var CACHE_DIR := TestScratch.dir("cache_advance_date_1102")
const SEED := 1102
const FUZZ_SEED := 1100
const FUZZ_TARGETS := 5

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
	var built := LeagueSeason.create("Advance Date", "generated", "", SEED)
	assert_not_null(built, "the advance-date pristine was not created")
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


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"month": "2026-08", "day": "2026-08-15", "touch": false, "filters": [],
		"days": {}, "day_fixtures": [], "interests": [], "can_advance": false,
		"advance_target": "", "advance_notice": ""}
	view.merge(extra, true)
	return view


func _item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_a_run_lands_on_the_target_and_leaves_that_day_unplayed() -> void:
	var season := _fresh("land_on_target")
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 7)
	var job := LeagueSeasonAdvance.to_date(season, target)
	var result: Dictionary = job.run_to_end()
	assert_eq(str(season.save.current_date()), target, "the run did not land on the target")
	assert_false(bool(result.get("complete", true)), "a mid-season run reported complete")
	var target_rows := season.record.fixtures.on(target)
	for fx in target_rows:
		assert_eq(str(fx["status"]), "pending", "the run played a fixture on the target day")
	for fx in season.record.fixtures.all():
		if str(fx["kickoff"]) < target:
			assert_eq(str(fx["status"]), "played",
				"a fixture before the target was left unplayed")


func test_a_run_force_autos_a_watched_club_and_keeps_the_flag() -> void:
	var season := _fresh("force_auto")
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 8)
	var held := ""
	for fx in season.record.fixtures.all():
		if str(fx["kickoff"]) > str(season.save.current_date()) \
				and str(fx["kickoff"]) < target and str(fx["status"]) != "played":
			held = str(fx["id"])
			break
	assert_true(held != "", "the fixture window holds no game to watch")
	assert_true(season.set_watch(held, true), "the save did not take the watch flag")
	var interests: Array = season.record.interest.interests()
	var marker := str(season.record.fixtures.one(held)["watch_choice"])
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var watched := season.record.fixtures.one(held)
	assert_eq(str(watched["status"]), "played", "the force-Auto run skipped a watched game")
	assert_eq(int(watched["watched"]), 1, "the run cleared the fixture's Watch flag")
	assert_eq(str(watched["watch_choice"]), marker, "the run changed the fixture choice marker")
	assert_eq(season.record.interest.interests(), interests,
		"the run changed the interest shortlist")


func test_advance_to_date_keeps_followed_flags_markers_and_preferences() -> void:
	var season := _fresh("force_auto_followed")
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 8)
	var club := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club, true)
	var held := ""
	for fx in season.record.fixtures.all():
		if str(fx["kickoff"]) > str(season.save.current_date()) \
				and str(fx["kickoff"]) < target and str(fx["status"]) != "played" \
				and (str(fx["home_club_id"]) == club or str(fx["away_club_id"]) == club):
			held = str(fx["id"])
			break
	assert_true(held != "", "the fixture window holds no followed game")
	var before := season.record.fixtures.one(held)
	var marker := str(before["watch_choice"])
	var pref := LeagueInterest.watch_pref(season.save, club)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var after := season.record.fixtures.one(held)
	assert_eq(str(after["status"]), "played", "the force-Auto run skipped the followed game")
	assert_eq(int(after["watched"]), int(before["watched"]),
		"the run changed the followed tie's Watch flag")
	assert_eq(str(after["watch_choice"]), marker,
		"the run changed the followed tie's choice marker")
	assert_eq(LeagueInterest.watch_pref(season.save, club), pref,
		"the run changed the club watch preference")
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"the force-Auto pass left the interest oracle red")


func test_a_run_that_empties_the_season_reports_complete() -> void:
	var season := _fresh("season_complete")
	var target := _drain_except_today(season)
	var result: Dictionary = LeagueSeasonAdvance.to_date(season, target).run_to_end()
	assert_true(bool(result.get("complete", false)), "the run did not close the drained season")
	assert_eq(str(season.save.status()), "complete", "the save did not close")
	assert_eq(season.record.fixtures.unplayed(), 0, "the run left fixtures unplayed")


func test_can_advance_only_for_a_future_day_with_games_left() -> void:
	var season := _fresh("can_advance")
	var screen: FakeCalendarScreen = _fake(season)
	var current := str(season.save.current_date())
	screen.state.day = current
	assert_false(LeagueCalendarView.can_advance(season.state(), str(screen.state.day), season),
		"today offered Advance to date")
	screen.state.day = CalendarArithmetic.add_days(current, 3)
	assert_true(LeagueCalendarView.can_advance(season.state(), str(screen.state.day), season),
		"a future day hid Advance to date")
	var complete := {"status": "complete", "date": current, "played": 380, "total": 380}
	assert_false(LeagueCalendarView.can_advance(complete, str(screen.state.day), season),
		"a finished season offered Advance to date")


func test_the_door_sits_in_the_header_primary_slot_and_shifts_the_month_arrows() -> void:
	for raw in [Vector2(1600, 900), Vector2(913, 411)]:
		var vp: Vector2 = raw
		var touch: bool = vp.y < 500.0
		var plain := LeagueCalendarView.new().layout(vp, _view({"touch": touch}))
		assert_true(_item(plain, LeagueBusy.ADVANCE).is_empty(),
			"a quiet calendar drew the Advance door at %s" % vp)
		var shown := LeagueCalendarView.new().layout(vp,
			_view({"touch": touch, "can_advance": true}))
		var door := _item(shown, LeagueBusy.ADVANCE)
		assert_false(door.is_empty(), "a future day hid the Advance door at %s" % vp)
		assert_eq(str(door.get("label", "")), "ADVANCE TO DATE",
			"the door named another action at %s" % vp)
		assert_eq(door["rect"], LeagueExtra.primary_rect(vp, 140.0, touch),
			"the door left the header primary slot at %s" % vp)
		assert_gte((door["rect"] as Rect2).size.y, UiTokens.TAP_H if touch else 0.0,
			"the door is under a finger at %s" % vp)
		var next: Rect2 = _item(shown, "month:1")["rect"]
		var plain_next: Rect2 = _item(plain, "month:1")["rect"]
		assert_lt(next.end.x, plain_next.end.x,
			"the month arrows did not make room for the door at %s" % vp)
		assert_false(next.intersects(door["rect"] as Rect2),
			"the month arrows sit on the Advance door at %s" % vp)


func test_pressing_the_door_runs_chunked_and_shows_the_results() -> void:
	var season := _fresh("ui_press")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_CALENDAR
	var settled := int(season.record.fixtures.played())
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 6)
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.refresh()
	var door := _item(screen.buttons, LeagueBusy.ADVANCE)
	assert_false(door.is_empty(), "the calendar did not draw the Advance door")
	screen.click(LeagueBusy.ADVANCE)
	assert_true(screen.busy, "the press did not take the busy door")
	assert_eq(str(screen.busy_door), LeagueBusy.ADVANCE, "another door took the run")
	var label := str(_item(screen.buttons, LeagueBusy.ADVANCE).get("label", ""))
	assert_eq(label, "STOP · 6", "the busy door did not name the days remaining: %s" % label)
	assert_false(bool(_item(screen.buttons, LeagueBusy.ADVANCE).get("disabled", true)),
		"the busy door was dimmed while a stop could be pressed")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "the run never released the busy door")
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "the run hid the results it just played")
	var played := int(season.record.fixtures.played()) - settled
	assert_gt(played, 0, "the run settled no fixture to report")
	assert_eq(screen.state.roundup.size(), played,
		"the results sheet dropped a fixture the run settled")
	assert_true(str(screen.state.advance_notice).contains(FixtureCalendar.day_label(target)),
		"the calendar lost its result line")
	screen.click("continue")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR,
		"CONTINUE on the results did not return to the calendar")
	assert_eq(str(screen.state.day), target, "the calendar dropped the target day")
	assert_eq(str(season.save.current_date()), target, "the clock did not land on the target")
	screen.queue_free()


func test_a_run_that_ends_the_season_opens_the_podium() -> void:
	var season := _fresh("ui_podium")
	var target := _drain_except_today(season)
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_CALENDAR
	screen.state.month = str(season.save.current_date()).substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.state.month = target.substr(0, 7)
	screen.refresh()
	screen.click(LeagueBusy.ADVANCE)
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "a finished run did not open the podium")
	screen.queue_free()


func test_stopping_before_any_day_begins_lands_on_the_clock_date() -> void:
	var season := _fresh("stop_early")
	var current := str(season.save.current_date())
	var target := CalendarArithmetic.add_days(current, 9)
	var job := LeagueSeasonAdvance.to_date(season, target)
	job.request_stop()
	var result: Dictionary = job.run_to_end()
	assert_true(bool(result.get("stopped", false)), "an early stop did not report stopped")
	assert_eq(str(season.save.current_date()), current, "an early stop moved the clock")
	assert_eq(str(result.get("date", "")), current, "an early stop landed on another day")
	assert_eq(int((result.get("played", []) as Array).size()), 0,
		"an early stop played a fixture")


func test_stopping_during_a_day_settles_it_and_lands_on_the_next_date() -> void:
	var season := _fresh("stop_midday")
	var current := str(season.save.current_date())
	var target := CalendarArithmetic.add_days(current, 10)
	var job := LeagueSeasonAdvance.to_date(season, target)
	var before := SeasonAdvanceConstraints.snapshot(season)
	var guard := 0
	while not job.finished() and guard < 4:
		job.step(LeagueBusyJob.BUDGET_USEC)
		guard += 1
	job.request_stop()
	var result: Dictionary = job.run_to_end()
	var landed := str(season.save.current_date())
	assert_true(bool(result.get("stopped", false)), "a mid-run stop did not report stopped")
	assert_true(landed > current, "a mid-run stop did not move past the start day")
	assert_true(landed <= target, "a mid-run stop landed past the target")
	assert_eq(int(season.record.fixtures.pending_upto(CalendarArithmetic.add_days(landed, -1)).size()),
		0, "a stopped run left an unplayed fixture before the clock")
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "start": current, "stopped": true, "before": before})
	assert_true(bool(report.get("ok", false)),
		"a stopped run reported %s" % JSON.stringify(report.get("breaches")))


func test_the_stop_door_reads_the_days_remaining_and_flips_to_stopping() -> void:
	var season := _fresh("ui_stop")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_CALENDAR
	screen.touch = false
	var current := str(season.save.current_date())
	var target := CalendarArithmetic.add_days(current, 5)
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.refresh()
	screen.click(LeagueBusy.ADVANCE)
	assert_eq(str(_item(screen.buttons, LeagueBusy.ADVANCE).get("label", "")), "STOP · 5",
		"the stop door did not count the days remaining at the start")
	assert_true(bool(_item(screen.buttons, "back").get("disabled", false)),
		"the BACK door stayed live during an advance")
	var view := screen.current_view()
	var adv: Dictionary = view.get("advance", {})
	assert_eq(str(adv.get("current", "")),
		FixtureCalendar.day_label(str(season.save.current_date())),
		"the caption did not name the current date")
	assert_eq(int(adv.get("remaining", -1)), 5, "the caption did not count the days left")
	LeagueBusy.tick(screen, 0.0)
	var job: LeagueBusyJob = screen.get("busy_job")
	var guard := 0
	while job != null and not job.finished() \
			and int(season.record.fixtures.played()) == 0 and guard < 40:
		job.step(LeagueBusyJob.BUDGET_USEC)
		guard += 1
	assert_gt(int(season.record.fixtures.played()), 0,
		"the run settled no fixture before the stop")
	assert_not_null(job, "the advance door kept no job to stop")
	assert_false(job != null and job.finished(),
		"the run finished before a stop could be pressed")
	screen.click(LeagueBusy.ADVANCE)
	assert_true(bool(screen.busy_stop), "the stop press did not flip the door")
	var label := str(_item(screen.buttons, LeagueBusy.ADVANCE).get("label", ""))
	assert_eq(label, "%s STOPPING" % ChromeRhythm.PENDING,
		"the door did not read STOPPING: %s" % label)
	assert_true(bool(_item(screen.buttons, LeagueBusy.ADVANCE).get("disabled", false)),
		"a stopping door stayed live")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "the stopped run never released the busy door")
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT,
		"a stopped run that settled a day hid its results")
	assert_false(screen.state.roundup.is_empty(), "the stopped run reported no fixture")
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"a stopped run lost its landing line: %s" % str(screen.state.advance_notice))
	assert_true(str(screen.state.advance_notice).contains(
		FixtureCalendar.day_label(str(season.save.current_date()))),
		"the landing line named another day")
	screen.click("continue")
	LeagueBusy.run_to_end(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR,
		"CONTINUE on the stopped run's results did not return to the calendar")
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"the calendar lost the stopped run's landing line")
	screen.queue_free()


func test_escape_stops_on_desktop_and_is_ignored_on_touch() -> void:
	var season := _fresh("ui_escape")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_CALENDAR
	var current := str(season.save.current_date())
	var target := CalendarArithmetic.add_days(current, 6)
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.touch = true
	screen.refresh()
	screen.click(LeagueBusy.ADVANCE)
	screen.text_key(KEY_ESCAPE, 0)
	assert_false(bool(screen.busy_stop), "a touch Esc stopped the advance")
	screen.text_key(KEY_BACKSPACE, 0)
	assert_false(bool(screen.busy_stop), "Backspace stopped the advance")
	screen.touch = false
	screen.text_key(KEY_ESCAPE, 0)
	assert_true(bool(screen.busy_stop), "a desktop Esc did not stop the advance")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "the Esc stop never released the busy door")
	screen.queue_free()


func test_an_android_back_press_stays_quiet_during_an_advance() -> void:
	var season := _fresh("back_quiet")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_CALENDAR
	var current := str(season.save.current_date())
	var target := CalendarArithmetic.add_days(current, 4)
	screen.state.month = target.substr(0, 7)
	LeagueCalendar.open(screen)
	screen.state.day = target
	screen.refresh()
	screen.click(LeagueBusy.ADVANCE)
	var game := FakeBackGame.new()
	game.screen = screen
	assert_eq(BackPress.press(game), "advance", "the phone back press walked another step")
	assert_false(bool(screen.busy_stop), "the phone back press stopped the advance")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.busy, "the quiet back press left the door busy")
	game.screen = null
	assert_eq(BackPress.press(game), "menu", "a quiet league screen ate the back press")
	screen.queue_free()


func _drain_except_today(season: LeagueSeason) -> String:
	var current := str(season.save.current_date())
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff <> ?;", [current])
	season.record.standings.recompute()
	return CalendarArithmetic.add_days(current, 3)


func _fake(season: LeagueSeason) -> FakeCalendarScreen:
	var out := FakeCalendarScreen.new()
	out.season = season
	return out


class FakeCalendarScreen:
	var state := LeagueUiState.new()
	var season: LeagueSeason = null
	var touch := false


class FakeBackMenus:
	var league = null
	var opened := 0

	func active() -> bool:
		return false

	func open_menu() -> void:
		opened += 1


class FakeBackLeague:
	var screen = null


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

func _ids(report: Dictionary) -> Array:
	var out: Array = []
	for item in report.get("breaches", []):
		if not out.has(str(item.get("id", ""))):
			out.append(str(item.get("id", "")))
	return out


func test_the_registry_reads_seven_predicates() -> void:
	var counts := SeasonAdvanceConstraints.registry_counts()
	assert_eq(int(counts["total"]), 7, "the registry should hold seven predicates")
	assert_eq(int(counts["checked"]), 7, "every predicate carries a tier")
	assert_eq(int(counts["deferred"]), 0, "no predicate is deferred")
	assert_eq(SeasonAdvanceConstraints.checked_ids().size(), 7,
		"every tiered predicate needs a check")


func test_a_clean_save_has_no_live_mode_and_a_honest_gate() -> void:
	var season := _fresh("clean_state")
	var report := SeasonAdvanceConstraints.scan("state")
	assert_true(bool(report.get("ok", false)),
		"a clean save reported %s" % JSON.stringify(report.get("breaches")))
	var columns := {}
	for row in PLDatabase.rows("PRAGMA table_info(league_rules);"):
		columns[str(row["name"])] = true
	assert_false(columns.has("advance_mode"), "the rules row kept advance_mode")


func test_the_step_law_accepts_one_day_and_rejects_a_skip() -> void:
	var one := SeasonAdvanceConstraints.scan("step", {"from": "2026-08-15", "to": "2026-08-16"})
	assert_true(bool(one.get("ok", false)), "a one-day step was flagged")
	var skip := SeasonAdvanceConstraints.scan("step", {"from": "2026-08-15", "to": "2026-08-17"})
	assert_true(_ids(skip).has("C-ADV-01"), "a two-day step was not caught")


func test_a_target_run_lands_and_keeps_its_bounds() -> void:
	var season := _fresh("clean_target")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 7)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(bool(report.get("ok", false)),
		"a clean target run reported %s" % JSON.stringify(report.get("breaches")))
	assert_eq(str(season.save.current_date()), target, "the oracle saw another landing date")


func test_a_played_target_day_trips_the_exclusive_law() -> void:
	var season := _fresh("played_target")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 5)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff >= ? AND id = (SELECT id FROM league_fixture WHERE kickoff >= ? "
		+ "ORDER BY kickoff LIMIT 1);", [target, target])
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(_ids(report).has("C-ADV-03"), "a played target day slipped through")


func test_an_unplayed_past_day_trips_the_drained_law() -> void:
	var season := _fresh("drained")
	var before := SeasonAdvanceConstraints.snapshot(season)
	var target := CalendarArithmetic.add_days(str(season.save.current_date()), 5)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'pending' WHERE id = (SELECT id FROM league_fixture "
		+ "WHERE kickoff < ? AND status = 'played' ORDER BY kickoff DESC LIMIT 1);", [target])
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(_ids(report).has("C-ADV-04"), "an unplayed past day slipped through")
	assert_eq(str(report.get("scope", "")), "to_date", "the report named another scope")


func test_a_run_that_drains_the_season_still_passes_the_gate() -> void:
	var season := _fresh("drained_gate")
	var current := str(season.save.current_date())
	PLDatabase.execute(
		"UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0 "
		+ "WHERE kickoff <> ?;", [current])
	var target := CalendarArithmetic.add_days(current, 3)
	var before := SeasonAdvanceConstraints.snapshot(season)
	LeagueSeasonAdvance.to_date(season, target).run_to_end()
	var report := SeasonAdvanceConstraints.scan("to_date",
		{"season": season, "target": target, "before": before})
	assert_true(bool(report.get("ok", false)),
		"a drained run reported %s" % JSON.stringify(report.get("breaches")))
	assert_true(bool(SeasonAdvanceConstraints.scan("state").get("ok", false)),
		"a complete save failed the gate")


func test_an_unknown_scope_fails_closed() -> void:
	var report := SeasonAdvanceConstraints.scan("moon")
	assert_false(bool(report.get("ok", true)), "an unknown scope passed")
	assert_eq(str(report.get("reason", "")), "unknown_scope", "the scan named another reason")


func test_seeded_targets_keep_the_bounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED
	for index in range(FUZZ_TARGETS):
		var season := _fresh("fuzz_%d" % index)
		var span := rng.randi_range(1, 10)
		var target := CalendarArithmetic.add_days(str(season.save.current_date()), span)
		var watch := rng.randi_range(0, 1) == 1
		if watch:
			for fx in season.record.fixtures.all():
				if str(fx["kickoff"]) > str(season.save.current_date()) \
						and str(fx["kickoff"]) < target:
					season.set_watch(str(fx["id"]), true)
					break
		var before := SeasonAdvanceConstraints.snapshot(season)
		var result: Dictionary = LeagueSeasonAdvance.to_date(season, target).run_to_end()
		var report := SeasonAdvanceConstraints.scan("to_date",
			{"season": season, "target": target, "before": before})
		assert_true(bool(report.get("ok", false)),
			"target %d/%d reported %s" % [index, span, JSON.stringify(report.get("breaches"))])
		if not bool(result.get("complete", false)):
			assert_eq(str(season.save.current_date()), target,
				"target %d landed on another day" % index)
		assert_true(bool(SeasonAdvanceConstraints.scan("state").get("ok", false)),
			"fuzz save %d failed the state gate" % index)


func test_seeded_stops_land_on_a_settled_day_within_bounds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = FUZZ_SEED + 1
	for index in range(FUZZ_TARGETS):
		var season := _fresh("fuzz_stop_%d" % index)
		var start := str(season.save.current_date())
		var span := rng.randi_range(2, 12)
		var target := CalendarArithmetic.add_days(start, span)
		var cross := rng.randi_range(1, 4)
		var before := SeasonAdvanceConstraints.snapshot(season)
		var job := LeagueSeasonAdvance.to_date(season, target)
		var guard := 0
		while not job.finished() and guard < cross:
			job.step(LeagueBusyJob.BUDGET_USEC)
			guard += 1
		job.request_stop()
		var result: Dictionary = job.run_to_end()
		var landed := str(season.save.current_date())
		assert_true(landed >= start and landed <= target,
			"stopped run %d landed on %s outside %s..%s" % [index, landed, start, target])
		var report := SeasonAdvanceConstraints.scan("to_date",
			{"season": season, "target": target, "start": start,
				"stopped": bool(result.get("stopped", false)), "before": before})
		assert_true(bool(report.get("ok", false)),
			"stopped run %d reported %s" % [index, JSON.stringify(report.get("breaches"))])
