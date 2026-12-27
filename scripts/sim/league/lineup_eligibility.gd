class_name LineupEligibility
extends RefCounted


const TURKEY_CUP := "TK"


static func ineligible(club_id: String, competition_id: String = "",
		stage: String = "") -> Dictionary:
	var out := {}
	for player_id in SquadList.ineligible_ids(club_id, competition_id):
		out[str(player_id)] = true
	for id in MarketRegistration.ineligible_ids(club_id, competition_id, stage):
		out[str(id)] = true
	_apply_turkey_cup(out, club_id, competition_id, stage)
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.academy() + ";",
			[club_id]):
		out[str(row.get("id", ""))] = true
	return out


static func _apply_turkey_cup(out: Dictionary, club_id: String, competition_id: String,
		stage: String) -> void:
	if competition_id != TURKEY_CUP or club_id == "":
		return
	if MarketEligibility.association_of_club({
			"competition_id": PLRepository.competition_of(club_id),
			"country": PLRepository.shared().club_country(club_id),
		}) != MarketTurkey.ASSOCIATION:
		return
	var tier := PLRepository.competition_of(club_id)
	if tier != "TSL" and tier != "TL1":
		return
	if _season_index() != 0:
		for id in MarketRegistration.ineligible_ids(club_id, tier, stage):
			out[str(id)] = true
		return
	for row in MarketRegistration.rows_of(club_id, tier):
		var id := str(row.get("player_id", ""))
		if id == "" or str(row.get("state", "")) == MarketRegistration.REGISTERED:
			continue
		if _season_one_cup_exempt(row):
			continue
		out[id] = true


static func _season_one_cup_exempt(row: Dictionary) -> bool:
	var state := str(row.get("state", ""))
	if state == MarketRegistration.UNLISTED:
		return true
	if state != MarketRegistration.INELIGIBLE:
		return false
	var reason := str(row.get("reason", ""))
	return reason == "foreign_cap" or reason == "senior_foreign_cap"


static func _season_index() -> int:
	return LeagueSave.current.season_index() if LeagueSave.current != null else 0
