class_name MarketWarBids
extends RefCounted


static func open(save: LeagueSave, buyer_id: String, player_id: String, terms: Dictionary,
		date: String) -> Dictionary:
	if not MarketWars.available() or buyer_id == "" or player_id == "" or date == "":
		return {"ok": false, "reason": "terms_incomplete"}
	var existing := MarketWars.live_for(player_id)
	if not existing.is_empty():
		return join(str(existing["id"]), buyer_id, terms, date)
	if not MarketDealRecords.live_for(player_id).is_empty():
		return {"ok": false, "reason": MarketDealRules.LIVE_DEAL, "war": "",
			"action": "refused"}
	if int(PLDatabase.row(
			"SELECT COUNT(*) AS n FROM market_war WHERE state = 'open';").get("n", 0)) \
			>= MarketRules.count("war", "max_live", 60):
		return {"ok": false, "reason": "war_cap"}
	if MarketWarRecords.count_active(buyer_id) >= MarketRules.count("war", "max_per_club", 3):
		return {"ok": false, "reason": "club_cap"}
	var player := PLRepository.shared().player(player_id)
	var seller := str(player.get("club_id", ""))
	if seller == "" or seller == buyer_id:
		return {"ok": false, "reason": MarketDealRules.NOT_AT_CLUB}
	var kind := str(terms.get("kind", MarketDeals.PERMANENT))
	var buyer_club := MarketDealRules.club_row(buyer_id)
	var seller_club := MarketDealRules.club_row(seller)
	var window := MarketWindows.allows(kind, date,
		MarketWindows.country_of_club(buyer_club), MarketWindows.country_of_club(seller_club))
	if kind != MarketWindows.FREE_AGENT and not bool(window.get("ok", false)):
		return {"ok": false, "reason": MarketDealRules.WINDOW_CLOSED}
	var country := MarketWindows.country_of_club(buyer_club)
	var state := MarketWindows.state(date, country)
	var closes_on := FixtureCalendar.add_days(date, MarketRules.count("war", "quiet_days", 3))
	if bool(state.get("open", false)) and str(state.get("closes_on", "")) != "":
		var eve := FixtureCalendar.add_days(str(state.get("closes_on", "")), -1)
		if eve > date:
			closes_on = eve
	var group := MarketNeeds.group_of(str(player.get("pos", "")))
	var required := int(MarketNeeds.required().get(group, 0))
	var rank := MarketNeeds.rank_of(seller, group, int(player.get("ovr", 0)))
	var pot := DevelopmentView.potential(player_id, int(player.get("ovr", 0)))
	var worth := MarketValuation.value(player, MarketDealRecords.active_contract(player_id), date,
		pot)
	var ask := int(round(float(worth) * MarketNeeds.seller_mult(
		MarketNeeds.group_depth(seller, group), required, rank)))
	var count := int(PLDatabase.row("SELECT COUNT(*) AS n FROM market_war;").get("n", 0))
	var war_id := "war:%s:%s:%d" % [player_id, date, count + 1]
	var index := save.season_index() if save != null else 0
	if not PLDatabase.execute(
			"INSERT INTO market_war (id, season_index, player_id, from_club_id, kind, window_id, "
			+ "country, opens_on, closes_on, state, winner_bid_id, winner_deal_id, ask, god) "
			+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 'open', '', '', ?, '');",
			[war_id, index, player_id, seller, kind, str(state.get("window_id", "")), country,
			 date, closes_on, ask]):
		return {"ok": false, "reason": "could_not_write"}
	MarketWarRecords.event(war_id, date, "open", buyer_id, "")
	if MarketWarRecords.add_bid(war_id, buyer_id, terms, date) == "":
		MarketWarRecords.set_war(war_id, {"state": MarketWars.EXPIRED})
		return {"ok": false, "reason": "could_not_write"}
	MarketNews.war(MarketNews.INTEREST_OPEN, MarketWarRecords.load(war_id), date, buyer_id, "")
	ClubLinkWars.invoke(war_id, buyer_id, date)
	var out := MarketWarRecords.answer(war_id)
	out["action"] = "opened"
	return out


