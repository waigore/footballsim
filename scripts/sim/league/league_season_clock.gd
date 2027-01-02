class_name LeagueSeasonClock
extends "res://scripts/sim/league/league_season_core.gd"


static func create(name: String, calendar_mode: String, _advance_mode: String = "",
		seed: int = 0, competitions: Array = ["PL"], cups: bool = false,
		cup_countries: Array = [], uefa: bool = false, conmebol: bool = false,
		season_start: String = "") -> LeagueSeasonClock:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.create(name, calendar_mode, _advance_mode, seed, competitions, cups,
		cup_countries, uefa, conmebol, season_start) as LeagueSeasonClock


static func open(slug: String) -> LeagueSeasonClock:
	var boot = load("res://scripts/sim/league/league_season_boot.gd")
	return boot.open(slug) as LeagueSeasonClock


func advance() -> Dictionary:
	if save == null or record == null:
		return {"ok": false}
	save.reload()
	rules_by = save.rules_by
	rules = save.rules
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if save.status() != "complete":
		SeasonFastRollover.drain(self)
	if save.status() == "complete" or SeasonCycleState.cycle_over(self):
		save.set_status("complete")
		SeasonSettle.apply(self)
		PLDatabase.transaction("COMMIT;")
		return {"ok": true, "date": save.current_date(), "played": [], "pending": [], "complete": true}
	var date := save.current_date()
	var played: Array = []
	var pending: Array = []


	var due := record.fixtures.pending_upto(date)
	var playable := FixtureScheduler.playable(save, due)
	var fast: Array = []
	FixtureScheduler.defer_begin()
	for fx in playable:
		if not LeagueSeasonAdvance._full_path(save, fx):
			fast.append(fx)
			continue
		if int(fx["watched"]) == 1:
			pending.append(fx)
		else:
			played.append(LeagueSeasonSim.fixture(self, fx))
	FixtureScheduler.defer_end(save)
	if not fast.is_empty():
		played.append_array(LeagueSeasonSim.fast_day_settle_all(self, fast))
	var held := FixtureScheduler.deferred(save, due)
	if not held.is_empty():
		FixtureScheduler.reschedule(save, held, date)
	if not pending.is_empty():
		PLDatabase.transaction("COMMIT;")
		last_advance = {"ok": true, "date": date, "played": played, "pending": pending, "complete": false}
		return last_advance
	var next := _next_date(date)
	if next == "":
		save.set_status("complete")
		SeasonSettle.apply(self)
		PLDatabase.transaction("COMMIT;")
		last_advance = {"ok": true, "date": date, "played": played, "pending": [], "complete": true}
		return last_advance
	LeagueClock.move(self, date, next)
	PLDatabase.transaction("COMMIT;")
	last_advance = {"ok": true, "date": date, "next_date": next, "played": played, "pending": [], "complete": false}
	return last_advance


func roll_clock() -> void:
	if save == null or save.status() == "complete":
		return
	SeasonFastRollover.drain(self)
	if SeasonCycleState.cycle_over(self):
		save.set_status("complete")
		SeasonSettle.apply(self)
		return
	if not record.fixtures.pending_upto(save.current_date()).is_empty():
		return
	var next := _next_date(save.current_date())
	if next == "":
		save.set_status("complete")
		SeasonSettle.apply(self)
		return
	var crossed := save.current_date()
	LeagueClock.move(self, crossed, next)


func _next_date(date: String) -> String:
	if SeasonCycleState.cycle_over(self):
		return ""
	return FixtureCalendar.add_days(date, 1)


func matchday_of(date: String) -> int:
	var rows := record.fixtures.on(date)
	var gw := 0
	for fx in rows:
		gw = maxi(gw, int(fx["matchday"]))
	if gw > 0:
		return gw
	return save.matchday()
