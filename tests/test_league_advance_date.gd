extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_advance_date_1102")
var CACHE_DIR := TestScratch.dir("cache_advance_date_1102")
const SEED := 1102
const FUZZ_SEED := 1100
const FUZZ_TARGETS := 5
class WatchLandingHost extends RefCounted:
	var game = null
	var season: LeagueSeason = null
	var layer = null
	var screen: LeagueScreen = null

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
	assert_eq(str(result.get("stop", "")), "stopped", "an early stop did not name the stop")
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


func test_a_complete_save_needs_a_drained_full_cycle_in_a_multi_cycle_world() -> void:
	var season := _fresh("multi_cycle_gate")
	PLDatabase.execute(
		"INSERT INTO save_competition (competition_id, active, position, detail, pending_detail) "
		+ "VALUES ('BSA', 1, 1, 'fast', '');")
	PLDatabase.execute("UPDATE save_meta SET value = 'complete' WHERE key = 'status';")
	var report := SeasonAdvanceConstraints.scan("state")
	assert_true(_ids(report).has("C-ADV-05"),
		"a complete multi-cycle save with a pending Full cycle was not caught")
	PLDatabase.execute("UPDATE league_fixture SET status = 'played', home_goals = 1, away_goals = 0;")
	var green := SeasonAdvanceConstraints.scan("state")
	assert_true(bool(green.get("ok", false)),
		"a drained Full cycle failed the multi-cycle gate: %s" % JSON.stringify(green.get("breaches")))
	assert_true(season != null, "the multi-cycle gate season did not restore")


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
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS_HUB,
		"the news stop landed elsewhere")
	assert_eq(str(screen.state.news_filter.get("lens", "")), "following",
		"the news stop did not open the following lens")
	LeagueSeasonDoors.finish_auto(screen, _result_job({"stop": "stopped",
		"end": str(season.save.current_date())}))
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"the stopped stop lost its notice")
	screen.queue_free()


func test_watch_briefing_skip_from_a_results_roundup_lands_on_todays_fixtures() -> void:
	var season := _fresh("watch_skip_hub")
	var date := str(season.save.current_date())
	var rows := season.record.fixtures.on(date)
	assert_gte(rows.size(), 2, "the opening day holds too few fixtures")
	var held: Dictionary = rows[0]
	var other: Dictionary = rows[1]
	var fixture_id := str(held["id"])
	var other_id := str(other["id"])
	season.set_watch(fixture_id, true)
	season.set_watch(other_id, true)
	assert_false(season.start_watch(fixture_id).is_empty(), "the watch did not start")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = season.report(fixture_id)
	screen.state.roundup = [season.report(fixture_id)]
	screen.state.report_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter_date = date
	screen.state.month = "1999-01"
	screen.nav.push({"mode": LeagueScreen.MODE_REPORT})
	screen.visible = true
	var host := WatchLandingHost.new()
	host.season = season
	host.screen = screen
	var watch := LeagueWatch.new(host)
	watch.briefing = {"fixture": fixture_id}
	watch.skip_briefing()
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "SKIP did not land on Today's Fixtures")
	assert_true(screen.state.report.is_empty(), "SKIP kept a stale report")
	assert_true(screen.state.roundup.is_empty(), "SKIP kept a stale roundup")
	assert_eq(var_to_str(screen.state.report_filter),
		var_to_str({"league": "", "interest": false}), "SKIP kept the old report filters")
	assert_true(screen.nav.is_empty(), "SKIP left league history behind")
	assert_false(LeagueDoors.can_back(screen), "SKIP left BACK live at the hub root")
	assert_eq(str(season.save.current_date()), date, "SKIP moved the clock")
	assert_eq(screen.state.month, date.substr(0, 7), "SKIP left the hub on an old month")
	assert_eq(var_to_str(screen.state.hub_filter),
		var_to_str({"league": "PL", "interest": true}), "SKIP reset same-day hub filters")
	assert_eq(str(season.record.fixtures.one(fixture_id)["status"]), "played",
		"SKIP did not settle the briefed fixture")
	assert_eq(season.watching_fixture, "", "SKIP left the season waiting for the fixture")
	assert_ne(str(season.record.fixtures.one(other_id)["status"]), "played",
		"SKIP settled another Watch fixture")
	screen.queue_free()


