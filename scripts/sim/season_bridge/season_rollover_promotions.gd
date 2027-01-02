class_name SeasonRolloverPromotions
extends RefCounted


static func map_clubs(save: LeagueSave, competitions: Array) -> Dictionary:
	var out := {}
	if save == null or competitions.is_empty():
		return out
	var marks := ConstraintCommon.marks(competitions.size())
	var binds: Array = []
	for cid in competitions:
		binds.append(str(cid))
	for row in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 "
			+ "AND competition_id IN (" + marks + ") ORDER BY id;", binds):
		out[str(row["id"])] = str(row.get("competition_id", ""))
	return out


static func bootstrap(save: LeagueSave, before: Dictionary, start: String,
		index: int) -> Array:
	MarketRegistrationBoot.migrate_moves(save, before, index)
	return SimulationDetailBootstrap.bootstrap_promoted(save, before, start, index)
