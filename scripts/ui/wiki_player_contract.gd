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
	items = WikiStatCues.attach_kv(items, ["", "player.wage", "", "", ""], player_id)
	var options := int(contract.get("option_years", 0))
	if options > 0:
		items.append(["OPTION", "+%d YR" % options, false])
	var competition_id := PLRepository.competition_of(str(contract.get("club_id", "")))
	if competition_id != "":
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
	var strip := MarketResidency.progress(player_id, _today())
	for row in strip:
		items.append(["EU RESIDENCY", MarketDealCopy.residency(row), false])
	out.append({"k": "kv", "items": items})
	for row in strip:
		if str((row as Dictionary).get("granted_on", "")) == "":
			out.append({"k": "note", "text": MarketDealCopy.residency_bar(row)})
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
	var domestic := PLRepository.competition_of(club_id)
	if domestic == "":
		return []
	var out: Array = []
	var lists: Array = [domestic]
	for extra in SquadList.entries(club_id):
		if not lists.has(str(extra)):
			lists.append(str(extra))
	for competition_id in lists:
		out.append_array(_list_blocks(player_id, club_id, str(competition_id)))
	out.append_array(_marquee_blocks(player_id, club_id, domestic))
	out.append_array(_release_blocks(player_id, club_id, domestic))
	return out


static func _marquee_blocks(player_id: String, club_id: String, competition_id: String) -> Array:
	if not MarketSalaryCap.applies(competition_id):
		return []
	if MarketSalaryCap.marquee_of(club_id, competition_id) == player_id:
		return [{"k": "note", "text": "MARQUEE  ·  HIS WAGE SITS OUTSIDE THE SALARY CAP"}]
	var found := MarketRegistration.row(player_id, competition_id)
	if str(found.get("state", "")) != MarketRegistration.REGISTERED:
		return []
	return [{"k": "door", "items": [{"text": "SET MARQUEE", "id": "marquee:%s:%s" % [club_id, player_id],
		"accent": "", "on": false}]}]


static func _list_blocks(player_id: String, club_id: String, competition_id: String) -> Array:
	var out: Array = []
	var found := MarketRegistration.row(player_id, competition_id)
	if not found.is_empty() and str(found.get("state", "")) == MarketRegistration.UNLISTED:
		return out
	var reading := MarketLists.list_reading(club_id, competition_id)
	var over := int(reading["used"]) > int(reading["slots"])
	var blocking := MarketRepairFloors.blocking_of(club_id, competition_id)
	if not over and blocking == "":
		return out
	var competition_name := str(PLRepository.shared().competition_name(competition_id))
	var note := ""
	if over:
		note = "%s  ·  OVER %d / %d  ·  LEAVE HIM OFF THE LIST TO REPAIR" % [
			competition_name.to_upper(), int(reading["used"]), int(reading["slots"])]
	else:
		note = "%s  ·  SHORT OF %s  ·  NAME A SHORTER LIST OR ADD A QUALIFYING PLAYER" % [
			competition_name.to_upper(), MarketDealCopy.reason(blocking)]
	out.append({"k": "note", "text": note})
	var row := MarketRepair.row_of(club_id, competition_id, player_id)
	var safe := not row.is_empty() and MarketRepairFloors.shed_safe(club_id, competition_id, row)
	var items: Array = []
	if over and safe:
		items.append({"text": "UNLIST · %s" % competition_name.to_upper(),
			"id": "unlist:%s:%s" % [player_id, competition_id], "accent": "", "on": false})
	elif over:
		var alternative := MarketRepair.next_candidate(club_id, competition_id)
		if alternative != "":
			var alt_name := WikiModel.repo().player_name(alternative)
			if alt_name == "":
				alt_name = alternative
			out.append({"k": "note", "text": "HIM LEAVING OFF BREAKS %s  ·  SAFE: %s" % [
				MarketDealCopy.reason(MarketRepairFloors.first_floor_broken(club_id, competition_id,
					row)), alt_name.to_upper()]})
	if not items.is_empty():
		out.append({"k": "door", "items": items})
	return out


static func _release_blocks(player_id: String, club_id: String, competition_id: String) -> Array:
	var contract := MarketDealRecords.active_contract(player_id)
	if contract.is_empty() or str(contract.get("club_id", "")) != club_id:
		return []
	if int(contract.get("wage", 0)) <= 0:
		return []
	var payoff := MarketRepairRelease.payoff_of(contract, _today())
	var note := "RELEASE PAYS OFF %s OF A WAGE SAVED %s" % [MarketWages.money(payoff),
		MarketWages.money(int(contract.get("wage", 0)) * _weeks_left(contract))]
	return [{"k": "note", "text": note},
		{"k": "door", "items": [{"text": "RELEASE", "id": "release:%s" % player_id,
			"accent": "", "on": false}]}]


static func _today() -> String:
	if LeagueSave.current != null:
		return LeagueSave.current.current_date()
	return ""


static func _weeks_left(contract: Dictionary) -> int:
	var today := _today()
	var end := str(contract.get("end_date", ""))
	if today == "" or end == "":
		return 52
	return maxi(FixtureCalendar.days_from(end) - FixtureCalendar.days_from(today), 0) / 7
