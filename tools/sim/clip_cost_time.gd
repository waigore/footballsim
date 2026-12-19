extends "res://tools/shots/harness.gd"

## Measures the first-open cost of an AUTO report goal clip (#818).
##
## Boots the real game scene, settles a generated day, opens the report with the
## most goals and times tap → clip-viewer. A cold row is uncached and pays the
## short sim; a warm row is already stored. It also prints the phases of one cold
## draw (prepare / 600-tick sim / pack+write) and the worst stall of one bit of
## work, which is what the loading chunk actually spends.
##
##   godot --headless --path . --script res://tools/sim/clip_cost_time.gd
##   godot --path . --script res://tools/sim/clip_cost_time.gd            (windowed)
##
## On a device the same numbers arrive through the engine log:
##
##   adb shell am start -n com.waigore.footballsim.debug/com.godot.game.GodotAppLauncher \
##     --es cmdline "--clip-cost"
##   adb logcat -d -s godot:V | grep PERF
##
## Exits 1 when a cold open exceeds the ~120 ms budget the issue names.

const BUDGET_MS := 120.0
const MAX_ROWS := 8
const SLICES: Array = [60, 30, 15]

var game = null
var season = null
var fixture := ""
var rows := 0

var cold: Array = []
var warm_rows: Array = []
var cold_frames: Array = []

func _initialize() -> void:
	game = load("res://scenes/main.tscn").instantiate()
	root.add_child(game)
	await _frames(4)
	season = LeagueSeason.create("Clip Cost Time", "generated", "fixture_days", 2026)
	if season == null:
		_fail("the generated season was not created")
		return
	season.advance()
	var best := 0
	for fx in season.record.fixtures.all():
		var count: int = season.record.clips.list(str(fx["id"])).size()
		if count > best:
			best = count
			fixture = str(fx["id"])
	if fixture == "":
		_fail("the settled day stored no auto clip")
		return
	rows = mini(best, MAX_ROWS)
	print("CLIP_COST device=%s os=%s renderer=%s cpus=%d" % [
		OS.get_model_name(), OS.get_version(), RenderingServer.get_video_adapter_name(),
		OS.get_processor_count()])
	print("CLIP_COST fixture=%s rows=%d" % [fixture, rows])
	game.menus.league.show_season(season)
	game.menus.league.screen.pages.show_report(fixture)
	await _frames(4)
	_phases()
	_stalls()
	await _wear(0)
	await _wear(1)
	_verdict()
	quit(0 if _mean(cold) <= BUDGET_MS else 1)

func _phases() -> void:
	var draw := LeagueClipDraw.new(season.record.clips)
	var prepare: Array = []
	var sim: Array = []
	var store: Array = []
	for row in season.record.clips.list(fixture):
		var index := int(row["goal_index"])
		_uncache()
		var t0 := Time.get_ticks_usec()
		var build = draw.begin_build(fixture, index)
		var t1 := Time.get_ticks_usec()
		if build == null:
			continue
		while not build.advance(600):
			pass
		var t2 := Time.get_ticks_usec()
		draw.finish_build(fixture, index, build)
		var t3 := Time.get_ticks_usec()
		prepare.append(float(t1 - t0) / 1000.0)
		sim.append(float(t2 - t1) / 1000.0)
		store.append(float(t3 - t2) / 1000.0)
	print("CLIP_COST phases n=%d prepare_ms=%.1f sim600_ms=%.1f store_ms=%.1f" % [
		prepare.size(), _mean(prepare), _mean(sim), _mean(store)])

func _stalls() -> void:
	var draw := LeagueClipDraw.new(season.record.clips)
	var parts: Array = []
	for slice in SLICES:
		var worst: Array = []
		for row in season.record.clips.list(fixture):
			_uncache()
			var build = draw.begin_build(fixture, int(row["goal_index"]))
			if build == null:
				continue
			var top := 0.0
			var guard := 0
			while guard < 128:
				var t0 := Time.get_ticks_usec()
				var done: bool = build.advance(int(slice))
				top = maxf(top, float(Time.get_ticks_usec() - t0) / 1000.0)
				guard += 1
				if done:
					break
			worst.append(top)
		parts.append("tick=%d worst_ms=%.1f" % [int(slice), _mean(worst)])
	print("CLIP_COST stalls %s" % " | ".join(parts))

## One pass over the report's door: `warm` is 0 for the cold rows and 1 for the
## cached ones. Every cold row is uncached first so each tap pays a real build.
func _wear(warm: int) -> void:
	var seen: Array = []
	var gaps: Array = []
	for i in range(rows):
		if warm == 0:
			_uncache(i)
			game.menus.league.screen.state.report = season.report(fixture)
			game.menus.league.screen.refresh()
			await _frames(2)
		var one := await _tap(i)
		if one.is_empty():
			print("CLIP_COST %s row=%d SKIPPED" % ["cold" if warm == 0 else "warm", i])
			continue
		seen.append(float(one["ms"]))
		gaps.append(float(one["worst"]))
		if warm == 0:
			cold_frames.append(int(one["frames"]))
		print("CLIP_COST %s row=%d ms=%.1f frames=%d worst_gap_ms=%.1f" % [
			"cold" if warm == 0 else "warm", i, float(one["ms"]), int(one["frames"]),
			float(one["worst"])])
		await _close()
	if warm == 0:
		cold = seen
	else:
		warm_rows = seen

func _tap(index: int) -> Dictionary:
	var has := false
	for row in game.menus.league.screen.state.report.get("highlights", []):
		if int(row.get("goal_index", -1)) == index:
			has = true
	if not has:
		return {}
	var started := Time.get_ticks_usec()
	game.menus.league.screen.click("goal:%d" % index)
	var frames := 0
	var worst := 0.0
	var last := started
	var guard := Time.get_ticks_usec() + 30_000_000
	while game.replay == null and Time.get_ticks_usec() < guard:
		await process_frame
		var now := Time.get_ticks_usec()
		if frames > 0:
			worst = maxf(worst, float(now - last) / 1000.0)
		last = now
		frames += 1
	if game.replay == null:
		return {}
	return {"ms": float(Time.get_ticks_usec() - started) / 1000.0, "frames": frames, "worst": worst}

func _close() -> void:
	if game.replay != null:
		game.replay.finish(false)
		game.replay = null
	game.menus.league.watch.on_goal_clip_done()
	await _frames(4)

func _uncache(index := -1) -> void:
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = NULL WHERE fixture_id = ?"
		+ (" AND goal_index = ?;" if index >= 0 else ";"),
		[fixture, index] if index >= 0 else [fixture])

func _verdict() -> void:
	print(("CLIP_COST SUMMARY cold_n=%d cold_mean_ms=%.1f cold_worst_ms=%.1f frames=%s "
		+ "warm_n=%d warm_mean_ms=%.1f warm_worst_ms=%.1f budget_ms=%.0f") % [
			cold.size(), _mean(cold), _worst(cold), str(cold_frames), warm_rows.size(),
			_mean(warm_rows), _worst(warm_rows), BUDGET_MS])
	print("CLIP_COST VERDICT %s" % ("within budget" if _mean(cold) <= BUDGET_MS else "OVER budget"))

func _mean(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var sum := 0.0
	for v in values:
		sum += float(v)
	return sum / float(values.size())

func _worst(values: Array) -> float:
	var top := 0.0
	for v in values:
		top = maxf(top, float(v))
	return top

func _fail(why: String) -> void:
	print("CLIP_COST EXIT %s" % why)
	quit(1)
