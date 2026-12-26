class_name SwissCrossBorder
extends RefCounted


const ASSOCIATION := "SUI"
const CROSS := "LIE"


static func eligible(club_id: String) -> bool:
	return club_id != "" and LeagueUefa.association_of(club_id) == ASSOCIATION


static func swiss_champion(rows: Array) -> Dictionary:
	for raw in rows:
		var row: Dictionary = raw
		if eligible(str(row.get("club_id", ""))):
			return row
	return rows[0] if not rows.is_empty() else {}


static func lie_club_id() -> String:
	var row := PLDatabase.row(
		"SELECT id FROM club WHERE country = ? AND stub = 0 ORDER BY id LIMIT 1;", [CROSS])
	return str(row.get("id", ""))


static func cup_lines(save: LeagueSave) -> Array:
	var out: Array = []
	if save == null:
		return out
	var rows := LeagueCupPools.reading(save, "SC")
	if rows.is_empty():
		return out
	var clubs := 0
	var stubs := 0
	for key in rows.keys():
		var row: Variant = rows[key]
		if not row is Dictionary:
			continue
		if str((row as Dictionary).get("source", "")) == "STUB SLOT":
			stubs += 1
		else:
			clubs += 1
	out.append("POOL  %d ENTRANTS · %d SWISS LEAGUE CLUBS + %d LOWER-TIER STUBS"
		% [clubs + stubs, clubs, stubs])
	out.append("FC VADUZ (LIE) IS NOT ELIGIBLE · ITS PLACE GOES TO A SWISS STUB")
	return out


static func market_note(season: LeagueSeason) -> String:
	if season == null or season.save == null:
		return ""
	if not season.save.actives.has(SwissSplit.SSL) \
			and not season.save.actives.has(SwissSplit.SCL):
		return ""
	return "FC VADUZ (LIE) USES SWITZERLAND'S WINDOWS WHILE IN THE SWISS PYRAMID"


static func entrants_notes(competition_id: String, rows: Array) -> Array:
	var out: Array = []
	if competition_id != "UECL":
		return out
	var lie := false
	for raw in rows:
		var row: Dictionary = raw
		if str(row.get("association", "")) == CROSS:
			lie = true
			break
	if lie:
		out.append("FC VADUZ PLAYS IN THE SWISS PYRAMID BUT COUNTS AS LIE")
		out.append("IT NEVER TAKES A SWISS UEFA PLACE")
	return out
