class_name ProfileScenario
extends Node


const SCENARIOS := ["all-leagues-create", "busy-continue", "market-window", "match-watch",
	"goal-clip", "live"]
const BUSY_DUE := 40
const BUSY_WALK := 90
const MARKET_DAYS := 21
const CLIP_MAX_ROWS := 3
const HUD_REFRESH := 0.25
const FRAME_CAP_MS := 1000.0 / 60.0

var game = null
var scenario := ""
var perf_hud := false
var enabled := false
var seed_value := 1200

var save_dir := ""
var cache_dir := ""
var frames: Array = []
var worst_ms := 0.0
var over_cap := 0
var hud_elapsed := 0.0
var hud_layer: CanvasLayer = null
var hud_label: Label = null
var finished := false


func parse(args: Array = OS.get_cmdline_user_args()) -> void:
	for a in args:
		if a.begins_with("--profile-scenario="):
			scenario = str(a.substr(19)).strip_edges()
			enabled = SCENARIOS.has(scenario)
			if not enabled:
				printerr("PROFILE unknown scenario '%s' (want %s)" % [
					scenario, ", ".join(PackedStringArray(SCENARIOS))])
		elif a.begins_with("--profile-seed="):
			seed_value = int(a.substr(15))
		elif a == "--perf-hud":
			perf_hud = true


func is_enabled() -> bool:
	return enabled


func scratch_save_dir() -> String:
	if save_dir == "":
		save_dir = "user://profile_%d_saves" % OS.get_process_id()
	return save_dir


func scratch_cache_dir() -> String:
	if cache_dir == "":
		cache_dir = "user://profile_%d_cache" % OS.get_process_id()
	return cache_dir


# gd-tools: no cover start
func apply_scratch() -> void:
	DirAccess.make_dir_recursive_absolute(scratch_save_dir())
	DirAccess.make_dir_recursive_absolute(scratch_cache_dir())
	LeagueSave.dir = scratch_save_dir()
	PLDatabase.cache_dir = scratch_cache_dir()
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func restore_scratch() -> void:
	LeagueSave.close()
	PLDatabase.reset()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR


func _ready() -> void:
	if not enabled:
		return
	call_deferred("_run")


func _process(delta: float) -> void:
	if not enabled or finished:
		return
	frames.append(delta * 1000.0)
	worst_ms = maxf(worst_ms, delta * 1000.0)
	if delta * 1000.0 > FRAME_CAP_MS:
		over_cap += 1
	if perf_hud:
		_hud_tick(delta)


func _run() -> void:
	for i in range(4):
		await get_tree().process_frame
	apply_scratch()
	_device_line()
	await _dispatch()
	_hud_close()
	_print_frame_summary()
	restore_scratch()
	finished = true
	print("PROFILE scenario=%s done" % scenario)
	for i in range(3):
		await get_tree().process_frame
	get_tree().quit(0)


func _dispatch() -> void:
	if perf_hud:
		_hud_open()
	match scenario:
		"all-leagues-create":
			await _all_leagues_create()
		"busy-continue":
			await _busy_continue()
		"market-window":
			await _market_window()
		"match-watch":
			await _match_watch()
		"goal-clip":
			await _goal_clip()
		_:
			await _live()


func _season(wanted: Array) -> LeagueSeason:
	var job := LeagueSeasonBoot.begin_create("Profile", "generated", "", seed_value, wanted)
	var started := Time.get_ticks_msec()
	var worst := 0
	while not job.finished():
		var t0 := Time.get_ticks_usec()
		job.step(LeagueBusyJob.BUDGET_USEC)
		worst = maxi(worst, int(Time.get_ticks_usec() - t0) / 1000)
	if job.failed:
		printerr("PROFILE create failed: %s" % job.error)
		return null
	_marker("create", "end", Time.get_ticks_msec() - started, {"worst_slice_ms": worst,
		"steps": job.total})
	return job.result as LeagueSeason


func _all_leagues_create() -> void:
	var wanted: Array = PLCompetitions.active_ids()
	_marker("active_ids", "begin", 0, {"competitions": wanted.size()})
	var started := Time.get_ticks_msec()
	var season := _season(wanted)
	if season == null:
		return
	_marker("install", "end", Time.get_ticks_msec() - started, {
		"fixtures": season.record.fixtures.unplayed()})
	season.close()


func _busy_continue() -> void:
	var season := _season(PLCompetitions.active_ids())
	if season == null:
		return
	var walked := _walk_to_busy(season)
	if walked == "":
		printerr("PROFILE no day with %d+ due fixtures in %d Continues" % [BUSY_DUE, BUSY_WALK])
		season.close()
		return
	var job: LeagueBusyJob = LeagueSeasonAdvance.begin(season)
	if job == null:
		season.close()
		return
	var started := Time.get_ticks_msec()
	var worst := 0
	var slices := 0
	while not job.finished():
		var t0 := Time.get_ticks_usec()
		job.step(LeagueBusyJob.BUDGET_USEC)
		worst = maxi(worst, int(Time.get_ticks_usec() - t0) / 1000)
		slices += 1
		if slices % 8 == 0:
			await get_tree().process_frame
	_marker("continue", "end", Time.get_ticks_msec() - started, {
		"date": walked, "slices": slices, "worst_slice_ms": worst,
		"failed": job.failed})
	season.close()


func _market_window() -> void:
	var season := _season(["PL", "CH", "L1", "BL", "SA"])
	if season == null:
		return
	var day := "2026-06-15"
	_marker("market", "begin", 0, {"from": day})
	for i in range(MARKET_DAYS):
		var t0 := Time.get_ticks_usec()
		MarketTick.step(season.save, day)
		_marker("market_day", "end", int(Time.get_ticks_usec() - t0) / 1000, {"day": day})
		day = FixtureCalendar.add_days(day, 1)
	season.close()