static func join(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return {"ok": false, "reason": "war_closed"}
	if not MarketWarRecords.active_bid(war_id, buyer_id).is_empty():
		return MarketWarRecords.answer(war_id)
	if MarketWarRecords.count_active(buyer_id) >= MarketRules.count("war", "max_per_club", 3):
		return {"ok": false, "reason": "club_cap"}
	var live := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_bid WHERE war_id = ? AND state = 'active';",
		[war_id]).get("n", 0))
	if live >= MarketRules.count("war", "max_bidders", 6):
		return {"ok": false, "reason": "war_full"}
	var kind := str(war.get("kind", MarketDeals.PERMANENT))
	var buyer_club := MarketDealRules.club_row(buyer_id)
	var state := MarketWindows.state(date, MarketWindows.country_of_club(buyer_club))
	if kind != MarketWindows.FREE_AGENT and not bool(state.get("open", false)):
		return {"ok": false, "reason": MarketDealRules.WINDOW_CLOSED}
	if MarketWarRecords.add_bid(war_id, buyer_id, terms, date) == "":
		return {"ok": false, "reason": "could_not_write"}
	MarketWarRecords.event(war_id, date, "join", buyer_id, "")
	MarketNews.war(MarketNews.BID_RAISED, war, date, buyer_id, "join")
	ClubLinkWars.invoke(war_id, buyer_id, date)
	var out := MarketWarRecords.answer(war_id)
	out["action"] = "joined"
	return out


static func raise(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return {"ok": false, "reason": "war_closed"}
	var bid := MarketWarRecords.active_bid(war_id, buyer_id)
	if bid.is_empty():
		return join(war_id, buyer_id, terms, date)
	var current := int(bid.get("fee", 0))
	var step := int(round(float(current) * MarketRules.number("war", "raise_step", 0.04)))
	var fee := maxi(current + maxi(step, 1), int(terms.get("fee", 0)))
	var fields := {"fee": fee, "updated_on": date}
	for key in ["wage", "years", "agent_fee", "signing_bonus", "sell_on", "loan_fee", "buy_fee",
			"obligation_kind", "clause_met"]:
		if terms.has(key):
			fields[key] = terms[key]
	MarketWarRecords.set_bid(str(bid.get("id", "")), fields)
	MarketWarRecords.event(war_id, date, "raise", buyer_id, "")
	MarketNews.war(MarketNews.BID_RAISED, war, date, buyer_id, "raise")
	return MarketWarRecords.answer(war_id)


static func withdraw(war_id: String, buyer_id: String, date: String,
		reason: String = "") -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty():
		return {"ok": false, "reason": "no_war"}
	var bid := MarketWarRecords.active_bid(war_id, buyer_id)
	if bid.is_empty():
		return MarketWarRecords.answer(war_id)
	MarketWarRecords.set_bid(str(bid.get("id", "")),
		{"state": MarketWars.WITHDRAWN, "reason": reason, "updated_on": date})
	MarketWarRecords.event(war_id, date, "withdraw", buyer_id, reason)
	MarketNews.war(MarketNews.BID_WITHDRAWN, war, date, buyer_id, reason)
	if MarketWars.bids(war_id, true).is_empty():
		return collapse(war_id, date, "no_bids")
	return MarketWarRecords.answer(war_id)


static func collapse(war_id: String, date: String, reason: String = "") -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return MarketWarRecords.answer(war_id)
	MarketWarRecords.set_war(war_id, {"state": MarketWars.COLLAPSED})
	for bid in MarketWars.bids(war_id, true):
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": MarketWars.LOST, "reason": reason})
	MarketWarRecords.event(war_id, date, "collapse", "", reason)
	MarketNews.war(MarketNews.WAR_COLLAPSED, war, date, "", reason)
	return MarketWarRecords.answer(war_id)


static func collapse_open(date: String, reason: String = "season_end") -> int:
	if not MarketWars.available() or date == "":
		return 0
	var closed := 0
	for row in PLDatabase.rows(
			"SELECT id FROM market_war WHERE state = 'open' ORDER BY id;"):
		var out := collapse(str(row["id"]), date, reason)
		if str(out.get("state", "")) == MarketWars.COLLAPSED:
			closed += 1
	return closed


static func block(war_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return {"ok": false, "reason": "war_closed"}
	MarketWarRecords.set_war(war_id, {"state": MarketWars.BLOCKED, "god": "block"})
	for bid in MarketWars.bids(war_id, true):
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": MarketWars.BLOCKED, "reason": MarketDealRules.BLOCKED})
	PLDatabase.execute(
		"INSERT OR REPLACE INTO market_war_block (player_id, window_id, war_id, date) "
		+ "VALUES (?, ?, ?, ?);",
		[str(war.get("player_id", "")), str(war.get("window_id", "")), war_id, date])
	MarketWarRecords.event(war_id, date, "block", "", "")
	MarketNews.war(MarketNews.WAR_BLOCKED, war, date, "", "")
	return MarketWarRecords.answer(war_id)
