extends SceneTree

const SEED := 60
const CLUBS := ["ENG-MUN1", "ESP-RMA1"]
const COMPETITIONS := ["PL", "LL"]
const MAX_STEPS := 400
const MAX_IDLE_FRAMES := 12000
const WALL_BUDGET_SEC := 900.0
const FRIENDLY_PREFIX := "fr-"

var started := 0
var failed := false
var closed := false
var gate: E2ERuntimeGate = null
var scratch: E2EScratch = null
var season = null
var scene: Node2D = null
var screen = null
var real_watches := 0
var skipped_watches := 0
var news_stops := 0
var news_continues := 0
var live_fixture := ""
var live_score: Array = []


func _init() -> void:
	call_deferred("_toi_run")


func _toi_run() -> void:
	started = Time.get_ticks_msec()
	gate = E2ERuntimeGate.new()
	gate.attach("toi-august")
	scratch = E2EScratch.new()
	scratch.setup("toi-august", false, false)
	seed(SEED)

	if not await _boot_scene():
		return
	if not await _create_and_open():
		return
	if not await _phase1_calendar_friendly_stop():
		return
	if not await _phase2_calendar_advance_and_stop():
		return
	if not await _phase3_auto_continue_stop():
		return
	if not await _phase4_continue_to_horizon():
		return
	if not _assert_final_state():
		return
	_check_gate("finish")
	if failed:
		return
	print("TOI_AUGUST_OK real_watches=%d skipped_watches=%d news_stops=%d news_continues=%d date=%s wall=%.1fs" % [
		real_watches, skipped_watches, news_stops, news_continues,
		str(season.save.current_date()), _elapsed()])
	_shutdown(0)


func _elapsed() -> float:
	return float(Time.get_ticks_msec() - started) / 1000.0


func _require(ok: bool, message: String) -> bool:
	if ok:
		return true
	_fail(message)
	return false


func _fail(message: String) -> void:
	if failed:
		return
	failed = true
	printerr("TOI FAIL: %s" % message)
	_shutdown(1)


func _check_gate(phase: String) -> bool:
	if gate == null:
		return true
	if gate.check(phase):
		return true
	_fail("runtime gate reported an unexpected error in %s" % phase)
	return false


func _shutdown(code: int) -> void:
	if closed:
		return
	closed = true
	if gate != null:
		gate.detach()
	if season != null:
		LeagueSave.close()
		season = null
	if scene != null:
		scene.queue_free()
		scene = null
	if scratch != null:
		scratch.cleanup()
	quit(code)


func _boot_scene() -> bool:
	scene = load("res://scenes/main.tscn").instantiate() as Node2D
	if scene == null:
		_fail("the main scene did not instantiate")
		return false
	root.add_child(scene)
	await _toi_frames(6)
	scene.menus.shell.prefs_path = scratch.prefs_path
	await _toi_frames(2)
	if not _check_gate("boot"):
		return false
	if not _require(scene.menus != null and scene.menus.league != null, "main scene has no league host"):
		return false
	return true


func _create_and_open() -> bool:
	season = LeagueSeason.create("ToI August", "generated", "", SEED, COMPETITIONS,
		false, [], false, false, "europe")
	if season == null:
		_fail("the season was not created (%s)" % LeagueSave.last_error)
		return false
	var selected: Array = season.save.competition_ids()
	if selected.size() != COMPETITIONS.size() or not selected.has("PL") or not selected.has("LL"):
		_fail("the save runs %s, not only PL and LL" % ", ".join(PackedStringArray(selected)))
		return false
	for key in ["cups", "uefa", "conmebol"]:
		if str(season.save.meta.get(key, "off")) == "on":
			_fail("the save enabled %s" % key)
			return false
	var start: String = str(season.save.current_date())
	var horizon := _horizon(start)
	if not _require(start < horizon, "season did not open before %s (start=%s)" % [horizon, start]):
		return false
	var friendlies := _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE kickoff >= ? AND kickoff < ? AND status <> 'played';",
		[start, _add_days(start, 21)])
	if not _require(friendlies > 0, "no minted pre-season friendlies found"):
		return false

	scene.menus.league.show_season(season)
	await _toi_frames(2)
	screen = scene.menus.league.screen
	if not _require(screen.season == season, "show_season did not bind the season to LeagueScreen"):
		return false
	var setup_confirm := LeagueSetupSheet.confirm_of(screen)
	if setup_confirm != null and setup_confirm.is_open():
		screen.click("setup_no")
		await _toi_frames(1)
	if screen.mode == "setup":
		screen.click("setup:skip")
		await _toi_frames(1)
	if screen.mode != screen.MODE_HUB:
		screen.click("nav:fixtures")
		await _toi_frames(1)
	if not _require(screen.mode == screen.MODE_HUB, "league screen did not land on MODE_HUB"):
		return false

	for club in CLUBS:
		if not _require(season.set_interest(str(club), true), "follow failed for %s" % club):
			return false
		LeagueSeasonDoors.set_interest(screen, str(club), true)
	if not _require(LeagueInterest.set_auto_advance(season.save, true), "auto advance failed to turn on"):
		return false
	await _toi_frames(1)
	var followed: Array = LeagueInterest.ids(season.save)
	if followed.size() != CLUBS.size() or not followed.has(CLUBS[0]) or not followed.has(CLUBS[1]):
		_fail("followed clubs are %s" % ", ".join(PackedStringArray(followed)))
		return false
	print("TOI boot start=%s horizon=%s friendlies=%d clubs=%s" % [
		start, horizon, friendlies, ",".join(PackedStringArray(CLUBS))])
	return true



