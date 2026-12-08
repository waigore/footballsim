class_name LineupEligibility
extends RefCounted


static func ineligible(club_id: String, competition_id: String = "",
		stage: String = "") -> Dictionary:
	var out := {}
	for player_id in SquadList.ineligible_ids(club_id, competition_id):
		out[str(player_id)] = true
	for id in MarketRegistration.ineligible_ids(club_id, competition_id, stage):
		out[str(id)] = true
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ?" + PlayerRoster.academy() + ";",
			[club_id]):
		out[str(row.get("id", ""))] = true
	return out
