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
