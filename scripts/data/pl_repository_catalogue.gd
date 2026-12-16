class_name PLRepositoryCatalogue
extends "res://scripts/data/pl_repository_players.gd"

static var _catalogue_shared: PLRepositoryCatalogue = null


static func shared() -> PLRepositoryCatalogue:
	if _catalogue_shared == null:
		_catalogue_shared = PLRepositoryCatalogue.new()
	return _catalogue_shared


func competition(competition_id: String) -> Dictionary:
	for row in competitions():
		if str(row.get("id", "")) == competition_id:
			return row
	return {}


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
