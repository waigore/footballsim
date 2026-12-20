class_name LeagueGroupRows
extends RefCounted


static func groups_of(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT group_id FROM group_member WHERE competition_id = ? "
			+ "ORDER BY group_id;", [competition_id]):
		out.append(str(row["group_id"]))
	return out


static func members(competition_id: String, group_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM group_member WHERE competition_id = ? AND group_id = ? "
			+ "ORDER BY club_id;", [competition_id, group_id]):
		out.append(str(row["club_id"]))
	return out
