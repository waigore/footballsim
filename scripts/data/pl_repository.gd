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
	for row in PLDatabase.rows("SELECT key, value FROM metadata;"):
		out[str(row["key"])] = str(row["value"])
	return out


static func competition_of(club_id: String) -> String:
	return shared()._cached_competition_of(club_id)
