class_name LeagueClubs
extends RefCounted


static func rows(ids: Array) -> Array:
	var loaded := PLRepository.shared().clubs_by_ids(ids)
	var out: Array = []
	for raw in ids:
		var club: Dictionary = loaded.get(str(raw), {})
		if club.is_empty():
			continue
		out.append({
			"id": str(club["id"]), "name": str(club["name"]), "abbr": str(club["abbr"]),
			"color": club.get("color", UiChrome.C_GOLD),
		})
	return out


static func search(query: String, exclude: Array) -> Array:
	var hits := EntitySearch.clubs(query, exclude, 6)
	var ids: Array = []
	for hit in hits:
		ids.append(str(hit["id"]))
	var loaded := PLRepository.shared().clubs_by_ids(ids)
	var found: Array = []
	for hit in hits:
		var club: Dictionary = loaded.get(str(hit["id"]), {})
		found.append({
			"id": str(hit["id"]), "name": str(hit["name"]), "abbr": str(hit["abbr"]),
			"color": club.get("color", UiChrome.C_GOLD),
		})
	return found
