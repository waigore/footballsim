class_name PLRepository
extends "res://scripts/data/pl_repository_catalogue.gd"


const CANONICAL_ROLES := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST"]

static var _shared: PLRepository = null


static func shared() -> PLRepository:
	if _shared == null:
		_shared = PLRepository.new()
	return _shared


func player(player_id: String) -> Dictionary:
	if not LeagueLedger.bound():
		return super.player(player_id)
	_sync_epoch()
	if _players.has(player_id):
		return _players[player_id]
	var row := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return {}
	var out := _player_row(row)
	out["season"] = save_season_line(player_id)
	out["career"] = save_career_line(player_id)
	out["sim"] = sim_player(player_id)
	_players[player_id] = out
	return out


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
