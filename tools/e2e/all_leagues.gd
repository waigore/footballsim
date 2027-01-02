extends SceneTree

## Headless e2e smoke leg 2: a Full/Fast world save (Premier League in Full
## detail, the remaining shipped leagues in Fast detail, English domestic cups,
## European continental play, European season start), auto-simmed for 21
## calendar days.
##   godot --headless --path . --script res://tools/e2e/all_leagues.gd
##
## Proves the Full/Fast world-boot path (one save, one clock, every calendar),
## the Continue/auto settlement across Full and Fast competitions, and a
## multi-week calendar advance — none of which the derby leg touches. No pitch,
## HUD, team select or watched matches: every fixture stays on Auto, so one
## Continue settles every league due that day.
##
## Exits 0 once the clock is at least 21 days past day one and every fixture due
## in that window is played among the leagues that have fixtures in the window;
## leagues whose calendar sits outside the window (e.g. August openers when the
## shared clock opened in January for a calendar-year league) are skipped so the
## wall budget stays honest. Non-zero otherwise.
##
## Pre-season friendlies are dropped from the save before the first Continue:
## every club gets one minted at boot, so they are most of the matches played in
## the window while no census or assertion here reads them. Leaving them in
## spends the wall budget on matches this leg never checks; their flows have
## their own suite.

const SEED := 1200
const WINDOW_DAYS := 21
const FULL_LEAGUE := "PL"
const CUP_COUNTRIES := ["England"]
const SEASON_START := "europe"
## The e2e-smoke job is a 4-minute box shared by both legs and the import step.
## The legs run concurrently, so this leg's 180 s allotment (≈57-130 s on CI,
## depending on the runner) plus ~30 s of setup still ends inside the box with a
## readable failure message, independent of the derby leg's 130 s.
## The budget is checked while the clock advances and once more on exit, so a
## leg that overruns while settling the final day cannot report OK.
const WALL_BUDGET_SEC := 180.0
const MAX_STEPS := 400

var started := 0
var scratch: E2EScratch = null
var gate: E2ERuntimeGate = null
var failed := false

