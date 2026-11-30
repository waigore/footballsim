class_name SquadListEligibility
extends RefCounted


static func trained(player_id: String, club_id: String) -> bool:
	var player := PLDatabase.row("SELECT nationality FROM player WHERE id = ?;", [player_id])
	if player.is_empty():
		return false
	return MarketEligibility.is_association_trained(str(player.get("nationality", "")),
		SquadList.association(club_id))


static func exempt(player_id: String, competition_id: String = "") -> bool:
	if not SquadList.u21_free():
		return false
	if competition_id != "":
		return MarketLists.exempt(player_id, competition_id)
	for cid in SquadList.UEFA_IDS:
		if MarketLists.exempt(player_id, str(cid)):
			return true
	return false


static func slots_used(club_id: String, competition_id: String,
		exclude_player: String = "") -> int:
	var count := 0
	for row in SquadList.rows(club_id, competition_id):
		var state := str(row.get("state", ""))
		if state == SquadList.CLOSED or state == SquadList.UNLISTED:
			continue
		if str(row.get("player_id", "")) == exclude_player:
			continue
		if exempt(str(row["player_id"]), competition_id):
			continue
		count += 1
	return count


static func trained_count(club_id: String, competition_id: String) -> int:
	var count := 0
	for row in SquadList.rows(club_id, competition_id):
		var state := str(row.get("state", ""))
		if state == SquadList.CLOSED or state == SquadList.UNLISTED:
			continue
		if trained(str(row["player_id"]), club_id):
			count += 1
	return count


static func verdict(club_id: String, competition_id: String, player_id: String) -> Dictionary:
	if not SquadList.is_uefa(competition_id) or club_id == "" or player_id == "":
		return pass_with("")
	if exempt(player_id, competition_id):
		return pass_with("u21")
	if slots_used(club_id, competition_id, player_id) >= SquadList.slots():
		return fail(SquadList.FULL, "the UEFA list is full")
	if SubsequentRegistration.blocked(club_id, competition_id, player_id):
		return fail(SubsequentRegistration.CAP_CODE,
			"the subsequent list has taken its three names")
	return pass_with("")


static func pass_with(note: String) -> Dictionary:
	return {"ok": true, "code": "", "detail": note}


static func fail(code: String, detail: String) -> Dictionary:
	return {"ok": false, "code": code, "detail": detail}
