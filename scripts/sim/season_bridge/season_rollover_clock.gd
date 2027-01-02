class_name SeasonRolloverClock
extends RefCounted


static func maxi_date(a: String, b: String) -> String:
	return a if a >= b else b


static func advance(season: LeagueSeason, hemisphere: String, from_date: String) -> Dictionary:
	var steps: Array = []
	var clock := from_date
	if hemisphere == "":
		clock = maxi_date(SeasonHemisphere.landing(season, "",
			season.record.fixtures.next_date("")), from_date)
	else:
		var other_next := SeasonCycleState.next_date_outside(season, hemisphere)
		var own_next := SeasonHemisphere.landing(season, hemisphere,
			SeasonCycleState.next_date(season, hemisphere))
		if own_next != "" and own_next > clock:
			clock = own_next
		if other_next != "" and other_next < clock:
			clock = other_next
		clock = maxi_date(clock, from_date)
	season.save.set_date(clock)
	season.save.set_matchday(season.matchday_of(clock))
	season.save.set_status("in_progress")
	_reload(season)
	steps.append("clock")
	FixtureScheduler.defer_begin()
	LeagueCupState.start(season)
	steps.append("cup_state")
	LeagueUefaState.start(season)
	LeagueConmebolState.start(season)
	FixtureScheduler.defer_end(season.save)
	steps.append("uefa_state")
	if hemisphere == "":
		FriendliesMint.run(season)
		var refreshed := season.record.fixtures.next_date("")
		if refreshed != "":
			clock = maxi_date(SeasonHemisphere.landing(season, "", refreshed), from_date)
		season.save.set_date(clock)
		season.save.set_matchday(season.matchday_of(clock))
		SeasonAvailability.day_tick(from_date, clock)
		_reload(season)
	elif FriendliesWindows.is_modern(season.save):
		FriendliesMint.run(season, hemisphere)
		_reload(season)
		var row := PLDatabase.row(
			"SELECT MIN(kickoff) AS d FROM league_fixture WHERE status <> 'played' "
			+ "AND kickoff >= ?;", [from_date])
		if row.get("d", null) == null:
			clock = maxi_date(clock, from_date)
		else:
			clock = maxi_date(str(row["d"]), from_date)
		season.save.set_date(clock)
		season.save.set_matchday(season.matchday_of(clock))
		SeasonAvailability.day_tick(from_date, clock)
		_reload(season)
	season.record.interest.force_watch()
	steps.append("interest")
	_reset_market(season, hemisphere != "")
	steps.append("market_scan")
	return {"clock": clock, "trace": steps}


static func _reload(season: LeagueSeason) -> void:
	season.save.reload()
	season.rules_by = season.save.rules_by
	season.rules = season.save.rules


static func _reset_market(season: LeagueSeason, scoped: bool) -> void:
	if not scoped:
		_reload(season)
		MarketTick.invalidate()
		MarketShortlist.reset()
		PLRepository.shared().invalidate()
	else:
		PLRepository.shared().invalidate()
		MarketTick.invalidate()
		MarketShortlist.reset()
