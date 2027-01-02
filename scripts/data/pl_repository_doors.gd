class_name PLRepositoryDoors
extends "res://scripts/data/pl_repository_clubs.gd"

static var _doors_shared: PLRepositoryDoors = null

var _teams := {}
var _players := {}
var _competitions := []
var _competition_by := {}
var _cups_cache := []
var _continentals_cache := []


static func shared() -> PLRepositoryDoors:
	if _doors_shared == null:
		_doors_shared = PLRepositoryDoors.new()
	return _doors_shared


func invalidate() -> void:
	super.invalidate()
	_teams.clear()
	_players.clear()
	_competitions.clear()
	_competition_by.clear()
	_cups_cache.clear()
	_continentals_cache.clear()
	PLDatabase.forget_tables()


func competitions() -> Array:
	_sync_epoch()
	if not _competitions.is_empty():
		return _competitions
	var out: Array = []
	_competition_by.clear()
	_cups_cache.clear()
	_continentals_cache.clear()
	for row in PLDatabase.rows("SELECT * FROM competition ORDER BY rowid;"):
		var rules: Variant = row.get("rules", "{}")
		if rules is String:
			var parsed: Variant = JSON.parse_string(str(rules))
			row["rules"] = parsed if parsed is Dictionary else {}
		out.append(row)
		var cid := str(row.get("id", ""))
		if cid != "":
			_competition_by[cid] = row
		var kind := str((row["rules"] as Dictionary).get("kind", "league"))
		if kind == "cup" or kind == "supercup":
			_cups_cache.append(row)
		elif kind == "continental":
			_continentals_cache.append(row)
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


func _cached_competition_of(club_id: String) -> String:
	if club_id == "":
		return ""
	_sync_epoch()
	if _club_competitions.has(club_id):
		return str(_club_competitions[club_id])
	var row := club_row(club_id)
	var found := str(row.get("competition_id", ""))
	if not row.is_empty():
		_club_competitions[club_id] = found
	return found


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
