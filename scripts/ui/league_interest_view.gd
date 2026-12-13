class_name LeagueInterestView
extends RefCounted


static func build(screen: Object, state: Dictionary, season: LeagueSeason) -> Dictionary:
	var marked: Array = state.get("interests", []) if season != null else []
	var query: String = screen.state.interest_query
	var save: LeagueSave = season.save if season != null else null
	var alerts := LeagueInterestSheet.alerts_of(screen)
	return {"query": query, "clubs": LeagueClubs.rows(marked),
		"results": LeagueClubs.search(query, marked),
		"focus": str(screen.focus.kind), "touch": bool(screen.touch),
		"auto": save != null and LeagueInterest.auto_advance(save) == "on",
		"alerts": alerts, "categories": LeagueInterestAlerts.CATEGORIES,
		"mask": LeagueInterestAlerts.mask_for(save, alerts) if alerts != "" else 0}