func _match_watch() -> void:
	var season := _season(["PL"])
	if season == null:
		return
	var league: LeagueHost = game.menus.league
	league.show_season(season)
	if game.prematch != null and game.prematch.is_open():
		game.prematch.screen.click("kick")
	var fixture := ""
	for fx in season.plan():
		fixture = str(fx["id"])
		break
	if fixture == "":
		printerr("PROFILE the plan carried no fixture to watch")
		season.close()
		return
	_marker("watch", "begin", 0, {"fixture": fixture})
	league.screen.click("toggle:" + fixture)
	league.screen.click("continue")
	if game.prematch != null and game.prematch.is_open():
		game.prematch.screen.click("kick")
	var started := Time.get_ticks_msec()
	var guard := 0
	while league.watch.settling() and guard < 40000:
		league.watch.tick()
		guard += 1
		if guard % 16 == 0:
			await get_tree().process_frame
	_marker("watch", "end", Time.get_ticks_msec() - started, {"ticks": guard})
	season.close()


func _goal_clip() -> void:
	var season := _season(["PL"])
	if season == null:
		return
	season.advance()
	var fixture := ""
	var best := 0
	for fx in season.record.fixtures.all():
		var count: int = season.record.clips.list(str(fx["id"])).size()
		if count > best:
			best = count
			fixture = str(fx["id"])
	if fixture == "":
		printerr("PROFILE the settled day stored no auto clip")
		season.close()
		return
	_marker("clip", "begin", 0, {"fixture": fixture, "rows": mini(best, CLIP_MAX_ROWS)})
	var shown := 0
	for row in season.record.clips.list(fixture):
		if shown >= CLIP_MAX_ROWS:
			break
		shown += 1
		PLDatabase.execute(
			"UPDATE goal_highlight SET bytes = NULL WHERE fixture_id = ? AND goal_index = ?;",
			[fixture, int(row["goal_index"])])
		var t0 := Time.get_ticks_usec()
		var build = season.record.clips.begin_build(fixture, int(row["goal_index"]))
		if build == null:
			continue
		while not build.advance(600):
			pass
		var sim := Time.get_ticks_usec()
		season.record.clips.finish_build(fixture, int(row["goal_index"]), build)
		_marker("clip_row", "end", int(Time.get_ticks_usec() - t0) / 1000, {
			"goal": int(row["goal_index"]), "sim_ms": int(sim - t0) / 1000})
	season.close()


func _live() -> void:
	var started := Time.get_ticks_msec()
	for i in range(30):
		await get_tree().process_frame
	_marker("live", "end", Time.get_ticks_msec() - started, {})


func _walk_to_busy(season: LeagueSeason) -> String:
	var guard := 0
	while guard < BUSY_WALK:
		var date := season.save.current_date()
		var due: int = (season.record.fixtures.pending_upto(date) as Array).size()
		if due >= BUSY_DUE:
			return date
		var before := date
		var step: Dictionary = season.advance()
		if step.is_empty() or not bool(step.get("ok", true)):
			return ""
		if bool(step.get("complete", false)):
			return ""
		if season.save.current_date() == before:
			return ""
		guard += 1
	return ""


func _device_line() -> void:
	print("DEVICE model=%s os=%s renderer=%s cpus=%d scenario=%s seed=%d" % [
		OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(),
		OS.get_processor_count(), scenario, seed_value])


func _marker(phase: String, edge: String, wall_ms: int, extra: Dictionary = {}) -> void:
	var parts := PackedStringArray(["PERF scenario=%s phase=%s edge=%s wall_ms=%d" % [
		scenario, phase, edge, wall_ms]])
	for key in extra:
		parts.append("%s=%s" % [key, extra[key]])
	print(" ".join(parts))


func _print_frame_summary() -> void:
	if frames.is_empty():
		print("PERF scenario=%s frames=0" % scenario)
		return
	var sorted_frames := frames.duplicate()
	sorted_frames.sort()
	var p95 := float(sorted_frames[int((sorted_frames.size() - 1) * 0.95)])
	print("PERF scenario=%s frames=%d p50_ms=%.2f p95_ms=%.2f worst_ms=%.2f over_cap=%d wall_ms=%.1f" % [
		scenario, frames.size(), float(sorted_frames[(sorted_frames.size() - 1) / 2]), p95,
		worst_ms, over_cap, _frames_seconds() * 1000.0])


func _hud_open() -> void:
	if not DisplayCaps.can_read_frame():
		return
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 60
	add_child(hud_layer)
	hud_label = Label.new()
	hud_label.add_theme_font_override("font", UiTheme.bold())
	hud_label.add_theme_font_size_override("font_size", 12)
	hud_label.position = Vector2(12, 12)
	hud_layer.add_child(hud_label)


func _hud_tick(delta: float) -> void:
	if hud_label == null:
		return
	hud_elapsed += delta
	if hud_elapsed < HUD_REFRESH:
		return
	hud_elapsed = 0.0
	var count := frames.size()
	var fps := float(count) / maxf(0.001, _frames_seconds())
	var memory := float(Performance.get_monitor(Performance.MEMORY_STATIC)) / (1024.0 * 1024.0)
	hud_label.text = "PERF %d fps  worst %.1f ms  %d over %.0f  %.0f MB" % [
		int(round(fps)), worst_ms, over_cap, FRAME_CAP_MS, memory]


func _frames_seconds() -> float:
	var sum := 0.0
	for ms in frames:
		sum += float(ms) / 1000.0
	return sum


func _hud_close() -> void:
	if hud_layer != null and is_instance_valid(hud_layer):
		hud_layer.queue_free()
	hud_layer = null
	hud_label = null
# gd-tools: no cover end
