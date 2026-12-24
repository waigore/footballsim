class_name ArgentinaRelegation
extends RefCounted


const APD := "APD"


static func rows(season: LeagueSeason, competition_id: String = APD) -> Array:
	if season == null or season.record == null:
		return []
	var annual := ArgentinaTables.annual(season, competition_id)
	if annual.size() < 2:
		return annual
	var resultado := relegated(season, annual, competition_id)
	if resultado.size() < 2:
		return annual
	var doomed := {}
	for club in resultado:
		doomed[str(club)] = true
	var out: Array = []
	for row in annual:
		if not doomed.has(str((row as Dictionary)["club_id"])):
			out.append(row)
	var tail: Array = []
	for club in resultado:
		for row in annual:
			if str((row as Dictionary)["club_id"]) == str(club):
				tail.append(row)
				break
	out.append_array(tail)
	return out


static func relegated(season: LeagueSeason, annual: Array, competition_id: String = APD) -> Array:
	if annual.size() < 2:
		return []
	var places := mini(maxi(places_of(season, competition_id), 2), annual.size())
	var out: Array = [str((annual[annual.size() - 1] as Dictionary)["club_id"])]
	var promedio := ArgentinaTables.promedio(season, competition_id)
	if not promedio.is_empty():
		var promedio_bottom := str((promedio[promedio.size() - 1] as Dictionary)["club_id"])
		if not out.has(promedio_bottom):
			out.append(promedio_bottom)
	var at := annual.size() - 2
	while out.size() < places and at >= 0:
		var club := str((annual[at] as Dictionary)["club_id"])
		if not out.has(club):
			out.append(club)
		at -= 1
	return out


static func places_of(season: LeagueSeason, competition_id: String) -> int:
	if season == null or season.save == null:
		return 2
	return int(season.save.rules_for(competition_id).get("relegation_places", 2))
