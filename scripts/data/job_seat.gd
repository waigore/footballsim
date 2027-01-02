class_name JobSeat
extends RefCounted


const SEATED := "seated"
const VACANT := "vacant"
const SEARCHING := "searching"
const CLOSED := "closed"


static func available() -> bool:
	return PLDatabase.table_exists("club_seat")


static func row(club_id: String) -> Dictionary:
	if club_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM club_seat WHERE club_id = ?;", [club_id])


static func seeded(club_id: String) -> bool:
	return not row(club_id).is_empty()


static func current_id(club_id: String) -> String:
	var seat := row(club_id)
	if seat.is_empty():
		return ""
	if str(seat.get("state", "")) == SEATED:
		return str(seat.get("manager_id", ""))
	return str(seat.get("caretaker_id", ""))


static func current(club_id: String) -> Dictionary:
	return JobPeople.manager(current_id(club_id))


static func club_of(manager_id: String) -> String:
	if manager_id == "" or not available():
		return ""
	var row := PLDatabase.row(
		"SELECT club_id FROM club_seat WHERE manager_id = ? OR caretaker_id = ? "
		+ "ORDER BY state DESC LIMIT 1;", [manager_id, manager_id])
	return str(row.get("club_id", ""))


static func is_vacant(club_id: String) -> bool:
	var seat := row(club_id)
	return not seat.is_empty() and str(seat.get("state", "")) == VACANT


static func board_patience(club_id: String) -> float:
	var seat := row(club_id)
	return float(seat.get("board_patience", 0.5))


static func desperation(club_id: String) -> int:
	return int(row(club_id).get("desperation", 0))


static func insert_seat(club_id: String, manager_id: String, date: String,
		patience: float) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO club_seat (club_id, state, manager_id, appointed_on, "
		+ "board_patience) VALUES (?, ?, ?, ?, ?);",
		[club_id, SEATED, manager_id, date, patience])


static func set_seated(club_id: String, manager_id: String, date: String) -> void:
	PLDatabase.execute(
		"UPDATE club_seat SET state = ?, manager_id = ?, caretaker_id = '', "
		+ "vacant_since = '', appointed_on = ?, desperation = 0 WHERE club_id = ?;",
		[SEATED, manager_id, date, club_id])


static func set_vacant(club_id: String, caretaker_id: String, date: String) -> void:
	PLDatabase.execute(
		"UPDATE club_seat SET state = ?, manager_id = '', caretaker_id = ?, "
		+ "vacant_since = ?, appointed_on = ?, desperation = 0 WHERE club_id = ?;",
		[VACANT, caretaker_id, date, date, club_id])


static func clear_caretaker(club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE club_seat SET caretaker_id = '' WHERE club_id = ?;", [club_id])


static func mark_desperation(club_id: String, days: int, date: String) -> void:
	PLDatabase.execute(
		"UPDATE club_seat SET desperation = desperation + ?, vacant_since = "
		+ "CASE WHEN vacant_since = '' THEN ? ELSE vacant_since END WHERE club_id = ?;",
		[maxi(days, 1), date, club_id])


static func begin_search(club_id: String, date: String) -> void:
	PLDatabase.execute(
		"INSERT OR REPLACE INTO job_search (club_id, started_on, desperation, state, updated_on) "
		+ "VALUES (?, ?, ?, ?, ?);",
		[club_id, date, desperation(club_id), SEARCHING, date])


static func close_search(club_id: String) -> void:
	PLDatabase.execute(
		"UPDATE job_search SET state = ?, updated_on = ? WHERE club_id = ?;",
		[CLOSED, date_now(), club_id])
	PLDatabase.execute("DELETE FROM job_shortlist WHERE club_id = ?;", [club_id])


static func search_row(club_id: String) -> Dictionary:
	if club_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM job_search WHERE club_id = ?;", [club_id])


static func all_vacant() -> Array:
	if not available():
		return []
	var scope := ""
	if PLDatabase.table_exists("save_competition"):
		scope = (" JOIN save_competition s ON s.competition_id = c.competition_id "
			+ "AND s.active = 1 AND s.detail = 'full'")
	return PLDatabase.rows(
		"SELECT s.*, c.name AS club_name, c.competition_id, c.country, c.color "
		+ "FROM club_seat s JOIN club c ON c.id = s.club_id" + scope
		+ " WHERE s.state = 'vacant' ORDER BY s.vacant_since, s.club_id;")


static func date_now() -> String:
	if LeagueSave.current == null:
		return ""
	return LeagueSave.current.current_date()
