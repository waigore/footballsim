class_name DevelopmentView
extends RefCounted


static func available() -> bool:
	return PLDatabase.table_exists("player_development")


static func academy_available() -> bool:
	return PLDatabase.table_exists("club_academy")


static func grades(club_id: String) -> Dictionary:
	if club_id == "" or not academy_available():
		return {}
	return PLDatabase.row("SELECT facilities, coaching, mentoring FROM club_academy "
		+ "WHERE club_id = ?;", [club_id])


static func row(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM player_development WHERE player_id = ?;", [player_id])


static func history(player_id: String) -> Array:
	if player_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT age_years, ovr FROM player_development_history WHERE player_id = ? "
		+ "ORDER BY month_key;", [player_id])


static func potential(player_id: String, fallback: int = 0) -> int:
	var found := row(player_id)
	if found.is_empty():
		return fallback
	return int(found.get("potential", fallback))


static func card(player_id: String) -> Dictionary:
	if player_id == "":
		return {}
	if not available():
		var plain := PLDatabase.row("SELECT pos, age, ovr FROM player WHERE id = ?;",
			[player_id])
		if not plain.is_empty():
			plain["pot"] = 0
		return plain
	return PLDatabase.row(
		"SELECT p.pos, p.age, p.ovr, COALESCE(d.potential, 0) AS pot FROM player p "
		+ "LEFT JOIN player_development d ON d.player_id = p.id WHERE p.id = ?;", [player_id])


static func peak_age(player_id: String, fallback: float = 27.0) -> float:
	var found := row(player_id)
	if found.is_empty():
		return fallback
	return float(found.get("peak_age", fallback))


static func club_players(club_id: String) -> Array:
	if club_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT p.id, p.club_id, p.role, p.age, p.ovr, p.date_of_birth, "
		+ "COALESCE(d.peak_age, 0) AS peak_age FROM player p "
		+ "LEFT JOIN player_development d ON d.player_id = p.id "
		+ "WHERE p.club_id = ? ORDER BY p.id;", [club_id])


static func player_facts(player_id: String) -> Dictionary:
	if player_id == "":
		return {}
	return PLDatabase.row(
		"SELECT id, club_id, role, ovr, age, date_of_birth, subs, roster, extras "
		+ "FROM player WHERE id = ?;",
		[player_id])
