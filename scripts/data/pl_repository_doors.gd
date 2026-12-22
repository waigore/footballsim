class_name PLRepositoryDoors
extends "res://scripts/data/pl_repository_season.gd"

const BATCH_CHUNK := 500

static var _doors_shared: PLRepositoryDoors = null

var _teams := {}
var _players := {}
var _clubs := {}
var _player_names := {}
var _club_names := {}
var _manager_names := {}
var _club_competitions := {}
var _club_countries := {}
var _competitions := []
var _epoch := -1


static func shared() -> PLRepositoryDoors:
	if _doors_shared == null:
		_doors_shared = PLRepositoryDoors.new()
	return _doors_shared


func _sync_epoch() -> void:
	if _epoch != PLDatabase.db_epoch:
		invalidate()
		_epoch = PLDatabase.db_epoch


func invalidate() -> void:
	_teams.clear()
	_players.clear()
	_clubs.clear()
	_competitions.clear()
	_player_names.clear()
	_club_names.clear()
	_manager_names.clear()
	_club_competitions.clear()
	_club_countries.clear()
	PLDatabase.forget_tables()


func competitions() -> Array:
	_sync_epoch()
	if not _competitions.is_empty():
		return _competitions
	var out: Array = []
	for row in PLDatabase.rows("SELECT * FROM competition ORDER BY rowid;"):
		var rules: Variant = row.get("rules", "{}")
		if rules is String:
			var parsed: Variant = JSON.parse_string(str(rules))
			row["rules"] = parsed if parsed is Dictionary else {}
		out.append(row)
	_competitions = out
	return out


func leagues() -> Array:
	var out: Array = []
	for row in competitions():
		var rules: Dictionary = row.get("rules", {})
		if str(rules.get("kind", "league")) == "league":
			out.append(row)
	return out


func club_ids(competition_id: String = "") -> Array:
	var ids: Array = []
	if competition_id == "":
		for row in leagues():
			ids.append_array(club_ids(str(row["id"])))
		ids.sort()
		return ids
	for row in PLDatabase.rows(
		"SELECT id FROM club WHERE competition_id = ? AND stub = 0 ORDER BY name;", [competition_id]):
		ids.append(str(row["id"]))
	return ids


func player_name(player_id: String) -> String:
	if player_id == "":
		return ""
	_sync_epoch()
	if _player_names.has(player_id):
		return str(_player_names[player_id])
	var found := str(PLDatabase.row(
		"SELECT name FROM player WHERE id = ?;", [player_id]).get("name", ""))
	if found != "":
		_player_names[player_id] = found
	return found


