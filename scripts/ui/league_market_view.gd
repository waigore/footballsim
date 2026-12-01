class_name LeagueMarketView
extends RefCounted


static func date(screen: Object) -> String:
	if screen == null or screen.season == null or screen.season.save == null:
		return ""
	return screen.season.save.current_date()


static func season_index(screen: Object) -> int:
	if screen == null or screen.season == null or screen.season.save == null:
		return 0
	return screen.season.save.season_index()


static func news_door(row: Dictionary) -> String:
	var war_id := str(row.get("war_id", ""))
	if war_id != "":
		return "war:" + war_id
	var deal_id := str(row.get("deal_id", ""))
	if deal_id != "":
		return "deal:" + deal_id
	var club_id := str(row.get("club_id", ""))
	if club_id != "":
		return "club:" + club_id
	return ""


static func hub(screen: Object) -> Dictionary:
	var day := date(screen)
	var index := season_index(screen)
	var windows := MarketWindows.board(day)
	var open_one := false
	for window in windows:
		if bool((window as Dictionary).get("open", false)):
			open_one = true
	return {
		"date": day, "season_index": index, "windows": windows, "any_open": open_one,
		"news": MarketNews.feed(index, 8), "news_count": MarketNews.count(index),
		"free_agents": free_agents(8), "movers": movers(index, 6),
		"wars": wars(index, 8), "recent_wars": recent_wars(index, day, 7),
		"loans": on_loan(12), "touch": bool(screen.touch), "deal": "",
	}


static func on_loan(limit: int) -> Array:
	if not MarketLoans.available():
		return []
	var out: Array = []
	for row in MarketLoanRecords.all_active():
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["parent_name"] = club_name(str(row.get("parent_club_id", "")))
		item["loanee_name"] = club_name(str(row.get("loanee_club_id", "")))
		item["can_recall"] = str(row.get("option_kind", "none")) != "obligation"
		item["can_exercise"] = str(row.get("option_kind", "none")) == "option"
		item["exercise_deal"] = str(row.get("deal_id", "")) if str(
			row.get("status", "")) == MarketLoanRecords.CONVERTED else ""
		out.append(item)
		if out.size() >= maxi(limit, 1):
			break
	return out


static func wars(index: int, limit: int) -> Array:
	if not MarketWars.available():
		return []
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT w.*, p.name AS player_name, c.name AS seller_name, "
			+ "(SELECT COUNT(*) FROM market_bid b WHERE b.war_id = w.id AND b.state = 'active') "
			+ "AS bidders, (SELECT MAX(fee) FROM market_bid b WHERE b.war_id = w.id "
			+ "AND b.state = 'active') AS lead FROM market_war w "
			+ "JOIN player p ON p.id = w.player_id LEFT JOIN club c ON c.id = w.from_club_id "
			+ "WHERE w.season_index = ? AND w.state = 'open' "
			+ "ORDER BY w.closes_on, lead DESC, w.id LIMIT ?;", [index, maxi(limit, 1)]):
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["seller_name"] = club_name(str(row.get("from_club_id", "")))
		item["lead"] = int(row.get("lead", 0))
		item["bidders"] = int(row.get("bidders", 0))
		out.append(item)
	return out


static func recent_wars(index: int, day: String, days: int) -> Array:
	if not MarketWars.available() or day == "":
		return []
	var out: Array = []
	var since := FixtureCalendar.add_days(day, -maxi(days, 1))
	for row in PLDatabase.rows(
			"SELECT w.*, c.name AS seller_name FROM market_war w "
			+ "LEFT JOIN club c ON c.id = w.from_club_id WHERE w.season_index = ? "
			+ "AND w.state <> 'open' AND w.closes_on >= ? ORDER BY w.closes_on DESC, w.id "
			+ "LIMIT 8;", [index, since]):
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["seller_name"] = club_name(str(row.get("from_club_id", "")))
		out.append(item)
	return out


static func war(screen: Object) -> Dictionary:
	var war_id := str(screen.war_id)
	var war := MarketWars.load_war(war_id)
	if war.is_empty():
		return {"empty": true, "war_id": war_id, "touch": bool(screen.touch),
			"date": date(screen)}
	var ranked := MarketWarMatrix.rank(war, MarketWars.bids(war_id, true))
	var ordered: Array = []
	for bid in ranked:
		ordered.append(bid)
	for bid in MarketWars.bids(war_id):
		if str(bid.get("state", "")) == "active":
			continue
		ordered.append(bid)
	var rows: Array = []
	for bid in ordered:
		var item: Dictionary = bid
		item["buyer_name"] = club_name(str(bid.get("buyer_id", "")))
		item["fee"] = int(bid.get("fee", 0))
		item["score"] = float(bid.get("seller_score", 0.0))
		rows.append(item)
	return {
		"empty": false, "war_id": war_id, "war": war, "date": date(screen),
		"state": str(war.get("state", "")), "bids": rows,
		"timeline": MarketWars.events(war_id),
		"player_name": player_name(str(war.get("player_id", ""))),
		"seller_name": club_name(str(war.get("from_club_id", ""))),
		"closes_on": str(war.get("closes_on", "")), "opens_on": str(war.get("opens_on", "")),
		"can_act": str(war.get("state", "")) == MarketWars.OPEN,
		"touch": bool(screen.touch),
	}


static func news(screen: Object) -> Dictionary:
	var index := season_index(screen)
	return {"date": date(screen), "feed": MarketNews.feed(index, 100),
		"count": MarketNews.count(index), "touch": bool(screen.touch)}


