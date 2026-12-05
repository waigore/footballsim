class_name LeagueCalendarViewBuilder
extends RefCounted


static func build(screen: Object, state: Dictionary, season: LeagueSeason) -> Dictionary:
	var filter := str(screen.state.calendar_filter)
	return {"month": screen.state.month, "day": screen.state.day, "days": screen.state.days_cache,
		"day_fixtures": screen.state.day_fixtures, "interests": state.get("interests", []),
		"filter": filter, "filters": filters(season, filter),
		"can_advance": can_advance(screen, state, season),
		"advance_target": str(screen.state.advance_target),
		"advance_notice": str(screen.state.advance_notice),
		"touch": bool(screen.touch)}


static func can_advance(screen: Object, state: Dictionary, season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.finishing:
		return false
	if str(state.get("status", "")) == "complete":
		return false
	if int(state.get("total", 0)) - int(state.get("played", 0)) <= 0:
		return false
	var current := str(state.get("date", ""))
	var chosen := str(screen.state.day)
	return chosen != "" and current != "" and chosen > current


static func filters(season: LeagueSeason, filter: String) -> Array:
	var out: Array = [{"id": "", "label": "ALL", "selected": filter == ""}]
	if season == null or season.save == null:
		return out
	for cid in LeagueEurope.active_ids(season.save):
		out.append({"id": str(cid), "label": LeagueEurope.badge(str(cid)),
			"selected": filter == str(cid)})
	return out
