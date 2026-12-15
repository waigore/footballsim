extends SceneTree

## Headless tier-2 e2e: follow Manchester United and Real Madrid through the
## end of August on the real Interest News / CONTINUE door path.
##   godot --headless --path . --script res://tools/e2e/toi_august.gd
##
## Creates a lean season with only PL and LL, follows ENG-MUN1 and ESP-RMA1,
## turns Auto advance on and drives CONTINUE through LeagueSeasonDoors until the
## clock reaches the end of August. Watched ToI fixtures take the short-watch
## path (a forfeit report, no MatchEngine) so the run stays inside its wall
## budget. Every CONTINUE must move the date, change the screen or open a watch
## — a dead CONTINUE on Interest News fails the run. At least one ToI News stop
## must happen on the fixed seed.

const SEED := 60
const CLUBS := ["ENG-MUN1", "ESP-RMA1"]
const COMPETITIONS := ["PL", "LL"]
const WALL_BUDGET_SEC := 900.0
const MAX_STEPS := 400

var started := 0
var save_dir := ""
var cache_dir := ""
var failed := false
var asked: Array = []
var short_kept := 6


class Pages:
	extends RefCounted
	var screen = null
	var shown_reports := 0

	func _init(host) -> void:
		screen = host

	func push_page() -> void:
		pass

	func show_report(fixture_id: String) -> void:
		screen.state.report = screen.season.report(fixture_id)
		screen.state.roundup = []
		screen.mode = "report"
		shown_reports += 1

	func show_roundup(rows: Array) -> void:
		screen.state.report = {}
		screen.state.roundup = rows
		screen.mode = "report"


class Poses:
	extends RefCounted

	func of(mode_in: String) -> Dictionary:
		return {"mode": mode_in}


class Driver:
	extends RefCounted
	signal match_requested(home: String, away: String, fixture_id: String)

	const MODE_HUB := "hub"
	const MODE_REPORT := "report"
	const MODE_PODIUM := "podium"
	const MODE_INTEREST_NEWS := "interest_news"

	var state := LeagueUiState.new()
	var season: LeagueSeason = null
	var mode := "hub"
	var pages: Pages
	var poses: Poses = Poses.new()
	var busy_finish := Callable()
	var refreshed := 0

	func _init() -> void:
		pages = Pages.new(self)

	func refresh() -> void:
		refreshed += 1