func _horizon(start: String) -> String:
	if start.length() < 10:
		return ""
	var year := int(start.substr(0, 4))
	var horizon := "%04d-08-31" % year
	if start > horizon:
		horizon = "%04d-08-31" % (year + 1)
	return horizon


func _add_days(date: String, days: int) -> String:
	return FixtureCalendar.add_days(date, days)


func _toi_frames(n: int) -> void:
	for i in range(n):
		await process_frame


func _count(sql: String, bindings: Array = []) -> int:
	var row := PLDatabase.row(sql, bindings)
	return int(row.get("n", 0))


func _rows(sql: String, bindings: Array = []) -> Array:
	return PLDatabase.rows(sql, bindings)


func _latest_unplayed_watched_before(date: String) -> int:
	return _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1 AND status <> 'played' AND kickoff < ?;",
		[date])


func _unplayed_before(date: String) -> int:
	return _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE status <> 'played' AND kickoff < ?;", [date])


func _fixture_row(fixture_id: String) -> Dictionary:
	return PLDatabase.row(
		"SELECT id, competition_id, kickoff, status, watched, home_club_id, away_club_id, home_goals, away_goals FROM league_fixture WHERE id = ?;",
		[fixture_id])


func _followed_club(fixture_row: Dictionary) -> bool:
	return CLUBS.has(str(fixture_row.get("home_club_id", ""))) or CLUBS.has(str(fixture_row.get("away_club_id", "")))


func _is_friendly(row: Dictionary) -> bool:
	return Friendlies.fixture_is_friendly(row)


func _first_unplayed_followed_friendly(from_date: String, strictly_after := false) -> Dictionary:
	var op := ">" if strictly_after else ">="
	var rows := _rows(
		"SELECT * FROM league_fixture WHERE status <> 'played' AND kickoff %s ? ORDER BY kickoff, id;" % op,
		[from_date])
	for row in rows:
		if _is_friendly(row) and _followed_club(row):
			return row
	return {}


func _pending_watched_today(date: String) -> int:
	return _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1 AND status <> 'played' AND kickoff = ?;",
		[date])


func _watched_today_played(date: String) -> int:
	return _count(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1 AND status = 'played' AND kickoff = ?;",
		[date])


func _attention_empty(date: String) -> bool:
	return LeagueSeasonAdvance._attention(season, date).is_empty()


func _is_clean_day(date: String) -> bool:
	if NewsQuery.has_unread(season.save, date):
		return false
	if not _attention_empty(date):
		return false
	return true


func _busy() -> bool:
	return bool(screen.busy)


func _door_button(id: String) -> Dictionary:
	for item in screen.buttons:
		if str(item.get("id", "")) == id:
			return item
	return {}


func _door_label(id: String) -> String:
	return str(_door_button(id).get("label", ""))


func _door_disabled(id: String) -> bool:
	return bool(_door_button(id).get("disabled", false))


func _click_continue_and_wait() -> int:
	screen.click("continue")
	return await _wait_idle()


func _wait_idle(max_frames: int = MAX_IDLE_FRAMES) -> int:
	var frames := 0
	while frames < max_frames:
		await process_frame
		frames += 1
		if not _busy():
			return frames
		if failed:
			return frames
	_fail("busy did not settle within %d frames" % max_frames)
	return frames


