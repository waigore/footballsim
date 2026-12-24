class_name LeagueClock
extends RefCounted


static func move(season: LeagueSeason, from_date: String, to_date: String) -> bool:
	if season == null or season.save == null or to_date == "":
		return false
	season.save.set_date(to_date)
	season.save.set_matchday(season.matchday_of(to_date))
	LeagueAfcDraw.tick(season)
	SeasonAvailability.day_tick(from_date, to_date)
	SeasonCondition.day_tick(from_date, to_date)
	AvailabilityConstraints.after_move()
	var tick := MarketTick.advance(season.save, from_date, to_date)
	if bool(tick.get("ok", false)):
		season.market_date = str(tick.get("date", to_date))
		season.market_ticks += 1
		season.market_days += int(tick.get("days", 0))
		season.market_day = to_date
	DevelopmentTick.advance(season.save, from_date, to_date)
	JobTick.advance(season.save, from_date, to_date)
	PoissonModel.reset_means()
	return true
