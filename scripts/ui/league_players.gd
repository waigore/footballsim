class_name LeaguePlayers
extends RefCounted


static func rows(ids: Array, season: LeagueSeason = null) -> Array:
	var out: Array = []
	for raw in ids:
		var row := one(str(raw), season)
		if not row.is_empty():
			out.append(row)
	return out


static func one(player_id: String, season: LeagueSeason = null) -> Dictionary:
	if player_id == "":
		return {}
	var player := PLRepository.shared().player(player_id)
	if player.is_empty():
		return {}
	var club_id := str(player.get("club_id", ""))
	return {
		"id": player_id,
		"name": str(player.get("name", "")),
		"pos": str(player.get("pos", "")),
		"ovr": int(player.get("ovr", 0)),
		"club_id": club_id,
		"club": club_name(club_id),
		"country": EntityLabel.club_country(club_id) if club_id != "" else "",
		"next": next_fixture(club_id, season),
		"status": transfer_status(player_id, club_id, season),
	}


static func search(query: String, exclude: Array, season: LeagueSeason = null) -> Array:
	var out: Array = []
	for hit in EntitySearch.players(query, exclude, 6):
		var row := one(str(hit["id"]), season)
		if not row.is_empty():
			out.append(row)
	return out


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id


static func next_fixture(club_id: String, season: LeagueSeason = null) -> String:
	if club_id == "" or season == null or season.record == null:
		return "—"
	var day := str(season.save.current_date())
	var row := season.record.player_interest.next_fixture(club_id, day)
	if row.is_empty():
		return "—"
	var home := str(row.get("home_club_id", "")) == club_id
	var opponent := str(row.get("away_club_id", "")) if home \
		else str(row.get("home_club_id", ""))
	var found: String = PLRepository.shared().club_abbr(opponent)
	var abbr: String = found if found != "" else opponent
	return "%s %s · %s" % ["v" if home else "@", abbr, day_month(str(row.get("kickoff", "")))]


static func day_month(date: String) -> String:
	var label := FixtureCalendar.day_label(date)
	var parts := label.split("/")
	if parts.size() != 3:
		return "—"
	return "%s/%s" % [parts[0], parts[1]]


static func transfer_status(player_id: String, club_id: String,
		season: LeagueSeason = null) -> String:
	var war := MarketWarRecords.live_for(player_id)
	if not war.is_empty():
		var bidders := season.record.player_interest.active_bids(str(war.get("id", ""))) \
			if season != null and season.record != null else 0
		return "IN DEMAND · %d BIDS" % bidders
	var deal := MarketDealRecords.live_for(player_id)
	if not deal.is_empty():
		var to := club_name(str(deal.get("to_club_id", "")))
		var state := str(deal.get("state", ""))
		var verb := "IN TALKS → %s" if state == MarketDealRecords.CLEARANCE_PENDING else \
			"CLEARANCE → %s"
		return verb % to
	var loan := MarketLoanRecords.active_for(player_id)
	if not loan.is_empty():
		return "ON LOAN · %s" % club_name(str(loan.get("parent_club_id", "")))
	if club_id == "":
		return "FREE AGENT"
	var contract := MarketDealRecords.active_contract(player_id)
	if not contract.is_empty():
		var year := str(contract.get("end_date", "")).left(4)
		if year != "":
			return "UNTIL %s" % year
	return "—"
