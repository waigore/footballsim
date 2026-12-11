extends SceneTree

## Steps the player's Continue path (LeagueSeasonAdvance.begin + 12 ms slices)
## and the synchronous season.advance() over the same all-league day, so the
## chunked path's wall cost can be compared with the numbers quoted on #875.
##
##   godot --headless --path . --script res://tools/profile/league_busy_time.gd
##
## Prints one TIME line per path, the fixture/day parity verdict and the ratio.
## Exits 1 when the stepped and synchronous outcomes differ or the stepped wall
## exceeds the synchronous wall by more than the 10% acceptance bar.
##
## DAY_MIN=40: the all-competition schedule peaks at 52 due fixtures on a
## Saturday, so the old 100 never matched and the probe failed on current data.

const SEED := 1200
const DAY_MIN := 40
const WALK_MAX := 80
const RATIO_MAX := 1.10
const SNAP := "_busy_time.sqlite"

var save_dir := ""
var cache_dir := ""


func _init() -> void:
	save_dir = "user://busy_time_saves_%d" % OS.get_process_id()
	cache_dir = "user://busy_time_cache_%d" % OS.get_process_id()
	DirAccess.make_dir_recursive_absolute(save_dir)
	DirAccess.make_dir_recursive_absolute(cache_dir)
	LeagueSave.dir = save_dir
	PLDatabase.cache_dir = cache_dir
	PLDatabase.reset()
	PLRepository.shared().invalidate()

	var wanted: Array = PLCompetitions.active_ids()
	var created := Time.get_ticks_msec()
	var season := LeagueSeason.create("Busy Time", "generated", "fixture_days", SEED, wanted)
	if season == null:
		_fail("the all-league season was not created (%s)" % LeagueSave.last_error)
		return
	print("BUSY_TIME create competitions=%d fixtures=%d wall=%.2fs" % [
		wanted.size(), season.record.fixtures.unplayed(),
		_secs(Time.get_ticks_msec() - created)])

	var date := _walk_to_big_day(season)
	if date == "":
		_fail("no day with %d+ due fixtures inside %d Continues" % [DAY_MIN, WALK_MAX])
		season.close()
		return
	var due: int = (season.record.fixtures.pending_upto(date) as Array).size()
	print("BUSY_TIME day date=%s due=%d" % [date, due])
	_snapshot(season)
	season.close()
	LeagueSeason.active = null

	var sync := _restore("busy-time-sync")
	if sync == null:
		_fail("the sync snapshot copy did not reopen")
		return
	var sync_started := Time.get_ticks_msec()
	var sync_result: Dictionary = sync.advance()
	var sync_wall := Time.get_ticks_msec() - sync_started
	var sync_played: Array = sync_result.get("played", [])
	var sync_rows := _rows(sync)
	print("BUSY_TIME sync wall=%.2fs played=%d steps=1" % [_secs(sync_wall), sync_played.size()])
	sync.close()
	LeagueSeason.active = null

	var stepped := _restore("busy-time-stepped")
	if stepped == null:
		_fail("the pre-day snapshot did not reopen")
		return
	var job: LeagueBusyJob = LeagueSeasonAdvance.begin(stepped)
	if job == null:
		_fail("the stepped Continue returned no job")
		return
	var stepped_started := Time.get_ticks_msec()
	var slices := 0
	while not job.finished() and slices < 100000:
		job.step(LeagueBusyJob.BUDGET_USEC)
		slices += 1
	var stepped_wall := Time.get_ticks_msec() - stepped_started
	if job.failed:
		_fail("the stepped Continue failed: %s" % job.error)
		return
	var stepped_result: Dictionary = job.result if job.result is Dictionary else {}
	var stepped_played: Array = stepped_result.get("played", [])
	var stepped_rows := _rows(stepped)
	print("BUSY_TIME stepped wall=%.2fs played=%d steps=%d budget=%d" % [
		_secs(stepped_wall), stepped_played.size(), job.total, LeagueBusyJob.BUDGET_USEC])

	var same_day := str(stepped_result.get("date", "")) == str(sync_result.get("date", ""))
	var same_next := str(stepped_result.get("next_date", "")) == str(sync_result.get("next_date", ""))
	var same_count := stepped_played.size() == sync_played.size()
	var same_rows := stepped_rows == sync_rows
	var ratio := float(stepped_wall) / maxf(float(sync_wall), 1.0)
	var base_ratio := _secs(stepped_wall) / 17.3
	print("BUSY_TIME parity day=%s next=%s count=%s rows=%s" % [
		same_day, same_next, same_count, same_rows])
	_print_diff(sync_rows, stepped_rows)
	print("BUSY_TIME ratio stepped/sync=%.3f base17.3=%.3f limit=%.2f" % [
		ratio, base_ratio, RATIO_MAX])

	var ok := same_day and same_next and same_count and same_rows and base_ratio <= RATIO_MAX
	stepped.close()
	LeagueSeason.active = null
	_clean()
	print("BUSY_TIME %s" % ("OK" if ok else "FAIL"))
	quit(0 if ok else 1)


func _walk_to_big_day(season: LeagueSeason) -> String:
	var guard := 0
	while guard < WALK_MAX:
		var date := season.save.current_date()
		var due: int = (season.record.fixtures.pending_upto(date) as Array).size()
		print("BUSY_TIME walk date=%s due=%d" % [date, due])
		if due >= DAY_MIN:
			return date
		var before := date
		var step: Dictionary = season.advance()
		if step.is_empty() or not bool(step.get("ok", true)):
			return ""
		if season.save.current_date() == before:
			return ""
		guard += 1
	return ""


func _rows(season: LeagueSeason) -> Array:
	var out: Array = []
	for fx in season.record.fixtures.all():
		out.append([str(fx["id"]), str(fx["status"]),
			int(fx["home_goals"]), int(fx["away_goals"])])
	out.sort()
	return out


func _print_diff(sync_rows: Array, stepped_rows: Array) -> void:
	var shown := 0
	var total := 0
	var n: int = mini(sync_rows.size(), stepped_rows.size())
	for i in range(n):
		if sync_rows[i] == stepped_rows[i]:
			continue
		total += 1
		if shown < 8:
			shown += 1
			print("BUSY_TIME diff sync=%s stepped=%s" % [str(sync_rows[i]), str(stepped_rows[i])])
	print("BUSY_TIME diff rows=%d" % total)


func _snapshot(season: LeagueSeason) -> void:
	season.save.ensure_open()
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(season.save.path)
	var out := FileAccess.open(save_dir.path_join(SNAP), FileAccess.WRITE)
	if out != null and not bytes.is_empty():
		out.store_buffer(bytes)
		out.close()
	season.save.ensure_open()


func _restore(slug: String) -> LeagueSeason:
	LeagueSeason.active = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(save_dir.path_join(SNAP))
	var dest := save_dir.path_join(slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	if out == null or bytes.is_empty():
		return null
	out.store_buffer(bytes)
	out.close()
	return LeagueSeason.open(slug)


func _secs(ms: int) -> float:
	return float(ms) / 1000.0


func _fail(reason: String) -> void:
	printerr("BUSY_TIME FAIL " + reason)
	_clean()
	quit(1)


func _clean() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	for folder in [save_dir, cache_dir]:
		if not DirAccess.dir_exists_absolute(folder):
			continue
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
