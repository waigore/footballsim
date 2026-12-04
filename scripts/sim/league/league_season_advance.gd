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


static func _reload(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	if season == null or season.save == null or season.record == null:
		ctx["result"] = {"ok": false}
		return {"ok": true, "result": ctx["result"]}
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules
	if season.save.status() == "complete" or season.record.fixtures.unplayed() == 0:
		ctx["settling"] = true
	return {"ok": true}


static func _prepare(ctx: Dictionary, job: LeagueBusyJob) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	if bool(ctx["settling"]):
		season.save.set_status("complete")
		SeasonSettle.apply(season)
		ctx["result"] = {"ok": true, "date": season.save.current_date(), "played": [],
			"pending": [], "complete": true}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var date := season.save.current_date()
	ctx["date"] = date
	ctx["due"] = season.record.fixtures.pending_upto(date)
	ctx["queue"] = FixtureScheduler.playable(season.save, ctx["due"])
	ctx["played"] = []
	ctx["pending"] = []
	for i in range((ctx["queue"] as Array).size()):
		var index := i
		job.push(func() -> Dictionary: return _fixture(ctx, index))
	job.push(func() -> Dictionary: return _finish(ctx))
	return {"ok": true}


static func _fixture(ctx: Dictionary, index: int) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var fx: Dictionary = (ctx["queue"] as Array)[index]
	if int(fx["watched"]) == 1:
		(ctx["pending"] as Array).append(fx)
		return {"ok": true}
	PLDatabase.transaction("BEGIN TRANSACTION;")
	(ctx["played"] as Array).append(LeagueSeasonSim.fixture(season, fx))
	PLDatabase.transaction("COMMIT;")
	return {"ok": true}


static func _finish(ctx: Dictionary) -> Dictionary:
	var season: LeagueSeason = ctx["season"]
	var date := str(ctx["date"])
	var played: Array = ctx["played"]
	var pending: Array = ctx["pending"]
	var held := FixtureScheduler.deferred(season.save, ctx.get("due", []))
	if not held.is_empty():
		FixtureScheduler.reschedule(season.save, held, date)
	if not pending.is_empty():
		ctx["result"] = {"ok": true, "date": date, "played": played, "pending": pending,
			"complete": false}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	var next := next_date(season, date)
	if next == "":
		season.save.set_status("complete")
		SeasonSettle.apply(season)
		ctx["result"] = {"ok": true, "date": date, "played": played, "pending": [],
			"complete": true}
		season.last_advance = ctx["result"]
		return {"ok": true, "result": ctx["result"]}
	LeagueClock.move(season, date, next)
	ctx["result"] = {"ok": true, "date": date, "next_date": next, "played": played,
		"pending": [], "complete": false}
	season.last_advance = ctx["result"]
	return {"ok": true, "result": ctx["result"]}


static func next_date(season: LeagueSeason, date: String) -> String:
	if str(season.rules.get("advance_mode", "fixture_days")) == "every_day":
		var d := FixtureCalendar.add_days(date, 1)
		if d > str(season.rules.get("season_end", d)) and season.record.fixtures.unplayed() == 0:
			return ""
		return d
	return season.record.fixtures.next_date(date)
