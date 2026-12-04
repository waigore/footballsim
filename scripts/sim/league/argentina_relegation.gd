class_name ArgentinaRelegation
extends RefCounted


const APD := "APD"


static func rows(season: LeagueSeason) -> Array:
	if season == null or season.record == null:
		return []
	var annual := ArgentinaTables.table(season, APD, "")
	if annual.size() < 2:
		return annual
	var resultado := relegated(season, annual)
	if resultado.size() < 2:
		return annual
	var doomed := {str(resultado[0]): true, str(resultado[1]): true}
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


static func relegated(season: LeagueSeason, annual: Array) -> Array:
	if annual.size() < 2:
		return []
	var anual_bottom := str((annual[annual.size() - 1] as Dictionary)["club_id"])
	var promedio := ArgentinaTables.promedio(season)
	if promedio.is_empty():
		return [anual_bottom, str((annual[annual.size() - 2] as Dictionary)["club_id"])]
	var promedio_bottom := str((promedio[promedio.size() - 1] as Dictionary)["club_id"]) \
		if not promedio.is_empty() else anual_bottom
	if promedio_bottom != anual_bottom:
		return [anual_bottom, promedio_bottom]
	return [anual_bottom, str((annual[annual.size() - 2] as Dictionary)["club_id"])]
