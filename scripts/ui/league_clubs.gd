class_name LeagueClubs
extends RefCounted


static func rows(ids: Array) -> Array:
	var out: Array = []
	for raw in ids:
		var club := PLRepository.shared().club(str(raw))
		if club.is_empty():
			continue
		out.append({
			"id": str(club["id"]), "name": str(club["name"]), "abbr": str(club["abbr"]),
			"color": club.get("color", UiChrome.C_GOLD),
		})
	return out


static func search(query: String, exclude: Array) -> Array:
	var found: Array = []
	for hit in EntitySearch.clubs(query, exclude, 6):
		var club := PLRepository.shared().club(str(hit["id"]))
		found.append({
			"id": str(hit["id"]), "name": str(hit["name"]), "abbr": str(hit["abbr"]),
			"color": club.get("color", UiChrome.C_GOLD),
		})
	return found