func club_name(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_names.has(club_id):
		return str(_club_names[club_id])
	var found := str(PLDatabase.row(
		"SELECT name FROM club WHERE id = ?;", [club_id]).get("name", ""))
	if found != "":
		_club_names[club_id] = found
	return found


func manager_name(manager_id: String) -> String:
	if manager_id == "":
		return ""
	_sync_epoch()
	if _manager_names.has(manager_id):
		return str(_manager_names[manager_id])
	var found := str(PLDatabase.row(
		"SELECT name FROM manager WHERE manager_id = ?;",
		[manager_id]).get("name", ""))
	if found != "":
		_manager_names[manager_id] = found
	return found


func _cached_competition_of(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_competitions.has(club_id):
		return str(_club_competitions[club_id])
	var row := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var found := str(row.get("competition_id", ""))
	if not row.is_empty():
		_club_competitions[club_id] = found
	return found


func club_country(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_countries.has(club_id):
		return str(_club_countries[club_id])
	var row := PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
	var found := str(row.get("country", ""))
	if not row.is_empty() and found != "":
		_club_countries[club_id] = found
	return found


func club(club_id: String) -> Dictionary:
	_sync_epoch()
	if _clubs.has(club_id):
		return _clubs[club_id]
	var row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])
	if row.is_empty():
		return {}
	var competition_id := str(row.get("competition_id", ""))
	var competition := PLDatabase.row(
		"SELECT name, short_name FROM competition WHERE id = ?;", [competition_id])
	var table := _club_table(club_id, competition_id)
	var seat := _seat(club_id)
	var manager_id := _seat_manager_id(seat)
	var found := manager_name(manager_id) if manager_id != "" else ""
	var out := _club_out(row, competition, table, seat, found)
	_clubs[club_id] = out
	return out


func _club_table(club_id: String, competition_id: String) -> Dictionary:
	if PLCompetitions.season_owns(competition_id):
		return LeagueLedger.club_record(club_id)
	return PLDatabase.row("SELECT * FROM table_row WHERE club_id = ?;", [club_id])


func _seat(club_id: String) -> Dictionary:
	if not _seats_available():
		return {}
	return PLDatabase.row("SELECT * FROM club_seat WHERE club_id = ?;", [club_id])


static func _seats_available() -> bool:
	return PLDatabase.table_exists("club_seat")


static func _seat_manager_id(seat: Dictionary) -> String:
	var manager_id := str(seat.get("manager_id", ""))
	if manager_id == "" and str(seat.get("state", "")) == "vacant":
		manager_id = str(seat.get("caretaker_id", ""))
	return manager_id


static func _json_field(raw: Variant) -> Dictionary:
	if raw is Dictionary:
		return raw
	if raw == null or str(raw) == "":
		return {}
	var parsed: Variant = JSON.parse_string(str(raw))
	return parsed if parsed is Dictionary else {}


func _club_out(row: Dictionary, competition: Dictionary, table: Dictionary,
		seat: Dictionary, found_manager: String) -> Dictionary:
	var competition_id := str(row.get("competition_id", ""))
	var manager_id := _seat_manager_id(seat)
	var seat_manager := str(row["manager"])
	if manager_id != "" and found_manager != "":
		seat_manager = found_manager
	var style := {}
	for key in ["possession", "tempo", "press", "line", "width", "directness", "crossing", "aggression"]:
		style[key] = float(row.get("style_" + key, 0.5))
	return {
		"id": str(row["id"]),
		"competition_id": str(row.get("competition_id", "")),
		"country": str(row.get("country", "")),
		"name": str(row["name"]),
		"short": str(row["short"]),
		"abbr": str(row["abbr"]),
		"nickname": str(row["nickname"]),
		"competition": competition_id,
		"competition_short": str(competition.get("short_name", competition_id)),
		"competition_name": str(competition.get("name", competition_id)),
		"manager": seat_manager,
		"manager_id": manager_id,
		"seat_state": str(seat.get("state", "seated")),
		"caretaker_id": str(seat.get("caretaker_id", "")),
		"stadium": str(row["stadium"]),
		"city": str(row["city"]),
		"capacity": int(row["capacity"]),
		"formation": str(row["formation"]),
		"preferred_formation": str(row.get("preferred_formation", "")),
		"second_formation": str(row.get("second_formation", "")),
		"formation_source": str(row.get("formation_source", "")),
		"formation_note": str(row.get("formation_note", "")),
		"formation_profile": _json_field(row.get("formation_profile")),
		"color": Color(str(row["color"])),
		"color_dark": Color(str(row["color_dark"])),
		"color_light": Color(str(row["color_light"])),
		"shorts": Color(str(row["shorts"])),
		"gk_color": Color(str(row["gk_color"])),
		"text": Color(str(row["text_color"])),
		"style": style,
		"table": table,
		"reserve_of": str(row.get("reserve_of", "")),
	}


func clubs_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	var unique := _unique_ids(ids)
	if unique.is_empty():
		return out
	var competition_heads := {}
	for row in PLDatabase.rows("SELECT id, name, short_name FROM competition;"):
		competition_heads[str(row["id"])] = row
	var clubs := PLDatabase.select_in("SELECT * FROM club WHERE", "id", unique)
	if clubs.is_empty():
		return out
	var seats := {}
	if _seats_available():
		for seat in PLDatabase.select_in("SELECT * FROM club_seat WHERE", "club_id", unique):
			seats[str(seat["club_id"])] = seat
	var manager_ids: Array = []
	var seen_managers := {}
	for row in clubs:
		var seat: Dictionary = seats.get(str(row["id"]), {})
		var mid := _seat_manager_id(seat)
		if mid != "" and not seen_managers.has(mid):
			seen_managers[mid] = true
			manager_ids.append(mid)
	var managers := {}
	if not manager_ids.is_empty():
		for m in PLDatabase.select_in(
				"SELECT manager_id, name FROM manager WHERE", "manager_id", manager_ids):
			var mid := str(m["manager_id"])
			var name := str(m["name"])
			managers[mid] = name
			_manager_names[mid] = name
	var plain_ids: Array = []
	for row in clubs:
		if not PLCompetitions.season_owns(str(row.get("competition_id", ""))):
			plain_ids.append(str(row["id"]))
	var table_rows := {}
	if not plain_ids.is_empty():
		for t in PLDatabase.select_in("SELECT * FROM table_row WHERE", "club_id", plain_ids):
			table_rows[str(t["club_id"])] = t
	for row in clubs:
		var club_id := str(row["id"])
		var competition_id := str(row.get("competition_id", ""))
		var competition: Dictionary = competition_heads.get(competition_id, {})
		var table: Dictionary
		if PLCompetitions.season_owns(competition_id):
			table = LeagueLedger.club_record(club_id)
		else:
			table = table_rows.get(club_id, {})
		var seat: Dictionary = seats.get(club_id, {})
		var mid := _seat_manager_id(seat)
		var found := str(managers.get(mid, ""))
		var shaped := _club_out(row, competition, table, seat, found)
		_clubs[club_id] = shaped
		_club_competitions[club_id] = competition_id
		if str(row.get("country", "")) != "":
			_club_countries[club_id] = str(row["country"])
		out[club_id] = shaped
	return out


func club_names_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, name FROM club WHERE", "id", _unique_ids(ids)):
		var id := str(row["id"])
		var name := str(row["name"])
		_club_names[id] = name
		out[id] = name
	return out


func club_countries_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, country FROM club WHERE", "id", _unique_ids(ids)):
		var id := str(row["id"])
		var country := str(row.get("country", ""))
		if country != "":
			_club_countries[id] = country
		out[id] = country
	return out


func player_names_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, name FROM player WHERE", "id", _unique_ids(ids)):
		var id := str(row["id"])
		var name := str(row["name"])
		_player_names[id] = name
		out[id] = name
	return out


func manager_names_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT manager_id, name FROM manager WHERE", "manager_id", _unique_ids(ids)):
		var id := str(row["manager_id"])
		var name := str(row["name"])
		_manager_names[id] = name
		out[id] = name
	return out


func competitions_of_clubs(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT id, competition_id FROM club WHERE", "id", _unique_ids(ids)):
		var id := str(row["id"])
		var competition_id := str(row.get("competition_id", ""))
		_club_competitions[id] = competition_id
		out[id] = competition_id
	return out


static func _unique_ids(ids: Array) -> Array:
	var unique: Array = []
	var seen := {}
	for raw in ids:
		var id := str(raw)
		if id == "" or seen.has(id):
			continue
		seen[id] = true
		unique.append(id)
	return unique
