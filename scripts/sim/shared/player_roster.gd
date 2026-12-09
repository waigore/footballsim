class_name PlayerRoster
extends RefCounted


const SENIOR := "senior"
const ACADEMY := "academy"

static var _key := ""
static var _has := false


static func available() -> bool:
	var key := PLDatabase.current_path()
	if key == "":
		return false
	if key == _key:
		return _has
	_key = key
	_has = false
	for row in PLDatabase.rows("PRAGMA table_info(player);"):
		if str(row.get("name", "")) == "roster":
			_has = true
			break
	return _has


static func forget() -> void:
	_key = ""
	_has = false


static func senior() -> String:
	return " AND roster = 'senior'" if available() else ""


static func academy() -> String:
	return " AND roster = 'academy'" if available() else " AND 0"


static func is_academy(player_id: String) -> bool:
	if player_id == "" or not available():
		return false
	return str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;", [player_id])
		.get("roster", SENIOR)) == ACADEMY


static func of(player_id: String) -> String:
	if player_id == "" or not available():
		return SENIOR
	return str(PLDatabase.row("SELECT roster FROM player WHERE id = ?;", [player_id])
		.get("roster", SENIOR))
