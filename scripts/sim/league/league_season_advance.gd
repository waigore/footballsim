class_name LeagueSeasonAdvance
extends RefCounted


static func begin(season: LeagueSeason) -> LeagueBusyJob:
	var ctx := {
		"season": season, "queue": [], "played": [], "pending": [], "date": "",
		"settling": false, "result": {},
	}
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return _reload(ctx))
	job.push(func() -> Dictionary: return _prepare(ctx, job))
	return job


static func auto(season: LeagueSeason, resume: bool = false) -> LeagueBusyJob:
	var ctx := {
		"season": season, "queue": [], "played": [], "pending": [], "date": "",
		"settling": false, "result": {}, "auto": true, "resume": resume,
		"first": true, "days": 0,
	}
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return _reload(ctx))
	job.push(func() -> Dictionary: return _prepare(ctx, job))
	return job


static func to_date(season: LeagueSeason, target: String) -> LeagueBusyJob:
	var ctx := {
		"season": season, "queue": [], "played": [], "pending": [], "date": "",
		"settling": false, "result": {}, "target": target, "force_auto": true, "days": 0,
	}
	var job := LeagueBusyJob.new()
	job.push(func() -> Dictionary: return _reload(ctx))
	job.push(func() -> Dictionary: return _prepare(ctx, job))
	return job


