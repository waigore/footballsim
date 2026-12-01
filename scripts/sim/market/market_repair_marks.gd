class_name MarketRepairMarks
extends RefCounted


static func mark_available(club_id: String, player_id: String, competition_id: String,
		date: String) -> bool:
	if player_id == "" or not shed_table():
		return false
	var index := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO market_shed (player_id, club_id, competition_id, season_index, "
		+ "date) VALUES (?, ?, ?, ?, ?);",
		[player_id, club_id, competition_id, index, date])


static func unmark_available(player_id: String) -> void:
	if player_id == "" or not shed_table():
		return
	PLDatabase.execute("DELETE FROM market_shed WHERE player_id = ?;", [player_id])


static func shed_marked(club_id: String) -> Dictionary:
	var out := {}
	if not shed_table():
		return out
	for row in PLDatabase.rows("SELECT player_id, competition_id FROM market_shed WHERE club_id = ?;",
			[club_id]):
		out[str(row.get("player_id", ""))] = str(row.get("competition_id", ""))
	return out


static func shed_table() -> bool:
	return not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'market_shed';").is_empty()