func _wait_busy_active(door: String, stop_ok: bool, stopping: bool, max_frames: int = 240) -> bool:
	var frames := 0
	while frames < max_frames:
		await process_frame
		frames += 1
		if failed:
			return false
		if not _busy():
			continue
		if str(screen.busy_door) != door:
			continue
		if stop_ok != bool(screen.get_meta("busy_stop_ok", false)):
			continue
		if bool(screen.busy_stop) != stopping:
			continue
		if screen.busy_job == null:
			continue
		return true
	return false


func _pick_calendar_day(target: String) -> bool:
	if screen.mode != screen.MODE_CALENDAR:
		screen.click("nav:calendar")
		await _toi_frames(1)
	if not _require(screen.mode == screen.MODE_CALENDAR, "nav:calendar did not open the calendar"):
		return false
	screen.click("day:" + target)
	await _toi_frames(1)
	if not _require(str(screen.state.day) == target, "day:%s did not select the target (day=%s)" % [
			target, str(screen.state.day)]):
		return false
	return true


func _start_calendar_advance(target: String) -> bool:
	if not await _pick_calendar_day(target):
		return false
	screen.click(LeagueBusy.ADVANCE)
	if not _require(_busy(), "advance_date did not claim the busy loop"):
		return false
	return true


func _season_advance_scan(scope: String, extra: Dictionary = {}) -> Dictionary:
	var ctx := {"season": season}
	for key in extra.keys():
		ctx[key] = extra[key]
	return SeasonAdvanceConstraints.scan(scope, ctx)


func _interest_scan() -> Dictionary:
	return InterestConstraints.scan("interest", {"season": season})


func _require_scan_ok(label: String, report: Dictionary) -> bool:
	if not _require(bool(report.get("ok", false)), "%s constraints breached: %s" % [
			label, str(report.get("breaches", report))]):
		return false
	return true


func _shortlist_ids() -> Array:
	return LeagueInterest.ids(season.save)


func _shortlist_same(before: Array) -> bool:
	var after := _shortlist_ids()
	if after.size() != before.size():
		return false
	for id in before:
		if not after.has(id):
			return false
	return true


func _auto_advance_on() -> bool:
	var value := str(LeagueInterest.auto_advance(season.save))
	return value == "on" or value == "true" or value == "1"


func _phase1_calendar_friendly_stop() -> bool:
	var current: String = str(season.save.current_date())
	var friendly_row := _first_unplayed_followed_friendly(current)
	if not _require(not friendly_row.is_empty(), "no unplayed followed-club friendly at %s" % current):
		return false
	var friendly_day := str(friendly_row.get("kickoff", ""))
	var friendly_id := str(friendly_row.get("id", ""))
	var shortlist_before := _shortlist_ids()
	var target := _add_days(friendly_day, 2)
	var before_snapshot := SeasonAdvanceConstraints.snapshot(season)

	if not await _start_calendar_advance(target):
		return false
	await _wait_idle()
	if not _require(not _busy() and not bool(screen.busy_stop) and screen.busy_job == null
			and str(screen.busy_door) == "", "calendar advance did not release cleanly"):
		return false

	current = str(season.save.current_date())
	if not _require(current == friendly_day, "friendly stop landed on %s, not %s" % [current, friendly_day]):
		return false
	var last_advance: Dictionary = season.last_advance if season.last_advance is Dictionary else {}
	if not _require(bool(last_advance.get("stopped", false))
			and str(last_advance.get("stop", "")) == "fixtures",
			"friendly stop last_advance was %s" % str(last_advance)):
		return false
	if not _require(str(screen.state.advance_notice).begins_with("STOPPED AT"),
			"friendly stop notice is %s" % str(screen.state.advance_notice)):
		return false
	var row := _fixture_row(friendly_id)
	if not _require(str(row.get("status", "")) == "pending", "friendly %s was settled by advance" % friendly_id):
		return false
	if not _require(_is_friendly(row), "held fixture %s is not friendly" % friendly_id):
		return false
	if not _require_scan_ok("state", _season_advance_scan("state")):
		return false
	if not _require_scan_ok("to_date stopped", _season_advance_scan("to_date", {
			"start": current, "target": target, "stopped": true,
			"before": before_snapshot})):
		return false
	if not _require_scan_ok("interest", _interest_scan()):
		return false
	print("TOI phase1 friendly_stop date=%s friendly=%s target=%s notice=%s" % [
		current, friendly_id, target, str(screen.state.advance_notice)])

	if not await _settle_watches_until_clean_hub():
		return false
	current = str(season.save.current_date())
	var next_friendly := _first_unplayed_followed_friendly(current, true)
	if not _require(not next_friendly.is_empty(), "no strictly future followed friendly after %s" % current):
		return false
	var future_day := str(next_friendly.get("kickoff", ""))
	var future_id := str(next_friendly.get("id", ""))
	var future_target := _add_days(future_day, 2)
	var future_before := SeasonAdvanceConstraints.snapshot(season)
	if not await _start_calendar_advance(future_target):
		return false
	if not await _wait_idle():
		return false
	current = str(season.save.current_date())
	if not _require(current == future_day, "future friendly stop landed on %s, not %s" % [current, future_day]):
		return false
	if not _require(str(screen.state.advance_notice).begins_with("STOPPED AT"),
			"future friendly stop notice is %s" % str(screen.state.advance_notice)):
		return false
	var future_row := _fixture_row(future_id)
	if not _require(str(future_row.get("status", "")) == "pending", "future friendly %s already played" % future_id):
		return false
	if not _require_scan_ok("to_date future stopped", _season_advance_scan("to_date", {
			"start": current, "target": future_target, "stopped": true,
			"before": future_before})):
		return false
	if not _require_scan_ok("interest future stop", _interest_scan()):
		return false
	print("TOI phase1 future_friendly_stop date=%s friendly=%s target=%s" % [
		current, future_id, future_target])
	if not await _settle_watches_until_clean_hub():
		return false
	if not _require(_shortlist_same(shortlist_before) and _auto_advance_on(),
			"follow settings were not preserved after phase 1"):
		return false
	return _check_gate("phase1")