static func _reload(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	if season == null or season.save == null or season.record == null:
		ctx["result"] = {"ok": false}
		return {"ok": true, "result": ctx["result"]}
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	if season.save.status() != "complete":
		SeasonFastRollover.drain(season)
	if season.save.status() == "complete" or SeasonCycleState.cycle_over(season):
		ctx["settling"] = true
	return {"ok": true}


static func _prepare(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	if bool(ctx["settling"]):
		season.save.set_status("complete")
		SeasonSettle.apply(season)
		ctx["result"] = {"ok": true, "date": season.save.current_date(), "played": [],
			"pending": [], "complete": true, "stop": "podium"}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var date := season.save.current_date()
	var target := str(ctx.get("target", ""))
	if job.stop_requested:
		ctx["result"] = {"ok": true, "date": date, "played": [], "pending": [],
			"complete": false, "target": target, "stopped": true, "end": date,
			"stop": "stopped"}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	if bool(ctx.get("auto", false)):
		if NewsQuery.has_unread(season.save, date):
			ctx["result"] = {"ok": true, "date": date, "played": [], "pending": [],
				"complete": false, "stop": "news"}
			season.last_advance = ctx["result"]
			return {"ok": true, "result": ctx["result"]}
		var attention := _attention(season, date)
		var started := bool(ctx.get("resume", false)) and bool(ctx.get("first", true))
		if not attention.is_empty() and not started:
			ctx["result"] = {"ok": true, "date": date, "played": [], "pending": [],
				"complete": false, "stop": "fixtures"}
			season.last_advance = ctx["result"]
			return {"ok": true, "result": ctx["result"]}
	if target != "" and date >= target:
		ctx["result"] = {"ok": true, "date": date, "played": [], "pending": [],
			"complete": false, "target": target}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var held := _preseason_stop(season, date, target)
	if not held.is_empty():
		var stopped := {"ok": true, "date": date, "played": [], "pending": [held],
			"complete": false, "target": target, "stopped": true, "end": date,
			"stop": "fixtures"}
		season.last_advance = stopped
		return {"ok": true, "result": stopped}
	ctx["date"] = date
	ctx["due"] = season.record.fixtures.pending_upto(date)
	var playable := FixtureScheduler.playable(season.save, ctx["due"])
	ctx["queue"] = []
	ctx["fast_queue"] = []
	for raw in playable:
		var row: Dictionary = raw
		if _full_path(season.save, row):
			(ctx["queue"] as Array).append(row)
		else:
			(ctx["fast_queue"] as Array).append(row)
	ctx["played"] = []
	ctx["pending"] = []
	for i in range((ctx["queue"] as Array).size()):
		var index := i
		job.push(func() -> Dictionary: return _fixture(ctx, index, job))
	if not (ctx["fast_queue"] as Array).is_empty():
		job.push(func() -> Dictionary: return _fast_day(ctx, job))
	job.push(func() -> Dictionary: return _finish(ctx, job))
	return {"ok": true}


static var force_fast_fixtures := false


static func _full_path(save: LeagueSave, fx: Dictionary) -> bool:
	if force_fast_fixtures:
		return false
	var cid := str(fx.get("competition_id", ""))
	if save.is_full(cid):
		return true
	if int((fx as Dictionary).get("watched", 0)) == 1:
		return true
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	return LeagueInterest.follows(save, home) or LeagueInterest.follows(save, away)


static func _fast_day(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var state: Variant = ctx.get("fast_day")
	if not (state is Dictionary) or (state as Dictionary).is_empty():
		if job != null and job.stop_requested and (ctx["played"] as Array).is_empty():
			ctx["halt"] = true
			return {"ok": true}
		state = LeagueSeasonSim.fast_day_begin(season, ctx["fast_queue"])
		ctx["fast_day"] = state
		if (state as Dictionary).is_empty():
			ctx["fast_day"] = null
			return {"ok": true}
	job.label = LeagueSeasonSim.FAST_LABEL
	if not LeagueSeasonSim.fast_day_step(state as Dictionary, LeagueSeasonSim.fast_budget_usec):
		return {"ok": true, "again": true}
	var reports: Array = (state as Dictionary).get("reports", [])
	(ctx["played"] as Array).append_array(reports)
	ctx["fast_day"] = null
	job.label = ""
	return {"ok": true}


static func _fixture(ctx: Dictionary, index: int, job: LeagueBusyJob) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var fx: Dictionary = (ctx["queue"] as Array)[index]
	if bool(ctx.get("halt", false)):
		return {"ok": true}
	if job != null and job.stop_requested and (ctx["played"] as Array).is_empty():
		ctx["halt"] = true
		return {"ok": true}
	if int(fx["watched"]) == 1 and not bool(ctx.get("force_auto", false)):
		(ctx["pending"] as Array).append(fx)
		return {"ok": true}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	(ctx["played"] as Array).append(LeagueSeasonSim.fixture(season, fx))
	PLDatabase.transaction("COMMIT;")
	return {"ok": true}


static func _finish(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var date := str(ctx["date"])
	var played: Array = ctx["played"]
	var pending: Array = ctx["pending"]
	var target := str(ctx.get("target", ""))
	if job.stop_requested and played.is_empty() and pending.is_empty():
		ctx["result"] = {"ok": true, "date": date, "played": [], "pending": [],
			"complete": false, "target": target, "stopped": true, "end": date,
			"stop": "stopped"}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var held := FixtureScheduler.deferred(season.save, ctx.get("due", []))
	if not held.is_empty():
		FixtureScheduler.reschedule(season.save, held, date)
	if not pending.is_empty():
		ctx["result"] = {"ok": true, "date": date, "played": played, "pending": pending,
			"complete": false, "stop": "fixtures",
			"play": bool(ctx.get("auto", false)) and bool(ctx.get("resume", false)) \
				and bool(ctx.get("first", true))}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	SeasonFastRollover.drain(season)
	if (target != "" and season.record.fixtures.unplayed() == 0) \
			or SeasonCycleState.finished_cycle(season) != "":
		season.save.set_status("complete")
		SeasonSettle.apply(season)
		ctx["result"] = {"ok": true, "date": date, "played": played, "pending": [],
			"complete": true, "target": target, "stop": "podium"}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var news := {} if job.stop_requested else _news_after_day(ctx, date, played)
	if not news.is_empty():
		return news
	var next := next_date(season, date)
	if next == "":
		season.save.set_status("complete")
		SeasonSettle.apply(season)
		ctx["result"] = {"ok": true, "date": date, "played": played, "pending": [],
			"complete": true, "target": target, "stop": "podium"}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	LeagueClock.move(season, date, next)
	if bool(ctx.get("auto", false)):
		return _auto_step(ctx, job, next, played)
	if target != "":
		ctx["days"] = int(ctx.get("days", 0)) + 1
		ctx["result"] = {"ok": true, "date": next, "next_date": next, "played": played,
			"pending": [], "complete": false, "target": target}
		if job.stop_requested:
			ctx["result"]["stopped"] = true
			ctx["result"]["end"] = next
			season.last_advance = ctx["result"]
			return {"ok": true, "result": ctx["result"]}
		season.last_advance = ctx["result"]
		if next >= target:
			return {"ok": true, "result": ctx["result"]}
		job.push(func() -> Dictionary: return _prepare(ctx, job))
		return {"ok": true}
	ctx["result"] = {"ok": true, "date": date, "next_date": next, "played": played,
		"pending": [], "complete": false}
	season.last_advance = ctx["result"]
	return {"ok": true, "result": ctx["result"]}



static func _news_after_day(ctx: Dictionary, date: String, played: Array) -> Dictionary:
	if not bool(ctx.get("auto", false)) and not bool(ctx.get("force_auto", false)):
		return {}
	var season: LeagueSeason = ctx["season"]
	if not NewsQuery.has_unread(season.save, date):
		return {}
	ctx["result"] = {"ok": true, "date": date, "played": played, "pending": [],
		"complete": false, "stop": "news"}
	season.last_advance = ctx["result"]
	return {"ok": true, "result": ctx["result"]}


static func _auto_step(ctx: Dictionary, job: LeagueBusyJob, next: String,
		played: Array) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	ctx["first"] = false
	ctx["days"] = int(ctx.get("days", 0)) + 1
	ctx["result"] = {"ok": true, "date": next, "next_date": next, "played": played,
		"pending": [], "complete": false}
	if job.stop_requested or int(ctx["days"]) >= 400:
		ctx["result"]["stopped"] = true
		ctx["result"]["end"] = next
		ctx["result"]["stop"] = "stopped"
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	season.last_advance = ctx["result"]
	job.push(func() -> Dictionary: return _prepare(ctx, job))
	return {"ok": true}


static func _preseason_stop(season: LeagueSeason, date: String, target: String) -> Dictionary:
	if target == "" or target <= date:
		return {}
	if not _modern_friendlies(season):
		var end := Friendlies.window_end(season)
		if end == "" or target <= end:
			return {}
		for fx in season.record.fixtures.pending_upto(date):
			var row: Dictionary = fx
			if not Friendlies.fixture_is_friendly(row):
				continue
			if _followed(season, row):
				return row
		return {}
	for fx in season.record.fixtures.pending_upto(date):
		var row: Dictionary = fx
		if not Friendlies.fixture_is_friendly(row):
			continue
		if _followed(season, row):
			return row
	return {}


static func _modern_friendlies(season: LeagueSeason) -> bool:
	if PLDatabase.get_db() == null or not PLDatabase.table_exists("save_meta"):
		return false
	return not PLDatabase.row(
		"SELECT value FROM save_meta WHERE key = 'friendly_windows' LIMIT 1;").is_empty()


static func _followed(season: LeagueSeason, row: Dictionary) -> bool:
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	return LeagueInterest.follows(season.save, home) \
		or LeagueInterest.follows(season.save, away)


static func _attention(season: LeagueSeason, date: String) -> Array:
	var out: Array = []
	if season == null or season.record == null:
		return out
	for fx in season.record.fixtures.pending_upto(date):
		if int((fx as Dictionary).get("watched", 0)) == 1:
			out.append(fx)
	return out


static func next_date(season: LeagueSeason, date: String) -> String:
	var d := FixtureCalendar.add_days(date, 1)
	if d > str(season.rules.get("season_end", d)) and season.record.fixtures.unplayed() == 0:
		return ""
	return d
