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
	var promoted: Array = []
	if save == null or before.is_empty() or not save.ensure_open():
		return promoted
	var ids: Array = []
	for raw in before.keys():
		ids.append(str(raw))
	for row in PLDatabase.select_in("SELECT * FROM club WHERE stub = 0 AND", "id", ids,
			" ORDER BY id;"):
		var club: Dictionary = row
		var club_id := str(club.get("id", ""))
		var old_comp := str(before.get(club_id, ""))
		var new_comp := str(club.get("competition_id", ""))
		if new_comp == "" or new_comp == old_comp:
			continue
		if not save.is_fast(old_comp) or not save.is_full(new_comp):
			continue
		promoted.append(club_id)
		_bootstrap_club(save, club, start, index)
	return promoted


static func _bootstrap_club(save: LeagueSave, club: Dictionary, start: String,
		index: int) -> void:
	var club_id := str(club.get("id", ""))
	var competition_id := str(club.get("competition_id", ""))
	MarketFinance.ensure_club(save, club, index)
	MarketRegistrationBoot.declare(club_id, competition_id, index)
	MarketLists.submit(club_id, competition_id, start)
	LineupSelection.apply(club_id, competition_id)
	DevelopmentBootstrap.ensure(save)
	JobBootstrap.ensure(save)
	MarketAustralia.comply([competition_id], start)
