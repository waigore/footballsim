class_name PLRepository
extends "res://scripts/data/pl_repository_catalogue.gd"


const CANONICAL_ROLES := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST"]

static var _shared: PLRepository = null


static func shared() -> PLRepository:
	if _shared == null:
		_shared = PLRepository.new()
	return _shared


func meta() -> Dictionary:
	var out := {}
	if LeagueLedger.bound():
		for row in PLDatabase.rows(
				"SELECT key, value FROM save_meta WHERE key IN "
				+ "('season_label', 'current_date', 'season_index', 'name', 'seed', 'created_at');"):
			out[str(row["key"])] = str(row["value"])
		return out
	for row in PLDatabase.rows("SELECT key, value FROM metadata;"):
		out[str(row["key"])] = str(row["value"])
	return out


static func competition_of(club_id: String) -> String:
	return shared()._cached_competition_of(club_id)


func forget_club(club_id: String, player_ids: Array = []) -> void:
	if club_id == "":
		return
	_teams.erase(club_id)
	_clubs.erase(club_id)
	_club_rows.erase(club_id)
	_club_competitions.erase(club_id)
	for raw in player_ids:
		_players.erase(str(raw))