static func deal(screen: Object) -> Dictionary:
	var deal_id := str(screen.deal_id)
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"empty": true, "deal_id": deal_id, "touch": bool(screen.touch),
			"date": date(screen)}
	var day := date(screen)
	var buyer := str(deal.get("to_club_id", ""))
	var buyer_club := MarketDealRules.club_row(buyer)
	var window := MarketWindows.state(day, MarketWindows.country_of_club(buyer_club)) \
		if not buyer_club.is_empty() else {"open": true, "opens_on": "", "closes_on": ""}
	var free := MarketDealRules.is_free_agent(deal)
	var checks: Array = []
	for name in MarketDealRules.ORDER:
		if name == "window" and free:
			checks.append({"name": "window", "ok": true, "code": "ok", "detail": "free agent"})
			continue
		var verdict := MarketDealRules.check(str(name), deal, day)
		checks.append({"name": str(name), "ok": bool(verdict.get("ok", false)),
			"code": str(verdict.get("code", "")), "detail": str(verdict.get("detail", ""))})
	var cup_tied := _cup_tied_note(deal)
	if cup_tied != "":
		checks.append({"name": MarketDealCopy.REASON_CUP_TIED, "ok": true,
			"code": MarketDealCopy.REASON_CUP_TIED, "detail": cup_tied})
	var permit := _permit_preview(deal)
	if not permit.is_empty():
		checks.append(permit)
	var terms: Array = [
		["PLAYER", player_name(str(deal.get("player_id", "")))],
		["FROM", club_name(str(deal.get("from_club_id", "")))],
		["TO", club_name(buyer)],
		["FEE", MarketCurrency.format(int(deal.get("fee", 0)))],
		["WAGE", MarketWages.weekly(int(deal.get("wage", 0)))],
		["YEARS", str(int(deal.get("years", 1)))],
		["AGENT", MarketCurrency.format(int(deal.get("agent_fee", 0)))],
		["BONUS", MarketCurrency.format(int(deal.get("signing_bonus", 0)))],
		["SELL-ON", "%d%%" % int(round(float(deal.get("sell_on", 0.0)) * 100.0))],
	]
	return {
		"empty": false, "deal_id": deal_id, "deal": deal, "date": day,
		"state": str(deal.get("state", "")), "god": str(deal.get("god", "")),
		"reason": str(deal.get("reason", "")), "terms": terms, "checks": checks,
		"timeline": MarketDealRecords.events(deal_id), "window": window,
		"free_agent": free, "touch": bool(screen.touch),
		"can_act": str(deal.get("state", "")) != MarketDealRecords.SIGNED
			and (bool(window.get("open", false)) or free),
	}


static func _permit_preview(deal: Dictionary) -> Dictionary:
	if not MarketRegistration.available():
		return {}
	var player := str(deal.get("player_id", ""))
	var buyer := str(deal.get("to_club_id", ""))
	if player == "" or buyer == "":
		return {}
	var verdict := MarketRegistrationGate.permit(player, buyer)
	if bool(verdict.get("ok", true)):
		return {}
	var ovr := int(verdict.get("ovr", 0))
	var floor := int(verdict.get("floor", 0))
	return {"name": "permit", "ok": true, "code": MarketRegistration.PERMIT,
		"detail": MarketDealCopy.permit_preview(ovr, floor)}


static func _cup_tied_note(deal: Dictionary) -> String:
	var buyer := str(deal.get("to_club_id", ""))
	var player := str(deal.get("player_id", ""))
	if buyer == "" or player == "":
		return ""
	var names: Array = []
	for row in PLRepository.shared().cups():
		var competition_id := str((row as Dictionary).get("id", ""))
		if PLRepository.shared().competition_kind(competition_id) != "cup":
			continue
		if CupTied.barred(player, competition_id, buyer):
			var label := CupTied.label_of(competition_id)
			if not names.has(label):
				names.append(label)
	var uefa := false
	for row in PLRepository.shared().continentals():
		if CupTied.barred(player, str((row as Dictionary).get("id", "")), buyer):
			uefa = true
	if uefa:
		names.append("UEFA")
	if names.is_empty():
		return ""
	return "CUP-TIED · " + " · ".join(PackedStringArray(names))


static func free_agents(limit: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT p.id, p.name, p.pos, p.ovr, p.club_id, "
			+ "(SELECT c.club_id FROM player_contract c WHERE c.player_id = p.id "
			+ "ORDER BY c.end_date DESC LIMIT 1) AS last_club FROM player p "
			+ "WHERE NOT EXISTS (SELECT 1 FROM player_contract c "
			+ "WHERE c.player_id = p.id AND c.status = 'active') "
			+ "ORDER BY p.ovr DESC, p.id LIMIT ?;", [maxi(limit, 1)]):
		out.append({"id": str(row["id"]), "name": str(row.get("name", "")),
			"pos": str(row.get("pos", "")), "ovr": int(row.get("ovr", 0)),
			"last_club": club_name(str(row.get("last_club", "")))})
	return out


static func movers(index: int, limit: int) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM deal WHERE season_index = ? AND state = 'signed' "
			+ "ORDER BY fee DESC, id LIMIT ?;", [index, maxi(limit, 1)]):
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["from_name"] = club_name(str(row.get("from_club_id", "")))
		item["to_name"] = club_name(str(row.get("to_club_id", "")))
		out.append(item)
	return out


static func player_name(player_id: String) -> String:
	if player_id == "":
		return "A PLAYER"
	return str(PLDatabase.row("SELECT name FROM player WHERE id = ?;", [player_id]).get(
		"name", player_id))


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", club_id))