func _require_leading_stop_label(id: String, prefix: String) -> bool:
	var label := _door_label(id)
	return _require(label.begins_with(prefix), "%s label is %s, expected prefix %s" % [id, label, prefix])


func _settle_watches_until_clean_hub() -> bool:
	for step in range(60):
		if _elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted while settling day watches")
			return false
		var hub_date: String = str(season.save.current_date())
		if screen.mode == screen.MODE_NEWS_HUB:
			var was_following := _news_lens() == "following"
			if was_following:
				news_stops += 1
			await _click_continue_and_wait()
			if was_following:
				news_continues += 1
			if scene.prematch.is_open():
				if not await _handle_watched():
					return false
			continue
		if screen.mode == screen.MODE_REPORT:
			if _is_clean_day(hub_date) and _pending_watched_today(hub_date) == 0:
				screen.click("nav:fixtures")
				await _toi_frames(1)
			else:
				await _click_continue_and_wait()
				if scene.prematch.is_open():
					if not await _handle_watched():
						return false
			continue
		if screen.mode != screen.MODE_HUB:
			screen.click("nav:fixtures")
			await _toi_frames(1)
			continue
		if _is_clean_day(hub_date) and _pending_watched_today(hub_date) == 0:
			return true
		await _click_continue_and_wait()
		if scene.prematch.is_open():
			if not await _handle_watched():
				return false
	_fail("could not find a clean League Hub day (date=%s mode=%s unread=%s attention=%s)" % [
		str(season.save.current_date()), str(screen.mode),
		str(NewsQuery.has_unread(season.save, str(season.save.current_date()))),
		str(not _attention_empty(str(season.save.current_date())))])
	return false


func _news_lens() -> String:
	var filter = screen.state.news_filter
	if filter is Dictionary:
		return str((filter as Dictionary).get("lens", ""))
	return ""