func _init() -> void:
	started = Time.get_ticks_msec()
	save_dir = "user://toi_august_saves_%d" % OS.get_process_id()
	cache_dir = "user://toi_august_cache_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(save_dir)
	DirAccess.make_dir_recursive_absolute(cache_dir)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()

	var season := LeagueSeason.create("ToI August", "generated", "", SEED, COMPETITIONS,
		false, [], false, false)
	if season == null:
		_fail("the season was not created (%s)" % LeagueSave.last_error)
		return
	var selected: Array = season.save.competition_ids()
	if selected.size() != COMPETITIONS.size() or not selected.has("PL") or not selected.has("LL"):
		_close(season)
		_fail("the save runs %s, not only PL and LL" % [",".join(PackedStringArray(selected))])
		return
	for key in ["cups", "uefa", "conmebol"]:
		if str(season.save.meta.get(key, "off")) == "on":
			_close(season)
			_fail("the save enabled %s" % key)
			return

	for club in CLUBS:
		if not season.set_interest(str(club), true):
			_close(season)
			_fail("the save did not take the follow for %s" % club)
			return
	LeagueInterest.set_auto_advance(season.save, true)
	var followed: Array = LeagueInterest.ids(season.save)
	if followed.size() != CLUBS.size():
		_close(season)
		_fail("the save follows %s, not exactly MUN and RMA" % [
			",".join(PackedStringArray(followed))])
		return

	var start: String = season.save.current_date()
	var horizon := _horizon(start)
	if horizon == "":
		_close(season)
		_fail("the season opened on an unreadable date %s" % start)
		return

	var driver := Driver.new()
	driver.season = season
	driver.mode = Driver.MODE_HUB
	driver.match_requested.connect(_on_match)

	var steps := 0
	var news_stops := 0
	var news_continues := 0
	var watches := 0
	var roundups := 0
	print("TOI season created date=%s horizon=%s fixtures=%d seed=%d wall=%.1fs" % [
		start, horizon, season.record.fixtures.unplayed(), SEED,
		float(Time.get_ticks_msec() - started) / 1000.0])

	while str(season.save.current_date()) < horizon:
		if _wall_exceeded():
			_close(season)
			return
		if steps >= MAX_STEPS:
			_close(season)
			_fail("the clock did not reach %s in %d Continues" % [horizon, MAX_STEPS])
			return
		var before_date := str(season.save.current_date())
		var before_mode := str(driver.mode)
		var before_reports := int(driver.pages.shown_reports)
		var before_asked := asked.size()
		var before_roundups := int(driver.state.roundup.size())
		if before_mode == Driver.MODE_INTEREST_NEWS:
			news_continues += 1

		var job := LeagueSeasonDoors.continue_day(driver)
		var result: Dictionary = {}
		if job != null:
			job.run_to_end()
			result = job.result if job.result is Dictionary else {}
			if str(result.get("stop", "")) == "news":
				news_stops += 1
			var shorten_club := ""
			var shorten_ids: Array = []
			var pending: Array = result.get("pending", [])
			if not pending.is_empty() and bool(result.get("play", false)):
				var held: Dictionary = LeagueSeasonDoors._held(pending)
				shorten_club = str(held.get("home_club_id", ""))
				shorten_ids = _shorten_squad(shorten_club, short_kept)
			var finish: Callable = driver.busy_finish
			driver.set("busy_finish", Callable())
			if finish.is_valid() and not finish.is_null():
				finish.call(job)
			if not shorten_club.is_empty():
				_restore_squad(shorten_club, shorten_ids)
		steps += 1
		if int(driver.pages.shown_reports) > before_reports:
			watches += 1
		if not before_mode.is_empty() and driver.mode == Driver.MODE_REPORT \
				and int(driver.state.roundup.size()) > before_roundups \
				and int(driver.pages.shown_reports) == before_reports:
			roundups += 1
		var after_date := str(season.save.current_date())
		var after_mode := str(driver.mode)
		var watch_opened := int(driver.pages.shown_reports) > before_reports \
			or asked.size() > before_asked
		if after_date == before_date and after_mode == before_mode and not watch_opened:
			_close(season)
			_fail("CONTINUE stalled on %s at %s" % [before_mode, before_date])
			return
		print("TOI continue %d date=%s mode=%s watch=%s news=%d wall=%.1fs" % [
			steps, after_date, after_mode, "yes" if watch_opened else "no",
			news_stops, float(Time.get_ticks_msec() - started) / 1000.0])

	var end: String = season.save.current_date()
	if _wall_exceeded():
		_close(season)
		return
	if end < horizon:
		_close(season)
		_fail("the clock stopped at %s, before %s" % [end, horizon])
		return
	if not asked.is_empty():
		_close(season)
		_fail("a full watch opened for %s without fast settle" % [",".join(
			PackedStringArray(asked))])
		return
	if news_stops < 1 or news_continues < 1:
		_close(season)
		_fail("the fixed seed hit %d ToI News stop(s) and %d news Continue(s)" % [
			news_stops, news_continues])
		return
	var wall := float(Time.get_ticks_msec() - started) / 1000.0
	print("TOI OK start=%s end=%s horizon=%s steps=%d news_stops=%d news_continues=%d watches=%d roundups=%d followed=%s wall=%.1fs" % [
		start, end, horizon, steps, news_stops, news_continues, watches, roundups,
		",".join(PackedStringArray(followed)), wall])
	_close(season)
	_remove_scratch()
	quit(0)


func _on_match(_home: String, _away: String, fixture_id: String) -> void:
	asked.append(fixture_id)


func _horizon(start: String) -> String:
	if start.length() < 10:
		return ""
	var year := int(start.substr(0, 4))
	var horizon := "%04d-08-31" % year
	if start > horizon:
		horizon = "%04d-08-31" % (year + 1)
	return horizon


func _shorten_squad(club: String, keep: int) -> Array:
	var ids: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
		ids.append(str(row["id"]))
	if ids.size() <= keep:
		return []
	for i in range(ids.size() - 1, keep - 1, -1):
		PLDatabase.execute("UPDATE player SET club_id = '__toi_short__' WHERE id = ?;",
			[ids[i]])
	PLDatabase.invalidate_caches()
	return ids


func _restore_squad(club: String, ids: Array) -> void:
	for id in ids:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLDatabase.invalidate_caches()


func _wall_exceeded() -> bool:
	var elapsed := float(Time.get_ticks_msec() - started) / 1000.0
	if elapsed <= WALL_BUDGET_SEC:
		return false
	_fail("the August run did not finish in %.0fs" % elapsed)
	return true


func _close(season: LeagueSeason) -> void:
	if season != null:
		season.close()
	LeagueSave.close()


func _fail(reason: String) -> void:
	if failed:
		return
	failed = true
	printerr("TOI FAIL " + reason)
	_remove_scratch()
	quit(1)


func _remove_scratch() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	for folder in [save_dir, cache_dir]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
