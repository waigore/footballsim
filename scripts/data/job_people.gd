class_name JobPeople
extends RefCounted


const COLUMNS := [
	"name", "association", "date_of_birth", "reputation", "status", "reactive",
	"stubborn", "risk", "patience", "sub_style", "levers", "mentality", "formation",
	"preferred_formation", "second_formation", "formation_source", "trait", "generated",
	"updated_on",
]


static func available() -> bool:
	return PLDatabase.table_exists("manager")


static func normalise_name(value: String) -> String:
	return value.strip_edges().to_lower()


static func clashes(name: String, names: Array) -> bool:
	var key := normalise_name(name)
	if key == "":
		return false
	for raw in names:
		if normalise_name(str(raw)) == key:
			return true
	return false


static func player_names(club_id: String) -> Array:
	var out: Array = []
	if club_id == "" or not PLDatabase.table_exists("player"):
		return out
	var seen := {}
	for row in PLDatabase.rows("SELECT name FROM player WHERE club_id = ?;", [club_id]):
		var key := normalise_name(str(row.get("name", "")))
		if seen.has(key):
			continue
		seen[key] = true
		out.append(key)
	if PLDatabase.table_exists("player_loan"):
		for row in PLDatabase.rows(
				"SELECT p.name FROM player_loan l JOIN player p ON p.id = l.player_id "
				+ "WHERE l.parent_club_id = ? AND l.status = 'active';", [club_id]):
			var key := normalise_name(str(row.get("name", "")))
			if seen.has(key):
				continue
			seen[key] = true
			out.append(key)
	return out


static func club_names(club_id: String, generated_only: bool = false) -> Array:
	var out: Array = []
	if club_id == "" or not JobSeat.available():
		return out
	var seat := JobSeat.row(club_id)
	if seat.is_empty():
		return out
	for column in ["manager_id", "caretaker_id"]:
		var manager_id := str(seat.get(column, ""))
		if manager_id == "":
			continue
		var manager := manager(manager_id)
		if manager.is_empty():
			continue
		if generated_only and int(manager.get("generated", 0)) != 1:
			continue
		var key := normalise_name(str(manager.get("name", "")))
		if key != "" and not out.has(key):
			out.append(key)
	return out


static func manager(manager_id: String) -> Dictionary:
	if manager_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM manager WHERE manager_id = ?;", [manager_id])


static func all_managers() -> Array:
	if not available():
		return []
	return PLDatabase.rows("SELECT * FROM manager ORDER BY name, manager_id;")


static func unemployed(limit: int = 20) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT * FROM manager WHERE status = 'unemployed' "
		+ "ORDER BY reputation DESC, name LIMIT ?;", [maxi(limit, 1)])


static func count_unemployed() -> int:
	if not available():
		return 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM manager WHERE status = 'unemployed';").get("n", 0))


static func insert(m: Dictionary) -> bool:
	if not available() or str(m.get("manager_id", "")) == "":
		return false
	return PLDatabase.execute(
		"INSERT OR REPLACE INTO manager (manager_id, name, association, date_of_birth, "
		+ "reputation, status, reactive, stubborn, risk, patience, sub_style, levers, "
		+ "mentality, formation, preferred_formation, second_formation, formation_source, "
		+ "trait, generated, updated_on) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, "
		+ "?, ?, ?, ?, ?);",
		[
			str(m.get("manager_id", "")), str(m.get("name", "")),
			str(m.get("association", "")), str(m.get("date_of_birth", "")),
			int(m.get("reputation", 50)), str(m.get("status", "unemployed")),
			float(m.get("reactive", 0.5)), float(m.get("stubborn", 0.5)),
			float(m.get("risk", 0.5)), float(m.get("patience", 0.52)),
			float(m.get("sub_style", 0.5)), JSON.stringify(m.get("levers", [])),
			str(m.get("mentality", "balanced")), str(m.get("formation", "4-2-3-1")),
			str(m.get("preferred_formation", "")), str(m.get("second_formation", "")),
			str(m.get("formation_source", "")), str(m.get("trait", "")),
			int(m.get("generated", 0)), str(m.get("updated_on", "")),
		])


static func update(manager_id: String, fields: Dictionary) -> bool:
	if manager_id == "" or not available():
		return false
	var sets: Array = []
	var binds: Array = []
	for key in fields:
		if not COLUMNS.has(str(key)):
			continue
		sets.append("%s = ?" % str(key))
		binds.append(fields[key])
	if sets.is_empty():
		return false
	binds.append(manager_id)
	return PLDatabase.execute(
		"UPDATE manager SET " + ", ".join(sets) + " WHERE manager_id = ?;", binds)


static func set_status(manager_id: String, status: String, date: String = "") -> bool:
	return update(manager_id, {"status": status, "updated_on": date})


static func career(manager_id: String) -> Dictionary:
	if manager_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM manager_career WHERE manager_id = ?;", [manager_id])