func _phase2_calendar_advance_and_stop() -> bool:
	var current: String = str(season.save.current_date())
	if not _require(_is_clean_day(current), "phase2 must start on a clean day (%s)" % current):
		return false
	var next_friendly := _first_unplayed_followed_friendly(current, true)
	var gap := 3
	if not next_friendly.is_empty():
		gap = JobPressure.days_between(current, str(next_friendly.get("kickoff", ""))) - 1
	gap = clampi(gap, 1, 3)
	var target := _add_days(current, gap)
	if not next_friendly.is_empty():
		var friendly_day := str(next_friendly.get("kickoff", ""))
		if not _require(target < friendly_day, "gap target %s is not before friendly %s" % [target, friendly_day]):
			return false
	var start_before := current
	var before := SeasonAdvanceConstraints.snapshot(season)
	var shortlist_before := _shortlist_ids()
	if not await _start_calendar_advance(target):
		return false
	await _wait_idle()
	if not _require(screen.busy_job == null and str(screen.busy_door) == "", "calendar advance did not release"):
		return false
	current = str(season.save.current_date())
	if not _require(current == target, "unstopped calendar advance landed on %s, not %s" % [current, target]):
		return false
	if not _require(str(screen.state.advance_notice).begins_with("ADVANCED TO"),
			"unstopped calendar notice is %s" % str(screen.state.advance_notice)):
		return false
	if not _require(str(screen.state.advance_target) == "", "advance_target did not clear"):
		return false
	if not _require(_unplayed_before(target) == 0, "unplayed fixtures remain before target %s" % target):
		return false
	if not _require_scan_ok("to_date unstopped", _season_advance_scan("to_date", {
			"start": start_before, "target": target, "stopped": false,
			"before": before})):
		return false
	if not _require(_shortlist_same(shortlist_before) and _auto_advance_on(),
			"interest settings drifted across unstopped advance"):
		return false
	print("TOI phase2 unstopped target=%s date=%s notice=%s" % [
		target, current, str(screen.state.advance_notice)])

	var far_target := _add_days(current, 12)
	var start_date := current
	var far_before := SeasonAdvanceConstraints.snapshot(season)
	if not await _start_calendar_advance(far_target):
		return false
	if not await _wait_busy_active(LeagueBusy.ADVANCE, false, false):
		_fail("calendar mid-flight advance never became active")
		return false
	if not _require_leading_stop_label("advance_date", "STOP · "):
		return false
	if not _require(_door_disabled("back"), "BACK stayed enabled during far calendar advance"):
		return false
	if not _require(_busy() and screen.busy_job != null, "calendar job ended before Stop"):
		return false
	screen.click(LeagueBusy.ADVANCE)
	if not _require(bool(screen.busy_stop) and screen.busy_job != null,
			"Stop did not set busy_stop with an active job"):
		return false
	if not _require_leading_stop_label("advance_date", "… STOPPING"):
		return false
	await _wait_idle()
	if not _require(not _busy() and not bool(screen.busy_stop) and screen.busy_job == null
			and str(screen.busy_door) == "" and str(screen.state.advance_target) == "",
			"calendar stop did not release cleanly"):
		return false
	var landed: String = str(season.save.current_date())
	if not _require(landed >= start_date and landed <= far_target,
			"calendar stop landed outside [%s, %s]: %s" % [start_date, far_target, landed]):
		return false
	if not _require(str(screen.state.advance_notice).begins_with("STOPPED AT"),
			"calendar stop notice is %s" % str(screen.state.advance_notice)):
		return false
	if not _require(_unplayed_before(landed) == 0, "unplayed fixtures remain before landed %s" % landed):
		return false
	if not _require_scan_ok("to_date stopped", _season_advance_scan("to_date", {
			"start": start_date, "target": far_target, "stopped": true,
			"before": far_before})):
		return false
	if not _require_scan_ok("state calendar stop", _season_advance_scan("state")):
		return false
	if not _require_scan_ok("interest calendar stop", _interest_scan()):
		return false
	if not _require(_shortlist_same(shortlist_before) and _auto_advance_on(),
			"interest settings drifted across calendar stop"):
		return false
	print("TOI phase2 calendar_stop landed=%s far_target=%s notice=%s" % [
		landed, far_target, str(screen.state.advance_notice)])
	return _check_gate("phase2")


