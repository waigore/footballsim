class_name PLRepositoryNames
extends "res://scripts/data/pl_repository_season.gd"

static var _names_shared: PLRepositoryNames = null

var _player_names := {}
var _player_full_names := {}
var _club_names := {}
var _club_abbrs := {}
var _club_shorts := {}
var _manager_names := {}
var _club_competitions := {}
var _club_countries := {}
var _club_reserve_of := {}
var _club_stubs := {}
var _epoch := -1


static func shared() -> PLRepositoryNames:
	if _names_shared == null:
		_names_shared = PLRepositoryNames.new()
	return _names_shared


func _sync_epoch() -> void:
	if _epoch != PLDatabase.db_epoch:
		invalidate()
		_epoch = PLDatabase.db_epoch


func invalidate() -> void:
	_player_names.clear()
	_player_full_names.clear()
	_club_names.clear()
	_club_abbrs.clear()
	_club_shorts.clear()
	_manager_names.clear()
	_club_competitions.clear()
	_club_countries.clear()
	_club_reserve_of.clear()
	_club_stubs.clear()


func _cached_club_row(_club_id: String) -> Dictionary:
	return {}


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


func player_full_name(player_id: String) -> String:
	if player_id == "":
		return ""
	_sync_epoch()
	if _player_full_names.has(player_id):
		return str(_player_full_names[player_id])
	var found := ""
	if LeagueSaveSchema.columns("player").has("full_name"):
		found = _resolved_full_name(PLDatabase.row(
			"SELECT name, full_name FROM player WHERE id = ?;", [player_id]))
	else:
		found = str(PLDatabase.row(
			"SELECT name FROM player WHERE id = ?;", [player_id]).get("name", ""))
	if found != "":
		_player_full_names[player_id] = found
	return found


func club_name(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_names.has(club_id):
		return str(_club_names[club_id])
	var cached := _cached_club_row(club_id)
	if not cached.is_empty():
		var warm := str(cached.get("name", ""))
		if warm != "":
			_club_names[club_id] = warm
		return warm
	var found := str(PLDatabase.row(
		"SELECT name FROM club WHERE id = ?;", [club_id]).get("name", ""))
	if found != "":
		_club_names[club_id] = found
	return found


func club_abbr(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_abbrs.has(club_id):
		return str(_club_abbrs[club_id])
	var cached := _cached_club_row(club_id)
	if not cached.is_empty():
		var warm := str(cached.get("abbr", ""))
		if warm != "":
			_club_abbrs[club_id] = warm
		return warm
	var found := str(PLDatabase.row(
		"SELECT abbr FROM club WHERE id = ?;", [club_id]).get("abbr", ""))
	if found != "":
		_club_abbrs[club_id] = found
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


func club_country(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_countries.has(club_id):
		return str(_club_countries[club_id])
	var cached := _cached_club_row(club_id)
	if not cached.is_empty():
		var warm := str(cached.get("country", ""))
		if warm != "":
			_club_countries[club_id] = warm
		return warm
	var row := PLDatabase.row("SELECT country FROM club WHERE id = ?;", [club_id])
	var found := str(row.get("country", ""))
	if not row.is_empty() and found != "":
		_club_countries[club_id] = found
	return found


func club_short(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_shorts.has(club_id):
		return str(_club_shorts[club_id])
	var cached := _cached_club_row(club_id)
	if not cached.is_empty():
		var warm := str(cached.get("short", ""))
		if warm != "":
			_club_shorts[club_id] = warm
		return warm
	var found := str(PLDatabase.row(
		"SELECT short FROM club WHERE id = ?;", [club_id]).get("short", ""))
	if found != "":
		_club_shorts[club_id] = found
	return found


func club_reserve_of(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_reserve_of.has(club_id):
		return str(_club_reserve_of[club_id])
	var row := PLDatabase.row("SELECT reserve_of FROM club WHERE id = ?;", [club_id])
	var found := str(row.get("reserve_of", ""))
	if not row.is_empty():
		_club_reserve_of[club_id] = found
	return found


func club_stub(club_id: String) -> bool:
	if club_id == "":
		return false
	_sync_epoch()
	if _club_stubs.has(club_id):
		return bool(_club_stubs[club_id])
	var cached := _cached_club_row(club_id)
	if not cached.is_empty():
		var warm := int(cached.get("stub", 0)) == 1
		_club_stubs[club_id] = warm
		return warm
	var row := PLDatabase.row("SELECT stub FROM club WHERE id = ?;", [club_id])
	if row.is_empty():
		return false
	var found := int(row.get("stub", 0)) == 1
	_club_stubs[club_id] = found
	return found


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


func player_full_names_by_ids(ids: Array) -> Dictionary:
	_sync_epoch()
	var out := {}
	var columns := "id, name, full_name" if LeagueSaveSchema.columns("player").has("full_name") \
		else "id, name"
	for row in PLDatabase.select_in(
			"SELECT %s FROM player WHERE" % columns, "id", _unique_ids(ids)):
		var id := str(row["id"])
		var full := _resolved_full_name(row)
		_player_full_names[id] = full
		out[id] = full
	return out


static func _resolved_full_name(row: Dictionary) -> String:
	var name := str(row.get("name", ""))
	var full := str(row.get("full_name", "")).strip_edges()
	return full if full != "" else name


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
