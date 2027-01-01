class_name PLRepositoryClubs
extends "res://scripts/data/pl_repository_names.gd"

static var _clubs_shared: PLRepositoryClubs = null

var _clubs := {}
var _club_rows := {}


static func shared() -> PLRepositoryClubs:
	if _clubs_shared == null:
		_clubs_shared = PLRepositoryClubs.new()
	return _clubs_shared


func invalidate() -> void:
	super.invalidate()
	_clubs.clear()
	_club_rows.clear()


func _cached_club_row(club_id: String) -> Dictionary:
	if club_id == "" or not _club_rows.has(club_id):
		return {}
	return _club_rows[club_id]


func club_row(club_id: String) -> Dictionary:
	if club_id == "":
		return {}
	_sync_epoch()
	if _club_rows.has(club_id):
		return _club_rows[club_id]
	var row := PLDatabase.row("SELECT * FROM club WHERE id = ?;", [club_id])
	if not row.is_empty():
		_club_rows[club_id] = row
	return row


func club_rows_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	for row in PLDatabase.select_in(
			"SELECT * FROM club WHERE", "id", _unique_ids(ids)):
		var found_id := str(row.get("id", ""))
		if found_id == "":
			continue
		_club_rows[found_id] = row
		out[found_id] = row
	return out


func club(club_id: String) -> Dictionary:
	_sync_epoch()
	if _clubs.has(club_id):
		return _clubs[club_id]
	var row := club_row(club_id)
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
	if LeagueLedger.bound():
		if PLCompetitions.season_owns(competition_id):
			return LeagueLedger.club_record(club_id)
		return {}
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


static func _away_kits(raw: Variant) -> Array:
	var out: Array = []
	var parsed: Variant = JSON.parse_string(str(raw)) if raw != null and str(raw) != "" else []
	if not parsed is Array:
		return out
	for item in (parsed as Array):
		if out.size() >= 3:
			break
		if not item is Dictionary:
			continue
		var shirt := str((item as Dictionary).get("shirt", ""))
		var shorts := str((item as Dictionary).get("shorts", ""))
		if not Color.html_is_valid(shirt) or not Color.html_is_valid(shorts):
			continue
		var pattern := str((item as Dictionary).get("pattern", "solid"))
		if not CustomClubSchema.PATTERNS.has(pattern):
			pattern = "solid"
		out.append({"shirt": Color(shirt), "shorts": Color(shorts), "pattern": pattern})
	return out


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
		"away_kits": _away_kits(row.get("away_kits", "[]")),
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
	if not LeagueLedger.bound():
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
		if LeagueLedger.bound():
			table = LeagueLedger.club_record(club_id) if PLCompetitions.season_owns(competition_id) else {}
		elif PLCompetitions.season_owns(competition_id):
			table = LeagueLedger.club_record(club_id)
		else:
			table = table_rows.get(club_id, {})
		var seat: Dictionary = seats.get(club_id, {})
		var mid := _seat_manager_id(seat)
		var found := str(managers.get(mid, ""))
		var shaped := _club_out(row, competition, table, seat, found)
		_clubs[club_id] = shaped
		_club_rows[club_id] = row
		_club_competitions[club_id] = competition_id
		_club_reserve_of[club_id] = str(row.get("reserve_of", ""))
		_club_names[club_id] = str(row["name"])
		_club_abbrs[club_id] = str(row.get("abbr", ""))
		if str(row.get("country", "")) != "":
			_club_countries[club_id] = str(row["country"])
		out[club_id] = shaped
	return out
