class_name LeagueMembership
extends RefCounted


static func members(competition_id: String, role: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, role]):
		out.append(str(row["member_id"]))
	return out


static func add_roles(entries: Array, overwrite: bool = true) -> bool:
	if entries.is_empty():
		return true
	var rows: Array = []
	for entry in entries:
		var trio: Array = entry
		rows.append([str(trio[0]), "club", str(trio[1]), str(trio[2])])
	return PLDatabase.insert_many("competition_member",
		["competition_id", "member_kind", "member_id", "role"], rows,
		"REPLACE" if overwrite else "IGNORE")


static func replace_role(competition_id: String, role: String, clubs: Array) -> bool:
	_clear_role(competition_id, role)
	if clubs.is_empty():
		return true
	var entries: Array = []
	for club in clubs:
		entries.append([competition_id, str(club), role])
	return add_roles(entries)


static func clear_club(club_id: String, keep_cups: bool = false) -> void:
	if not keep_cups:
		PLDatabase.execute(
			"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
			[club_id])
		return
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND competition_id NOT IN (SELECT id FROM competition "
		+ "WHERE json_extract(rules, '$.kind') IN ('cup', 'supercup'));", [club_id])


static func clear_competitions(competition_ids: Array, clubs_only: bool = true) -> void:
	var rows: Array = []
	for cid in competition_ids:
		rows.append([str(cid)])
	if rows.is_empty():
		return
	var where := " AND member_kind = 'club'" if clubs_only else ""
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ?" + where + ";", rows)


static func clear_members(pairs: Array) -> void:
	if pairs.is_empty():
		return
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
		+ "AND member_id = ?;", pairs)


static func clear_drops(keep_competition_ids: Array = []) -> void:
	if keep_competition_ids.is_empty():
		PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%';")
		return
	var filters: Array = []
	for _competition_id in keep_competition_ids:
		filters.append("competition_id != ?")
	PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%' "
		+ "AND (%s);" % " AND ".join(filters), keep_competition_ids)


static func move_club(club_id: String, competition_id: String, keep_cups: bool = false) -> void:
	var old := PLRepository.competition_of(club_id)
	clear_club(club_id, keep_cups)
	add_roles([[competition_id, club_id, "member"]])
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;",
		[competition_id, club_id])
	if old != "" and old != competition_id and PLDatabase.table_exists("player_registration"):
		PLDatabase.execute(
			"UPDATE OR REPLACE player_registration SET competition_id = ? "
			+ "WHERE club_id = ? AND competition_id = ?;",
			[competition_id, club_id, old])


static func _clear_role(competition_id: String, role: String) -> void:
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
		+ "AND role = ?;", [competition_id, role])