func _phase3_auto_continue_stop() -> bool:
	if not await _settle_watches_until_clean_hub():
		return false
	for attempt in range(30):
		var current: String = str(season.save.current_date())
		if _is_clean_day(current) and _watched_today_played(current) == 0 \
				and _pending_watched_today(current) == 0:
			break
		if _watched_today_played(current) > 0 and _is_clean_day(current):
			if not await _advance_calendar_one_day():
				return false
		else:
			await _click_continue_and_wait()
			if scene.prematch.is_open():
				if not await _handle_watched():
					return false
		if attempt == 29:
			_fail("no clean Hub day available for auto continue stop")
			return false
	if screen.mode != screen.MODE_HUB:
		screen.click("nav:fixtures")
		await _toi_frames(1)
	var current: String = str(season.save.current_date())
	if not _require(screen.mode == screen.MODE_HUB and _is_clean_day(current)
			and _pending_watched_today(current) == 0 and _watched_today_played(current) == 0,
			"auto continue stop needs a clean Hub day (date=%s mode=%s)" % [current, str(screen.mode)]):
		return false
	if not _require(LeagueInterest.active(season.save), "auto continue stop requires active interest"):
		return false
	var shortlist_before := _shortlist_ids()
	var start_date := current

	screen.click("continue")
	if not await _wait_busy_active(LeagueBusy.CONTINUE, true, false):
		_fail("auto Continue never reached an active busy frame from %s" % current)
		return false
	if not _require_leading_stop_label("continue", "STOP · "):
		return false
	if not _require(_door_disabled("back"), "BACK stayed enabled during auto Continue"):
		return false

	if not _require(_busy() and screen.busy_job != null, "auto continue lost its busy job"):
		return false
	screen.click(LeagueBusy.ADVANCE)
	if not _require(bool(screen.busy_stop), "Stop did not request auto Continue stop"):
		return false
	await _wait_idle()
	if not _require(not _busy() and not bool(screen.busy_stop) and screen.busy_job == null
			and str(screen.busy_door) == "" and not bool(screen.get_meta("busy_stop_ok", false)),
			"auto Continue stop did not release cleanly"):
		return false
	var landed: String = str(season.save.current_date())
	if not _require(landed >= start_date, "auto stop went backwards from %s to %s" % [start_date, landed]):
		return false
	if not _require(str(screen.state.advance_notice).begins_with("STOPPED AT"),
			"auto stop notice is %s" % str(screen.state.advance_notice)):
		return false
	if not _require(_unplayed_before(landed) == 0, "unplayed fixtures remain before landed %s" % landed):
		return false
	if not _require_scan_ok("state", _season_advance_scan("state")):
		return false
	if not _require_scan_ok("interest", _interest_scan()):
		return false
	if not _require(_shortlist_same(shortlist_before) and _auto_advance_on(),
			"interest settings drifted across auto stop"):
		return false
	print("TOI phase3 auto_stop start=%s landed=%s notice=%s" % [
		start_date, landed, str(screen.state.advance_notice)])
	return _check_gate("phase3")


func _advance_calendar_one_day() -> bool:
	var current: String = str(season.save.current_date())
	var target := _add_days(current, 1)
	if not await _start_calendar_advance(target):
		return false
	await _wait_idle()
	if not _require(str(season.save.current_date()) == target, "one-day calendar advance landed on %s" % str(season.save.current_date())):
		return false
	if screen.mode != screen.MODE_CALENDAR and screen.mode != screen.MODE_REPORT:
		_fail("one-day calendar advance left unexpected mode %s" % str(screen.mode))
		return false
	return true


func _phase4_continue_to_horizon() -> bool:
	if not await _settle_watches_until_clean_hub():
		return false
	var horizon := _horizon(str(season.save.current_date()))
	var steps := 0
	while str(season.save.current_date()) < horizon:
		if _elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted in CONTINUE loop")
			return false
		if steps >= MAX_STEPS:
			_fail("clock did not reach %s in %d Continues" % [horizon, MAX_STEPS])
			return false
		steps += 1
		var before_date: String = str(season.save.current_date())
		var before_mode: String = str(screen.mode)
		var from_news_hub: bool = before_mode == screen.MODE_NEWS_HUB \
			and _news_lens() == "following"
		if from_news_hub:
			news_stops += 1
		screen.click("continue")
		var opened := false
		var frames := 0
		while frames < MAX_IDLE_FRAMES:
			await process_frame
			frames += 1
			if failed:
				return false
			if scene.prematch.is_open():
				opened = true
			if not _busy():
				break
		if frames >= MAX_IDLE_FRAMES:
			_fail("CONTINUE busied for %d frames at %s" % [MAX_IDLE_FRAMES, before_date])
			return false
		if from_news_hub:
			news_continues += 1
		if opened or scene.prematch.is_open():
			if not await _handle_watched():
				return false
			continue
		var after_date: String = str(season.save.current_date())
		var after_mode: String = str(screen.mode)
		if after_date == before_date and after_mode == before_mode and not opened:
			_fail("dead CONTINUE from mode %s at %s" % [before_mode, before_date])
			return false
	if not _require(str(season.save.current_date()) >= horizon,
			"clock stopped at %s before horizon %s" % [str(season.save.current_date()), horizon]):
		return false
	return true