func test_watch_briefing_back_from_toi_news_lands_on_todays_fixtures() -> void:
	var season := _fresh("watch_back_hub")
	var date := str(season.save.current_date())
	var fx := _fixture_today(season)
	assert_false(fx.is_empty(), "the opening day has no fixture")
	var fixture_id := str(fx["id"])
	season.set_watch(fixture_id, true)
	assert_false(season.start_watch(fixture_id).is_empty(), "the watch did not start")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	screen.mode = LeagueScreen.MODE_INTEREST_NEWS
	screen.state.report = {"fixture": {}}
	screen.state.roundup = [{"fixture": {}}]
	screen.state.report_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter_date = "2020-01-01"
	screen.state.month = "1999-01"
	screen.nav.push({"mode": LeagueScreen.MODE_INTEREST_NEWS})
	screen.visible = true
	var host := WatchLandingHost.new()
	host.season = season
	host.screen = screen
	var watch := LeagueWatch.new(host)
	watch.briefing = {"fixture": fixture_id}
	watch.back_from_briefing()
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not land on Today's Fixtures")
	assert_true(screen.state.report.is_empty(), "BACK kept a stale report")
	assert_true(screen.state.roundup.is_empty(), "BACK kept a stale roundup")
	assert_eq(var_to_str(screen.state.report_filter),
		var_to_str({"league": "", "interest": false}), "BACK kept the old report filters")
	assert_true(screen.nav.is_empty(), "BACK left league history behind")
	assert_false(LeagueDoors.can_back(screen), "BACK left BACK live at the hub root")
	assert_eq(str(season.record.fixtures.one(fixture_id)["status"]), "pending",
		"BACK settled the briefed fixture")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"BACK cleared the WATCH flag")
	assert_eq(season.watching_fixture, "", "BACK left the season waiting for the fixture")
	assert_eq(var_to_str(screen.state.hub_filter),
		var_to_str({"league": "", "interest": false}), "BACK kept hub filters from an old day")
	assert_eq(screen.state.month, date.substr(0, 7), "BACK left the hub on an old month")
	assert_eq(str(season.save.current_date()), date, "BACK moved the clock")
	screen.queue_free()


func test_finish_auto_fixtures_pause_lands_on_todays_fixtures() -> void:
	var season := _fresh("finish_auto_fixtures")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	var date := str(season.save.current_date())
	var fx: Dictionary = season.record.fixtures.all()[0]
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = season.report(str(fx["id"]))
	screen.state.roundup = [season.report(str(fx["id"]))]
	screen.state.report_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter_date = date
	screen.state.month = "1999-01"
	screen.nav.push({"mode": LeagueScreen.MODE_REPORT})
	screen.refresh()
	LeagueSeasonDoors.finish_auto(screen, _result_job({"stop": "fixtures",
		"play": false, "date": date, "pending": [fx]}))
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a fixtures pause left the old sheet")
	assert_true(screen.state.report.is_empty(), "a fixtures pause kept a stale report")
	assert_true(screen.state.roundup.is_empty(), "a fixtures pause kept a stale roundup")
	assert_eq(var_to_str(screen.state.report_filter),
		var_to_str({"league": "", "interest": false}), "a fixtures pause kept report filters")
	assert_true(screen.nav.is_empty(), "a fixtures pause left league history behind")
	assert_false(LeagueDoors.can_back(screen), "a fixtures pause left BACK live at the hub root")
	assert_eq(screen.state.month, date.substr(0, 7),
		"a fixtures pause left the hub on an old month")
	assert_eq(var_to_str(screen.state.hub_filter),
		var_to_str({"league": "PL", "interest": true}), "a fixtures pause reset same-day filters")
	screen.queue_free()


func test_finish_auto_stop_from_news_lands_on_todays_fixtures() -> void:
	var season := _fresh("finish_auto_stop_news")
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.season = season
	var date := str(season.save.current_date())
	screen.mode = "interest_news"
	screen.state.report = {"fixture": {}}
	screen.state.roundup = [{"fixture": {}}]
	screen.state.report_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter = {"league": "PL", "interest": true}
	screen.state.hub_filter_date = "2020-01-01"
	screen.state.month = "1999-01"
	screen.nav.push({"mode": "interest_news"})
	screen.refresh()
	LeagueSeasonDoors.finish_auto(screen, _result_job({"stop": "stopped", "end": date}))
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a STOP pause left ToI News")
	assert_true(str(screen.state.advance_notice).begins_with("STOPPED AT"),
		"a STOP pause lost its notice")
	assert_true(screen.state.report.is_empty(), "a STOP pause kept a stale report")
	assert_true(screen.state.roundup.is_empty(), "a STOP pause kept a stale roundup")
	assert_eq(var_to_str(screen.state.report_filter),
		var_to_str({"league": "", "interest": false}), "a STOP pause kept report filters")
	assert_true(screen.nav.is_empty(), "a STOP pause left league history behind")
	assert_false(LeagueDoors.can_back(screen), "a STOP pause left BACK live at the hub root")
	assert_eq(var_to_str(screen.state.hub_filter),
		var_to_str({"league": "", "interest": false}), "a STOP pause kept filters from an old day")
	assert_eq(screen.state.month, date.substr(0, 7),
		"a STOP pause left the hub on an old month")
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