func _init() -> void:
	started = Time.get_ticks_msec()
	gate = E2ERuntimeGate.new()
	gate.attach("all-leagues")
	scratch = E2EScratch.new()
	scratch.setup("all-leagues", false, false)

	var job := LeagueSeasonBoot.begin_create("Smoke All Leagues", "generated", "",
		SEED, [FULL_LEAGUE], true, CUP_COUNTRIES, true, false, SEASON_START, [], false, [], true)
	var created: Variant = job.run_to_end()
	var season := created as LeagueSeason if not job.failed else null
	if season == null:
		_fail("the all-league world season was not created (%s)" % str(job.error))
		return
	var save := season.save
	var full: Array = []
	var fast: Array = []
	for raw in save.competition_ids():
		if save.detail_of(str(raw)) == CompetitionDetail.DETAIL_FAST:
			fast.append(str(raw))
		else:
			full.append(str(raw))
	var shipped: int = LeaguePyramidLinks.shipped().size()
	print("SMOKE2 competitions=%d full=%s fast=%d" % [
		shipped, ",".join(PackedStringArray(full)), fast.size()])
	if not save.is_world():
		_fail("the smoke save did not boot as a Full/Fast world save")
		season.close()
		return
	if not full.has(FULL_LEAGUE):
		_fail("%s is not in Full detail (full=%s)" % [
			FULL_LEAGUE, ",".join(PackedStringArray(full))])
		season.close()
		return
	if fast.size() < 2:
		_fail("the world save carries %d Fast-detail league(s), not the remaining shipped leagues" % fast.size())
		season.close()
		return
	if not LeagueCup.cups_enabled(save) or not LeagueCup.country_cups_enabled(save, "England"):
		_fail("English domestic cups are not enabled on the world save")
		season.close()
		return
	if not LeagueSaveMeta.uefa_on(save):
		_fail("UEFA competitions are not enabled on the world save")
		season.close()
		return
	var selected: Array = save.competition_ids()
	if selected.size() < shipped:
		_fail("the world save runs %d competitions of the %d shipped" % [selected.size(), shipped])
		season.close()
		return
	var dropped := _drop_friendlies()
	print("SMOKE2 friendlies dropped=%d" % dropped)

	var start: String = season.save.current_date()
	var target := FixtureCalendar.add_days(start, WINDOW_DAYS)
	print("SMOKE2 season created date=%s target=%s fixtures=%d create=%.1fs" % [
		start, target, season.record.fixtures.unplayed(),
		float(Time.get_ticks_msec() - started) / 1000.0])
	var steps := 0
	# The window is a fixed 21 calendar days from day one. Leagues that open
	# months later (European August calendars when a calendar-year league set
	# day one to January) sit outside it and are skipped in the census below,
	# so the wall budget does not chase a six-month Continue race.
	while not _window_closed(season, start):
		if _wall_exceeded():
			season.close()
			return
		var step := season.advance()
		if not bool(step.get("ok", false)):
			_fail("Continue refused at %s" % season.save.current_date())
			season.close()
			return
		var pending: Array = step.get("pending", [])
		if not pending.is_empty():
			_fail("%d fixture(s) waited for a watch; every fixture must stay on Auto" % pending.size())
			season.close()
			return
		if bool(step.get("complete", false)):
			_fail("the season finished on %s, before the %d-day window closed" % [
				season.save.current_date(), WINDOW_DAYS])
			season.close()
			return
		steps += 1
		print("SMOKE2 continue %d date=%s played=%d wall=%.1fs" % [
			steps, season.save.current_date(), (step.get("played", []) as Array).size(),
			float(Time.get_ticks_msec() - started) / 1000.0])
		if steps > MAX_STEPS:
			_fail("the clock did not advance %d days in %d Continues" % [WINDOW_DAYS, MAX_STEPS])
			season.close()
			return

	var end: String = season.save.current_date()
	if _wall_exceeded():
		season.close()
		return
	var advanced := FixtureCalendar.days_from(end) - FixtureCalendar.days_from(start)
	if advanced < WINDOW_DAYS:
		_fail("the clock moved %d calendar days, not %d" % [advanced, WINDOW_DAYS])
		season.close()
		return

	var late_total := 0
	var due_by: Dictionary = {}
	for fx in season.record.fixtures.all(-1, ""):
		var kickoff := str(fx["kickoff"])
		if kickoff < start or kickoff >= end:
			continue
		var cid := str(fx["competition_id"])
		due_by[cid] = int(due_by.get(cid, 0)) + 1
		if str(fx["status"]) != "played":
			printerr("SMOKE2 unplayed %s %s %s v %s" % [
				cid, kickoff, fx["home_club_id"], fx["away_club_id"]])
			late_total += 1
	var due_ids: Array = due_by.keys()
	due_ids.sort()
	var census: Array = []
	var skipped: Array = []
	var full_in_window := 0
	var fast_in_window := 0
	for raw in due_ids:
		var cid := str(raw)
		census.append("%s=%d" % [cid, int(due_by[cid])])
		if save.detail_of(cid) == CompetitionDetail.DETAIL_FAST:
			fast_in_window += 1
		else:
			full_in_window += 1
	for raw in selected:
		if not due_by.has(str(raw)):
			skipped.append(str(raw))
	if census.size() < 2:
		_fail("fewer than 2 leagues had fixtures due in the %d-day window (in-window=%s skipped=%s)" % [
			WINDOW_DAYS, ",".join(PackedStringArray(census)),
			",".join(PackedStringArray(skipped))])
		season.close()
		return
	if full_in_window == 0 or fast_in_window == 0:
		_fail("the %d-day window did not cover both Full and Fast leagues (full=%d fast=%d in-window=%s)" % [
			WINDOW_DAYS, full_in_window, fast_in_window, ",".join(PackedStringArray(census))])
		season.close()
		return
	if late_total > 0:
		_fail("%d due match(es) went unplayed across %d in-window leagues" % [
			late_total, census.size()])
		season.close()
		return

	var state := season.state()
	var tables: Dictionary = state.get("tables", {})
	var short_form := 0
	for entry in census:
		var cid := str(entry).split("=")[0]
		for row in tables.get(cid, []):
			var marks: Array = (row as Dictionary).get("form", [])
			var expected: int = mini(int(row.get("played", 0)), LeagueFormGuide.LAST)
			if marks.size() != expected:
				short_form += 1
	if short_form > 0:
		_fail("%d table row(s) read a form that is not their played count (max %d)" % [
			short_form, LeagueFormGuide.LAST])
		season.close()
		return

	var played := 0
	for cid in selected:
		played += season.record.fixtures.played(str(cid))
	var wall := float(Time.get_ticks_msec() - started) / 1000.0
	print("SMOKE2 OK leagues=%d in_window=%d full_in_window=%d fast_in_window=%d skipped=%s start=%s end=%s days=%d steps=%d played=%d due=%s wall=%.1fs" % [
		selected.size(), census.size(), full_in_window, fast_in_window,
		",".join(PackedStringArray(skipped)) if not skipped.is_empty() else "-",
		start, end, advanced, steps, played,
		",".join(PackedStringArray(census)), wall])
	if not gate.check("window_closed"):
		season.close()
		_clean()
		quit(1)
		return
	season.close()
	_clean()
	quit(0)

