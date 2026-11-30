class_name LeagueInterestView
extends RefCounted


static func build(screen: Object, state: Dictionary, season: LeagueSeason) -> Dictionary:
	var marked: Array = state.get("interests", []) if season != null else []
	var query: String = screen.state.interest_query
	return {"query": query, "clubs": LeagueClubs.rows(marked),
		"results": LeagueClubs.search(query, marked),
		"focus": str(screen.focus.kind), "touch": bool(screen.touch)}
