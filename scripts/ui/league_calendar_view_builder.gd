class_name LeagueCalendarViewBuilder
extends RefCounted


static func build(screen: Object, state: Dictionary, season: LeagueSeason) -> Dictionary:
	var filter := str(screen.state.calendar_filter)
	return {"month": screen.state.month, "day": screen.state.day, "days": screen.state.days_cache,
		"day_fixtures": screen.state.day_fixtures, "interests": state.get("interests", []),
		"filter": filter, "filters": filters(season, filter),
		"comp_doors": LeagueCompDoors.doors(screen), "touch": bool(screen.touch)}


static func filters(season: LeagueSeason, filter: String) -> Array:
	var out: Array = [{"id": "", "label": "ALL", "selected": filter == ""}]
	if season == null or season.save == null:
		return out
	if Friendlies.has_any():
		out.append({"id": Friendlies.FILTER, "label": "FRIENDLY",
			"selected": filter == Friendlies.FILTER})
	for cid in LeagueEurope.active_ids(season.save):
		out.append({"id": str(cid), "label": LeagueEurope.badge(str(cid)),
			"selected": filter == str(cid)})
	return out
