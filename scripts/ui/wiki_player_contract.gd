class_name WikiPlayerContract
extends RefCounted


static func blocks(player_id: String, club_name: String, registered: String) -> Array:
	if not MarketContracts.available():
		return []
	var contract := MarketContracts.of_player(player_id)
	var out: Array = [{"k": "section", "text": "CONTRACT"}]
	if contract.is_empty():
		out.append({"k": "note", "text": "NO CONTRACT ON FILE"})
		return out
	var clause := int(contract.get("release_clause", 0))
	var items: Array = [
		["CLUB", "FREE AGENT" if registered == "" else club_name, true],
		["WAGE", MarketWages.weekly(int(contract.get("wage", 0))), true],
		["EXPIRES", str(contract.get("end_date", "")), false],
		["EMPLOYMENT", "FREE AGENT" if registered == "" else "CONTRACTED", false],
		["CLAUSE", "NONE" if clause <= 0 else MarketWages.money(clause), false],
	]
	var options := int(contract.get("option_years", 0))
	if options > 0:
		items.append(["OPTION", "+%d YR" % options, false])
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;",
		[str(contract.get("club_id", ""))])
	if not club.is_empty():
		var competition_id := str(club.get("competition_id", ""))
		var registration := MarketDealRecords.registration(player_id, competition_id)
		if not registration.is_empty():
			var state := str(registration.get("state", "")).to_upper()
			if str(registration.get("reason", "")) != "":
				state += " · " + MarketDealCopy.reason(str(registration.get("reason", "")))
			items.append(["REGISTRATION", state, false])
			var permit_line := _permit_line(player_id, str(contract.get("club_id", "")),
				registration)
			if permit_line != "":
				items.append(["PERMIT", permit_line, false])
	out.append({"k": "kv", "items": items})
	return out


static func _permit_line(player_id: String, club_id: String, registration: Dictionary) -> String:
	if str(registration.get("permit_state", "")) != MarketRegistration.INELIGIBLE:
		return ""
	var verdict := MarketRegistrationGate.permit(player_id, club_id)
	var floor := int(verdict.get("floor", 0))
	if floor > 0:
		return "%d / %d" % [int(verdict.get("ovr", 0)), floor]
	return MarketDealCopy.reason(str(registration.get("permit_reason", MarketRegistration.PERMIT)))


static func registration_blocks(player_id: String, club_id: String) -> Array:
	if club_id == "" or not MarketRegistration.available():
		return []
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	if club.is_empty():
		return []
	var competition_id := str(club.get("competition_id", ""))
	var repair := repair_block(player_id, club_id, competition_id)
	if repair.is_empty():
		return []
	var reading := MarketLists.list_reading(club_id, competition_id)
	var note := "OVER %d / %d  ·  LEAVE HIM OFF THE LIST TO REPAIR" % [
		int(reading["used"]), int(reading["slots"])]
	return [{"k": "note", "text": note}, repair]


static func repair_block(player_id: String, club_id: String, competition_id: String) -> Dictionary:
	if club_id == "" or competition_id == "" or not MarketRegistration.available():
		return {}
	var found := MarketRegistration.row(player_id, competition_id)
	if not found.is_empty() and str(found.get("state", "")) == MarketRegistration.UNLISTED:
		return {}
	if MarketLists.list_state(club_id, competition_id) != MarketRegistration.PROVISIONAL:
		return {}
	return {"k": "door", "items": [{"text": "UNLIST", "id": "unlist:" + player_id,
		"accent": "", "on": false}]}
