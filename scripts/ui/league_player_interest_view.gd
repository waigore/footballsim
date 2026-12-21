class_name LeaguePlayerInterestView
extends RefCounted


const PAGE_SIZE := 20


static func build(screen: Object, state: Dictionary, season: LeagueSeasonInterest) -> Dictionary:
	var marked: Array = state.get("player_interests", []) if season != null else []
	var query: String = screen.state.player_interest_query
	var page := page_of(screen.state.player_interest_page, marked.size())
	var first := page * PAGE_SIZE
	var slice: Array = marked.slice(first, mini(first + PAGE_SIZE, marked.size()))
	return {"query": query, "players": LeaguePlayers.rows(slice, season),
		"results": LeaguePlayers.search(query, marked, season),
		"page": page, "pages": pages_of(marked.size()), "total": marked.size(),
		"focus": str(screen.focus.kind), "touch": bool(screen.touch)}


static func pages_of(total: int) -> int:
	if total <= 0:
		return 1
	return int(ceil(float(total) / float(PAGE_SIZE)))


static func page_of(raw: Variant, total: int) -> int:
	var want := int(raw) if raw is int or str(raw).is_valid_int() else 0
	return clampi(want, 0, maxi(pages_of(total) - 1, 0))