func _handle_watched() -> bool:
	if not _require(scene.prematch.is_open(), "watched flow had no open pre-match"):
		return false
	var prematch_screen = scene.prematch.screen
	var fixture_id := str(season.watching_fixture)
	if not _require(fixture_id != "", "watched pre-match has no fixture"):
		return false
	if not _require(prematch_screen.view.get("skip", false),
			"watched pre-match %s did not offer Pre-Match Skip" % fixture_id):
		return false
	if not _require(_followed_club(_fixture_row(fixture_id)),
			"watched pre-match %s is not a followed-club fixture" % fixture_id):
		return false
	if real_watches == 0:
		if not await _play_live_watch(fixture_id):
			return false
	else:
		if not await _skip_prematch_watch(fixture_id):
			return false
	return true


func _play_live_watch(fixture_id: String) -> bool:
	var prematch_screen = scene.prematch.screen
	var date_before: String = str(season.save.current_date())
	seed(SEED)
	scene.seeded = SEED
	prematch_screen.click("kick")
	await process_frame
	if not _require(not scene.prematch.is_open(), "kick did not close pre-match"):
		return false
	if not _require(scene.engine != null, "kick did not create the match engine"):
		return false
	if not _require(str(scene.engine.phase) != "full_time", "match already finished before kick"):
		return false
	if not _require(scene.hud.visible, "HUD is not visible in the watched match"):
		return false
	if not _require(not bool(scene.menus.league_active()), "league overlay is still active under the match"):
		return false
	if not _require(not bool(scene.paused), "match started paused"):
		return false
	if not await _drive_skip_to_full_time():
		return false
	var score: Array = [int(scene.engine.score[0]), int(scene.engine.score[1])]
	await _toi_frames(1)
	var wait := 0
	while wait < 600 and not scene.result_recorded:
		await process_frame
		wait += 1
	if not _require(scene.result_recorded, "full-time result was never recorded"):
		return false
	if not _require(scene.menus.league.result.holding, "full-time result hold did not open"):
		return false
	var dismiss_event := InputEventMouseButton.new()
	dismiss_event.button_index = MOUSE_BUTTON_LEFT
	dismiss_event.pressed = true
	dismiss_event.position = Vector2(100, 100)
	scene.menus.handle_input(dismiss_event, Vector2(100, 100))
	await _toi_frames(2)
	if not _require(not scene.menus.league.result.holding, "full-time result hold did not dismiss"):
		return false
	if not _require(_point_inside_league_hub(), "dismissing full time did not land on League Hub"):
		return false
	var row := _fixture_row(fixture_id)
	if not _require(str(row.get("status", "")) == "played",
			"watched fixture %s is %s in SQLite, not played" % [fixture_id, str(row.get("status", ""))]):
		return false
	if not _require(int(row.get("home_goals", -1)) == int(score[0])
			and int(row.get("away_goals", -1)) == int(score[1]),
			"SQLite goals %s-%s do not match live score %d-%d" % [
			str(row.get("home_goals", -1)), str(row.get("away_goals", -1)),
			int(score[0]), int(score[1])]):
		return false
	if not _require(str(season.save.current_date()) == date_before,
			"watching fixture %s moved the clock" % fixture_id):
		return false
	if not await _open_match_report_after_live(fixture_id, score, date_before):
		return false
	real_watches += 1
	live_fixture = fixture_id
	live_score = score
	print("TOI live_watch fixture=%s score=%d-%d phase=%s" % [
		fixture_id, int(score[0]), int(score[1]), str(scene.engine.phase)])
	return _check_gate("live-watch")


func _point_inside_league_hub() -> bool:
	return bool(scene.menus.league_active()) and screen.mode == screen.MODE_HUB


func _open_match_report_after_live(fixture_id: String, score: Array, date_before: String) -> bool:
	var mode_before := str(screen.mode)
	screen.click("continue")
	await _wait_idle()
	if screen.mode != screen.MODE_REPORT:
		_fail("Continue after full time landed on %s, not MODE_REPORT" % str(screen.mode))
		return false
	if not _require(str(season.save.current_date()) == date_before, "report Continue moved the clock"):
		return false
	var found := false
	for report in screen.state.roundup:
		if not report is Dictionary:
			continue
		var fx: Dictionary = report.get("fixture", {})
		if str(fx.get("id", "")) == fixture_id:
			found = true
			var rep_score: Array = report.get("score", [])
			if not _require(rep_score.size() == 2 and int(rep_score[0]) == int(score[0])
					and int(rep_score[1]) == int(score[1]),
					"roundup report score does not match %d-%d" % [int(score[0]), int(score[1])]):
				return false
			break
	if not _require(found, "Match Report did not include watched fixture %s (mode was %s before)" % [
			fixture_id, mode_before]):
		return false
	return true


