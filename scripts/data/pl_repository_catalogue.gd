class_name PLRepositoryCatalogue
extends "res://scripts/data/pl_repository_players.gd"

static var _catalogue_shared: PLRepositoryCatalogue = null


static func shared() -> PLRepositoryCatalogue:
	if _catalogue_shared == null:
		_catalogue_shared = PLRepositoryCatalogue.new()
	return _catalogue_shared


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


func competition(competition_id: String) -> Dictionary:
	for row in competitions():
		if str(row.get("id", "")) == competition_id:
			return row
	return {}


func leagues() -> Array:
	var out: Array = []
	for row in competitions():
		var rules: Dictionary = row.get("rules", {})
		if str(rules.get("kind", "league")) == "league":
			out.append(row)
	return out


func cups() -> Array:
	var out: Array = []
	for row in competitions():
		var rules: Dictionary = row.get("rules", {})
		var kind := str(rules.get("kind", "league"))
		if kind == "cup" or kind == "supercup":
			out.append(row)
	return out


func continentals() -> Array:
	var out: Array = []
	for row in competitions():
		var rules: Dictionary = row.get("rules", {})
		if str(rules.get("kind", "league")) == "continental":
			out.append(row)
	return out


func competition_kind(competition_id: String) -> String:
	var rules: Dictionary = competition(competition_id).get("rules", {})
	return str(rules.get("kind", "league"))


func competition_name(competition_id: String) -> String:
	var row := competition(competition_id)
	return str(row.get("short_name", row.get("name", competition_id)))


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
