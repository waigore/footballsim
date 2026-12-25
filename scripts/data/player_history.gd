class_name PlayerHistory
extends RefCounted


const HISTORY_TABLE := "player_history"
const STAT_TABLE := "league_player_stat"
const ARCHIVE_TABLE := "player_season_archive"


static func available() -> bool:
	return PLDatabase.table_exists(HISTORY_TABLE)


static func player_spells(player_id: String) -> Array:
	if player_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT h.club_id, h.competition_id, h.from_date, h.to_date, "
		+ "COALESCE(c.name, h.club_id) AS club_name, "
		+ "(SELECT d.fee FROM deal d WHERE d.player_id = h.player_id "
		+ "AND d.from_club_id = h.club_id AND d.signed_on = h.to_date AND d.state = 'signed' "
		+ "ORDER BY d.rowid DESC LIMIT 1) AS fee "
		+ "FROM player_history h LEFT JOIN club c ON c.id = h.club_id "
		+ "WHERE h.player_id = ? AND h.kind = 'spell' "
		+ "ORDER BY h.from_date, h.id;", [player_id])


static func club_spells(club_id: String) -> Array:
	if club_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT h.player_id, h.from_date, h.to_date, p.name AS player_name, p.pos AS pos "
		+ "FROM player_history h JOIN player p ON p.id = h.player_id "
		+ "WHERE h.club_id = ? AND h.kind = 'spell' "
		+ "ORDER BY h.to_date DESC, p.name;", [club_id])


static func club_lines(player_id: String) -> Array:
	if player_id == "":
		return []
	var parts: Array = []
	if PLDatabase.table_exists(STAT_TABLE):
		parts.append(
			"SELECT club_id, competition_id, season_index, apps, goals, assists, yellow, red "
			+ "FROM league_player_stat WHERE player_id = ?")
	if PLDatabase.table_exists(ARCHIVE_TABLE):
		parts.append(
			"SELECT club_id, competition_id, season_index, apps, goals, assists, yellow, red "
			+ "FROM player_season_archive WHERE player_id = ?")
	if parts.is_empty():
		return []
	var rows := PLDatabase.rows(" UNION ALL ".join(parts) + " ORDER BY season_index, club_id;",
		[player_id, player_id])
	var repo := PLRepository.shared()
	for row in rows:
		var club_id := str(row.get("club_id", ""))
		var name := repo.club_name(club_id)
		row["club_name"] = name if name != "" else club_id
		row["club_abbr"] = repo.club_abbr(club_id)
	return rows
