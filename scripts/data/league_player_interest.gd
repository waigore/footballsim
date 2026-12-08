class_name LeaguePlayerInterest
extends RefCounted


var save: LeagueSave = null

func _init(owner: LeagueSave) -> void:
	save = owner


func list() -> Array:
	save.ensure_open()
	if not PLDatabase.table_exists("player_interest"):
		return []
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT i.player_id FROM player_interest i JOIN player p ON p.id = i.player_id "
		+ "ORDER BY p.name, p.id;"):
		out.append(str(row["player_id"]))
	return out


func is_starred(player_id: String) -> bool:
	if save == null or save.path == "" or not FileAccess.file_exists(save.path):
		return false
	if not save.ensure_open():
		return false
	if not PLDatabase.table_exists("player_interest"):
		return false
	return not PLDatabase.row(
		"SELECT player_id FROM player_interest WHERE player_id = ?;", [player_id]).is_empty()


func has_player(player_id: String) -> bool:
	save.ensure_open()
	return not PLDatabase.row("SELECT id FROM player WHERE id = ?;", [player_id]).is_empty()


func set_starred(player_id: String, star: bool) -> bool:
	save.ensure_open()
	if star:
		if not has_player(player_id):
			return false
		return PLDatabase.execute(
			"INSERT INTO player_interest (player_id) VALUES (?) "
			+ "ON CONFLICT(player_id) DO NOTHING;", [player_id])
	PLDatabase.execute("DELETE FROM player_interest WHERE player_id = ?;", [player_id])
	return true


func sweep_orphans() -> int:
	save.ensure_open()
	return sweep_orphans_static()


static func sweep_orphans_static() -> int:
	if PLDatabase.get_db() == null:
		return 0
	var before := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_interest;").get("n", 0))
	PLDatabase.execute(
		"DELETE FROM player_interest WHERE player_id NOT IN (SELECT id FROM player);")
	var after := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_interest;").get("n", 0))
	return maxi(before - after, 0)


func pending_updates() -> Array:
	save.ensure_open()
	return PLDatabase.rows(
		"SELECT player_id, player_name, last_club_name, age, season_label, reason "
		+ "FROM player_interest_update ORDER BY id;")


func has_pending_updates() -> bool:
	save.ensure_open()
	return not PLDatabase.row("SELECT id FROM player_interest_update LIMIT 1;").is_empty()


func clear_updates() -> void:
	save.ensure_open()
	PLDatabase.execute("DELETE FROM player_interest_update;")


func note_retired(player_id: String, player_name: String, last_club_name: String,
		age: int, season_label: String, reason: String = "retired") -> bool:
	if player_id == "":
		return false
	return PLDatabase.execute(
		"INSERT INTO player_interest_update (player_id, player_name, last_club_name, age, "
		+ "season_label, reason) VALUES (?, ?, ?, ?, ?, ?);",
		[player_id, player_name, last_club_name, age, season_label, reason])


static func note_retired_static(player_id: String, player_name: String, last_club_name: String,
		age: int, season_label: String, reason: String = "retired") -> bool:
	if player_id == "" or PLDatabase.get_db() == null:
		return false
	var label := season_label
	if label == "":
		label = str(PLDatabase.row(
			"SELECT value FROM save_meta WHERE key = 'season_label';").get("value", ""))
	return PLDatabase.execute(
		"INSERT INTO player_interest_update (player_id, player_name, last_club_name, age, "
		+ "season_label, reason) VALUES (?, ?, ?, ?, ?, ?);",
		[player_id, player_name, last_club_name, age, label, reason])


func next_fixture(club_id: String, day: String) -> Dictionary:
	save.ensure_open()
	if club_id == "" or day == "":
		return {}
	return PLDatabase.row(
		"SELECT id, kickoff, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND kickoff >= ? "
		+ "AND (home_club_id = ? OR away_club_id = ?) "
		+ "ORDER BY kickoff, id LIMIT 1;", [day, club_id, club_id])


func active_bids(war_id: String) -> int:
	save.ensure_open()
	if war_id == "":
		return 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_bid WHERE war_id = ? AND state = 'active';",
		[war_id]).get("n", 0))
