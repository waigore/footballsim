class_name PLRepositoryCatalogue
extends "res://scripts/data/pl_repository_players.gd"

static var _catalogue_shared: PLRepositoryCatalogue = null


static func shared() -> PLRepositoryCatalogue:
	if _catalogue_shared == null:
		_catalogue_shared = PLRepositoryCatalogue.new()
	return _catalogue_shared


func competition(competition_id: String) -> Dictionary:
	_sync_epoch()
	if _competitions.is_empty():
		competitions()
	return _competition_by.get(competition_id, {})


func cups() -> Array:
	_sync_epoch()
	if _competitions.is_empty():
		competitions()
	return _cups_cache.duplicate()


func continentals() -> Array:
	_sync_epoch()
	if _competitions.is_empty():
		competitions()
	return _continentals_cache.duplicate()


func competition_kind(competition_id: String) -> String:
	var rules: Dictionary = competition(competition_id).get("rules", {})
	return str(rules.get("kind", "league"))


func competition_name(competition_id: String) -> String:
	var row := competition(competition_id)
	return str(row.get("short_name", row.get("name", competition_id)))
