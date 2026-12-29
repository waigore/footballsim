class_name ProfileScenarioRuns
extends RefCounted


var host: ProfileScenario


func _init(owner: ProfileScenario) -> void:
	host = owner


# gd-tools: no cover start
func dispatch() -> void:
	if host.perf_hud:
		host.hud.open(host)
	match host.scenario:
		"all-leagues-create":
			await all_leagues_create()
		"busy-continue":
			await busy_continue()
		"market-window":
			await market_window()
		"match-watch":
			await match_watch()
		"goal-clip":
			await goal_clip()
		_:
			await live()


func season(wanted: Array, epoch: String = "") -> LeagueSeason:
	var job := LeagueSeasonBoot.begin_create("Profile", "generated", "", host.seed_value, wanted,
		false, [], false, false, epoch)
	var started := Time.get_ticks_msec()
	var worst := 0
	var catch_peak := 0
	var catch_base := -1
	while not job.finished():
		var mem_before := OS.get_static_memory_usage()
		var t0 := Time.get_ticks_usec()
		job.step(LeagueBusyJob.BUDGET_USEC)
		var spent := int(Time.get_ticks_usec() - t0) / 1000
		worst = maxi(worst, spent)
		if job.label == SeasonMidseasonCatchup.LABEL:
			if catch_base < 0:
				catch_base = mem_before
			catch_peak = maxi(catch_peak, OS.get_static_memory_usage())
	if job.failed:
		printerr("PROFILE create failed: %s" % job.error)
		return null
	var extra := {"worst_slice_ms": worst, "steps": job.total}
	if epoch != "":
		var summary := SeasonMidseasonCatchup.last_summary
		extra["catchup_fixtures"] = int(summary.get("settled", 0))
		extra["catchup_worst_slice_ms"] = int(summary.get("worst_slice_ms", 0))
		extra["catchup_queries"] = int(summary.get("queries", 0))
		extra["catchup_memory_mb"] = snappedf(
			float(maxi(catch_peak - maxi(catch_base, 0), 0)) / 1048576.0, 0.1)
	host.marker("create", "end", Time.get_ticks_msec() - started, extra)
	return job.result as LeagueSeason


func all_leagues_create() -> void:
	var wanted: Array = ActiveCompetitions.active_ids()
	host.marker("active_ids", "begin", 0, {"competitions": wanted.size(),
		"epoch": host.profile_epoch})
	var started := Time.get_ticks_msec()
	var built := season(wanted, host.profile_epoch)
	if built == null:
		return
	var summary := SeasonMidseasonCatchup.last_summary
	host.marker("midseason_catchup", "end", int(summary.get("wall_ms", 0)), {
		"fixtures": int(summary.get("settled", 0)),
		"real_scores": int(summary.get("real_scores", 0)),
		"worst_slice_ms": int(summary.get("worst_slice_ms", 0)),
		"queries": int(summary.get("queries", 0)), "sql_cap": 500})
	host.marker("install", "end", Time.get_ticks_msec() - started, {
		"fixtures": built.record.fixtures.unplayed()})
	built.close()


func busy_continue() -> void:
	var built := season(ActiveCompetitions.active_ids())
	if built == null:
		return
	var walked := walk_to_busy(built)
	if walked == "":
		printerr("PROFILE no day with %d+ due fixtures in %d Continues" % [
			ProfileScenario.BUSY_DUE, ProfileScenario.BUSY_WALK])
		built.close()
		return
	var job: LeagueBusyJob = LeagueSeasonAdvance.begin(built)
	if job == null:
		built.close()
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
			await host.get_tree().process_frame
	host.marker("continue", "end", Time.get_ticks_msec() - started, {
		"date": walked, "slices": slices, "worst_slice_ms": worst,
		"failed": job.failed})
	built.close()


func market_window() -> void:
	var built := season(["PL", "CH", "L1", "BL", "SA"])
	if built == null:
		return
	var day := "2026-06-15"
	host.marker("market", "begin", 0, {"from": day})
	for i in range(ProfileScenario.MARKET_DAYS):
		var t0 := Time.get_ticks_usec()
		MarketTick.step(built.save, day)
		host.marker("market_day", "end", int(Time.get_ticks_usec() - t0) / 1000, {"day": day})
		day = FixtureCalendar.add_days(day, 1)
	built.close()


func match_watch() -> void:
	var built := season(["PL"])
	if built == null:
		return
	var league: LeagueHost = host.game.menus.league
	league.show_season(built)
	if host.game.prematch != null and host.game.prematch.is_open():
		host.game.prematch.screen.click("kick")
	var fixture := ""
	for fx in built.plan():
		fixture = str(fx["id"])
		break
	if fixture == "":
		printerr("PROFILE the plan carried no fixture to watch")
		built.close()
		return
	host.marker("watch", "begin", 0, {"fixture": fixture})
	league.screen.click("toggle:" + fixture)
	league.screen.click("continue")
	if host.game.prematch != null and host.game.prematch.is_open():
		host.game.prematch.screen.click("kick")
	var started := Time.get_ticks_msec()
	var guard := 0
	while league.watch.settling() and guard < 40000:
		league.watch.tick()
		guard += 1
		if guard % 16 == 0:
			await host.get_tree().process_frame
	host.marker("watch", "end", Time.get_ticks_msec() - started, {"ticks": guard})
	built.close()


func goal_clip() -> void:
	var built := season(["PL"])
	if built == null:
		return
	built.advance()
	var fixture := ""
	var best := 0
	for fx in built.record.fixtures.all():
		var count: int = built.record.clips.list(str(fx["id"])).size()
		if count > best:
			best = count
			fixture = str(fx["id"])
	if fixture == "":
		printerr("PROFILE the settled day stored no auto clip")
		built.close()
		return
	host.marker("clip", "begin", 0, {"fixture": fixture,
		"rows": mini(best, ProfileScenario.CLIP_MAX_ROWS)})
	var shown := 0
	for row in built.record.clips.list(fixture):
		if shown >= ProfileScenario.CLIP_MAX_ROWS:
			break
		shown += 1
		PLDatabase.execute(
			"UPDATE goal_highlight SET bytes = NULL WHERE fixture_id = ? AND goal_index = ?;",
			[fixture, int(row["goal_index"])])
		var t0 := Time.get_ticks_usec()
		var build = LeagueHighlights.begin_build(built.record.clips, fixture,
			int(row["goal_index"]))
		if build == null:
			continue
		while not build.advance(600):
			pass
		var sim := Time.get_ticks_usec()
		LeagueHighlights.finish_build(built.record.clips, fixture, int(row["goal_index"]), build)
		host.marker("clip_row", "end", int(Time.get_ticks_usec() - t0) / 1000, {
			"goal": int(row["goal_index"]), "sim_ms": int(sim - t0) / 1000})
	built.close()


func live() -> void:
	var started := Time.get_ticks_msec()
	for i in range(30):
		await host.get_tree().process_frame
	host.marker("live", "end", Time.get_ticks_msec() - started, {})


func walk_to_busy(built: LeagueSeason) -> String:
	var guard := 0
	while guard < ProfileScenario.BUSY_WALK:
		var date := built.save.current_date()
		var due: int = (built.record.fixtures.pending_upto(date) as Array).size()
		if due >= ProfileScenario.BUSY_DUE:
			return date
		var before := date
		var step: Dictionary = built.advance()
		if step.is_empty() or not bool(step.get("ok", true)):
			return ""
		if bool(step.get("complete", false)):
			return ""
		if built.save.current_date() == before:
			return ""
		guard += 1
	return ""
# gd-tools: no cover end