static func spells(manager_id: String) -> Array:
	if manager_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT s.*, c.name AS club_name, c.competition_id FROM manager_spell s "
		+ "LEFT JOIN club c ON c.id = s.club_id WHERE s.manager_id = ? "
		+ "ORDER BY s.started_on DESC, s.id DESC;", [manager_id])


static func ensure_career(manager_id: String, date: String) -> void:
	if manager_id == "" or not available():
		return
	PLDatabase.execute(
		"INSERT OR IGNORE INTO manager_career (manager_id, updated_on) VALUES (?, ?);",
		[manager_id, date])


static func open_spell(manager_id: String, club_id: String, role: String, date: String) -> void:
	if manager_id == "" or club_id == "":
		return
	var live := live_spell(manager_id)
	if not live.is_empty():
		return
	PLDatabase.execute(
		"INSERT OR IGNORE INTO manager_spell (manager_id, club_id, role, started_on) "
		+ "VALUES (?, ?, ?, ?);", [manager_id, club_id, role, date])


static func close_spell(manager_id: String, club_id: String, date: String,
		reason: String) -> void:
	if manager_id == "" or club_id == "":
		return
	PLDatabase.execute(
		"UPDATE manager_spell SET ended_on = ?, exit_reason = ? "
		+ "WHERE manager_id = ? AND club_id = ? AND ended_on = '';",
		[date, reason, manager_id, club_id])


static func live_spell(manager_id: String) -> Dictionary:
	if manager_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM manager_spell WHERE manager_id = ? AND ended_on = '' "
		+ "ORDER BY id DESC LIMIT 1;", [manager_id])


static func bump_spell(manager_id: String, club_id: String, result: String, gf: int, ga: int,
		points: int) -> void:
	if manager_id == "" or club_id == "":
		return
	var won := 1 if result == "W" else 0
	var drawn := 1 if result == "D" else 0
	var lost := 1 if result == "L" else 0
	PLDatabase.execute(
		"UPDATE manager_spell SET games = games + 1, won = won + ?, drawn = drawn + ?, "
		+ "lost = lost + ?, gf = gf + ?, ga = ga + ?, points = points + ? "
		+ "WHERE manager_id = ? AND club_id = ? AND ended_on = '';",
		[won, drawn, lost, gf, ga, points, manager_id, club_id])


static func bump_career(manager_id: String, result: String, gf: int, ga: int, points: int,
		first_in_season: bool, date: String) -> void:
	if manager_id == "" or not available():
		return
	var won := 1 if result == "W" else 0
	var drawn := 1 if result == "D" else 0
	var lost := 1 if result == "L" else 0
	var season := 1 if first_in_season else 0
	PLDatabase.execute(
		"INSERT INTO manager_career (manager_id, seasons, games, won, drawn, lost, gf, ga, "
		+ "points, updated_on) VALUES (?, ?, 1, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(manager_id) DO UPDATE SET seasons = seasons + excluded.seasons, "
		+ "games = games + 1, won = won + excluded.won, drawn = drawn + excluded.drawn, "
		+ "lost = lost + excluded.lost, gf = gf + excluded.gf, ga = ga + excluded.ga, "
		+ "points = points + excluded.points, updated_on = excluded.updated_on;",
		[manager_id, season, won, drawn, lost, gf, ga, points, date])


static func add_contract(manager_id: String, club_id: String, role: String, wage: int,
		started_on: String, expires_on: String) -> void:
	if manager_id == "" or club_id == "":
		return
	PLDatabase.execute(
		"INSERT OR REPLACE INTO manager_contract (manager_id, club_id, role, wage, started_on, "
		+ "expires_on, status) VALUES (?, ?, ?, ?, ?, ?, 'active');",
		[manager_id, club_id, role, wage, started_on, expires_on])


static func end_contracts(manager_id: String, date: String) -> void:
	if manager_id == "":
		return
	PLDatabase.execute(
		"UPDATE manager_contract SET status = 'ended', expires_on = ? "
		+ "WHERE manager_id = ? AND status = 'active';", [date, manager_id])


static func active_contracts(manager_id: String) -> Array:
	if manager_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT * FROM manager_contract WHERE manager_id = ? AND status = 'active' "
		+ "ORDER BY id DESC;", [manager_id])


static func age_on(date_of_birth: String, date: String) -> int:
	if date_of_birth.length() < 10 or date.length() < 10:
		return 0
	var born := int(date_of_birth.substr(0, 4))
	var born_month := int(date_of_birth.substr(5, 2))
	var born_day := int(date_of_birth.substr(8, 2))
	var year := int(date.substr(0, 4))
	var month := int(date.substr(5, 2))
	var day := int(date.substr(8, 2))
	var age := year - born
	if month < born_month or (month == born_month and day < born_day):
		age -= 1
	return age


static func levers(row: Dictionary) -> Array:
	var raw: Variant = row.get("levers", "[]")
	if raw is Array:
		return (raw as Array).duplicate()
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed is Array else []