func _skip_prematch_watch(fixture_id: String) -> bool:
	var prematch_screen = scene.prematch.screen
	prematch_screen.click("skip")
	await _toi_frames(2)
	if not _require(not scene.prematch.is_open(), "skip did not close pre-match"):
		return false
	if not _require(bool(scene.menus.league_active()) and screen.mode == screen.MODE_HUB,
			"Pre-Match Skip did not restore League Hub"):
		return false
	var row := _fixture_row(fixture_id)
	if not _require(str(row.get("status", "")) == "played",
			"skipped fixture %s is %s in SQLite" % [fixture_id, str(row.get("status", ""))]):
		return false
	skipped_watches += 1
	print("TOI skip_watch fixture=%s date=%s" % [fixture_id, str(season.save.current_date())])
	return true


func _drive_skip_to_full_time() -> bool:
	var guard := 0
	while guard < 600000:
		guard += 1
		if failed:
			return false
		if _elapsed() > WALL_BUDGET_SEC:
			_fail("wall budget exhausted driving the live watched match")
			return false
		if scene.engine == null:
			_fail("match engine vanished during skip drive")
			return false
		var phase := str(scene.engine.phase)
		if phase == "full_time":
			return true
		if scene.replay != null:
			scene.playback.skip()
			await process_frame
			continue
		if phase == "half_time" or phase == "et_break":
			if scene.highlights.flush():
				await process_frame
				continue
			if phase == "half_time":
				scene.engine.begin_second_half()
			else:
				scene.engine.resume_after_break()
			scene.half_time_timer = -1.0
			scene.skip_armed = false
			scene.highlights.restart()
			scene.playback.skip()
			await process_frame
			continue
		if not scene.skip_armed:
			scene.playback.skip()
		await process_frame
	_fail("live watched match never reached full time")
	return false


func _assert_final_state() -> bool:
	var current: String = str(season.save.current_date())
	var horizon := _horizon(current)
	if not _require(current >= horizon, "finished at %s before horizon %s" % [current, horizon]):
		return false
	if not _require(not bool(season.finishing) and str(season.watching_fixture) == "",
			"suspended watch remained at finish"):
		return false
	if not _require(not scene.prematch.is_open(), "pre-match remained open at finish"):
		return false
	if not _require(LeagueInterest.active(season.save) and _auto_advance_on(),
			"LeagueInterest is not active with auto advance on at finish"):
		return false
	var shortlist := _shortlist_ids()
	if shortlist.size() != CLUBS.size() or not shortlist.has(CLUBS[0]) or not shortlist.has(CLUBS[1]):
		_fail("shortlist changed at finish: %s" % ", ".join(PackedStringArray(shortlist)))
		return false
	if not _require(_unplayed_before(current) == 0, "unplayed fixtures remain before %s" % current):
		return false
	if not _require(_latest_unplayed_watched_before(current) == 0,
			"unplayed watched ToI fixtures remain before %s" % current):
		return false
	if not _require(_count(
			"SELECT COUNT(*) AS n FROM league_fixture WHERE watched = 1 AND status = 'played' AND kickoff < ?;",
			[current]) >= 1, "no watched ToI fixture completed before horizon"):
		return false
	if not _require_scan_ok("state final", _season_advance_scan("state")):
		return false
	if not _require_scan_ok("interest final", _interest_scan()):
		return false
	if not _require(real_watches >= 1, "real_watches=%d, expected at least 1" % real_watches):
		return false
	if not _require(skipped_watches >= 1, "skipped_watches=%d, expected at least 1" % skipped_watches):
		return false
	if not _require(news_stops >= 1 and news_continues >= 1,
			"news_stops=%d news_continues=%d, expected both >=1" % [news_stops, news_continues]):
		return false
	if not _require(bool(scene.menus.league_active()) or _busy() == false,
			"league overlay was left in a broken state"):
		return false
	print("TOI final date=%s horizon=%s real_watches=%d skipped_watches=%d news_stops=%d news_continues=%d elapsed=%.1fs" % [
		current, horizon, real_watches, skipped_watches, news_stops, news_continues, _elapsed()])
	return _check_gate("final")