## True once the shared clock has advanced at least WINDOW_DAYS from day one.
## Leagues that have not opened yet are left for the census skip path, not a
## longer Continue race.
func _window_closed(season: LeagueSeason, start: String) -> bool:
	var days := FixtureCalendar.days_from(season.save.current_date()) \
		- FixtureCalendar.days_from(start)
	return days >= WINDOW_DAYS

## True when the leg has spent its wall allotment; prints and returns so the
## caller can stop before the job timeout cuts the message off.
func _wall_exceeded() -> bool:
	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	if elapsed <= WALL_BUDGET_SEC:
		return false
	_fail("the 21-day window did not close in %.0fs" % elapsed)
	return true

## Delete the boot-minted friendly fixtures (and the rows hanging off them)
## from this leg's private save. Friendlies have their own suite; this leg
## asserts the competitions it censuses, so their matches only burn wall time.
## Returns how many fixtures were dropped.
func _drop_friendlies() -> int:
	var ids: Array = Friendlies.competition_ids()
	if ids.is_empty():
		return 0
	var marks := ",".join(PackedStringArray(ids.map(func(id): return "'" + str(id) + "'")))
	var fixture_marks := "SELECT id FROM league_fixture WHERE competition_id IN (%s)" % marks
	PLDatabase.execute("DELETE FROM match_event WHERE fixture_id IN (%s);" % fixture_marks)
	PLDatabase.execute("DELETE FROM goal_highlight WHERE fixture_id IN (%s);" % fixture_marks)
	PLDatabase.execute("DELETE FROM league_table WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM league_player_stat WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM league_discipline WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM league_absence WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM cup_round WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM cup_tie WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM competition_member WHERE competition_id IN (%s);" % marks)
	var row := PLDatabase.row("SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id IN (%s);" % marks)
	PLDatabase.execute("DELETE FROM league_fixture WHERE competition_id IN (%s);" % marks)
	var dropped := int(row.get("n", 0))
	PLRepository.shared().invalidate()
	return dropped

## Report a failed leg and leave with a non-zero code — the tree never stops on
## its own, so every failure path must quit here.
func _fail(reason: String) -> void:
	if failed:
		return
	failed = true
	printerr("SMOKE2 FAIL " + reason)
	_clean()
	quit(1)

func _clean() -> void:
	LeagueSave.close()
	scratch.cleanup()
	gate.detach()
