class_name MarketWarSettle
extends RefCounted


static func force(war_id: String, bid_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return {"ok": false, "reason": "war_closed"}
	var bid := PLDatabase.row("SELECT * FROM market_bid WHERE id = ? AND war_id = ?;",
		[bid_id, war_id])
	if bid.is_empty() or str(bid.get("state", "")) != MarketWars.ACTIVE:
		return {"ok": false, "reason": "no_bid"}
	var out := settle(war, bid, date, true)
	if not bool(out.get("ok", false)):
		MarketWarRecords.set_bid(bid_id, {"state": MarketWars.LOST,
			"reason": str(out.get("reason", "failed"))})
		return out
	MarketWarRecords.set_war(war_id, {"god": "force"})
	return MarketWarRecords.answer(war_id)


static func resolve(war_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return MarketWarRecords.answer(war_id)
	if MarketWars.blocked(str(war.get("player_id", "")), str(war.get("window_id", ""))):
		return MarketWars.block(war_id, date)
	ClubLinkWars.meet(war, date)
	for bid in MarketWarMatrix.rank(war, MarketWars.bids(war_id, true)):
		var out := settle(war, bid, date, false)
		if bool(out.get("ok", false)):
			return out
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": MarketWars.LOST, "reason": str(out.get("reason", "failed"))})
	return MarketWars.collapse(war_id, date, "no_valid_bid")


static func due(save: LeagueSave, day: String) -> Dictionary:
	if not MarketWars.available() or day == "":
		return {"ok": false, "resolved": 0}
	var key := "%s|%s" % [PLDatabase.current_path(), day]
	if key == MarketWars._due_key:
		return {"ok": true, "resolved": 0, "skipped": true}
	MarketWars._due_key = key
	var resolved := 0
	var quiet := MarketRules.count("war", "quiet_days", 3)
	for row in PLDatabase.rows(
			"SELECT * FROM market_war WHERE state = 'open' ORDER BY closes_on, id;"):
		var war: Dictionary = row
		var active := MarketWars.bids(str(war.get("id", "")), true)
		var clause_due := false
		for bid in active:
			if int((bid as Dictionary).get("clause_met", 0)) == 1 \
					and day > str(war.get("opens_on", "")):
				clause_due = true
		var last := str(war.get("opens_on", ""))
		for event in MarketWars.events(str(war.get("id", ""))):
			var when := str((event as Dictionary).get("date", ""))
			if when > last:
				last = when
		var quiet_due := active.size() == 1 and day >= FixtureCalendar.add_days(last, quiet)
		if str(war.get("closes_on", "")) <= day or clause_due or quiet_due:
			resolve(str(war.get("id", "")), day)
			resolved += 1
		else:
			tick_bid(war, day)
	return {"ok": true, "resolved": resolved}


static func settle(war: Dictionary, bid: Dictionary, date: String,
		forced: bool = false) -> Dictionary:
	var seller := str(war.get("from_club_id", ""))
	var buyer := str(bid.get("buyer_id", ""))
	var player_id := str(war.get("player_id", ""))
	var deal_id := ""
	var state := ""
	var reason := ""
	if str(war.get("kind", "")) == MarketDeals.LOAN:
		var end := FixtureCalendar.add_days(
			FixtureCalendar.add_years(date, maxi(int(bid.get("years", 1)), 1)), -1)
		var cap_end := FixtureCalendar.add_days(date,
			MarketRules.count("loan", "days_max", 330))
		if end > cap_end:
			end = cap_end
		var option := "none"
		if str(bid.get("obligation_kind", "none")) == "obligation":
			option = "obligation"
		elif int(bid.get("buy_fee", 0)) > 0:
			option = "option"
		var loan_terms := {"start_date": date, "end_date": end,
			"wage": int(bid.get("wage", 0)), "wage_loanee": int(bid.get("wage", 0)),
			"fee": int(bid.get("loan_fee", 0)), "option_kind": option,
			"buy_fee": int(bid.get("buy_fee", 0)), "war_id": str(war.get("id", "")),
			"rationale": MarketRationale.normalize(bid.get("rationale", ""))}
		var opened := MarketLoans.propose(null, seller, buyer, player_id, loan_terms, date)
		deal_id = str(opened.get("loan", ""))
		if deal_id == "":
			reason = str(opened.get("reason", "no_deal"))
		else:
			var sealed := MarketLoans.seal(deal_id, date)
			state = MarketDealRecords.SIGNED if bool(sealed.get("ok", false)) else "failed"
			reason = str(sealed.get("reason", ""))
	else:
		var opened := MarketDeals.propose(null, seller, buyer, player_id,
			terms_of(war, bid), date)
		deal_id = str(opened.get("deal", ""))
		if deal_id == "":
			reason = str(opened.get("reason", "no_deal"))
		else:
			var agreed := MarketDeals.agree(deal_id, date, {})
			state = str(agreed.get("state", ""))
			reason = str(agreed.get("reason", ""))
			if state == MarketDealRecords.AGREED:
				var sealed := MarketDeals.seal(deal_id, date, {})
				state = str(sealed.get("state", ""))
				reason = str(sealed.get("reason", ""))
	if state == MarketDealRecords.SIGNED or state == "clearance_pending":
		MarketWarRecords.set_war(str(war.get("id", "")), {"state": MarketWars.SETTLED,
			"winner_bid_id": str(bid.get("id", "")), "winner_deal_id": deal_id})
		MarketWarRecords.set_bid(str(bid.get("id", "")),
			{"state": MarketWars.WON, "updated_on": date})
		for other in MarketWars.bids(str(war.get("id", "")), true):
			MarketWarRecords.set_bid(str((other as Dictionary).get("id", "")),
				{"state": MarketWars.LOST, "reason": "outbid"})
		MarketWarRecords.event(str(war.get("id", "")), date, "settle", buyer, deal_id)
		var deal := MarketDealRecords.load(deal_id) if deal_id.begins_with("deal:") else {}
		if forced and not deal.is_empty():
			MarketNews.create(MarketNews.FORCED, deal, date)
		else:
			MarketNews.war(MarketNews.WAR_RESOLVED, war, date, buyer, deal_id)
		return {"ok": true, "state": state, "deal": deal_id, "reason": reason}
	return {"ok": false, "state": "failed", "deal": deal_id, "reason": reason}


static func terms_of(war: Dictionary, bid: Dictionary) -> Dictionary:
	var rationale := MarketRationale.normalize(bid.get("rationale", ""))
	return {
		"kind": str(war.get("kind", MarketDeals.PERMANENT)),
		"fee": int(bid.get("fee", 0)), "wage": int(bid.get("wage", 0)),
		"years": int(bid.get("years", 1)), "agent_fee": int(bid.get("agent_fee", 0)),
		"signing_bonus": int(bid.get("signing_bonus", 0)),
		"sell_on": float(bid.get("sell_on", 0.0)),
		"war_id": str(war.get("id", "")),
		"rationale": rationale,
		"ai": rationale != "{}",
		"loan_back": MarketLoanBack.wants(
			PLRepository.shared().player(str(war.get("player_id", ""))),
			str(war.get("from_club_id", "")), str(bid.get("buyer_id", ""))),
	}


static func tick_bid(war: Dictionary, day: String) -> void:
	var active := MarketWars.bids(str(war.get("id", "")), true)
	if active.is_empty():
		return
	var seed_value := absi(int(str(LeagueSave.current.meta.get("seed", "0")))) \
		if LeagueSave.current != null else 0
	var pick := absi(MarketSeed.mix(seed_value, "%s|%s" % [day, str(war.get("id", ""))], 25)) \
		% active.size()
	var bid: Dictionary = active[pick]
	var buyer := str(bid.get("buyer_id", ""))
	var lead := 0
	for other in active:
		lead = maxi(lead, int((other as Dictionary).get("fee", 0)))
	var player := PLRepository.shared().player(str(war.get("player_id", "")))
	var group := MarketNeeds.group_of(str(player.get("pos", "")))
	var profile := MarketNeeds.profile(buyer)
	var row: Dictionary = (profile.get("groups", {}) as Dictionary).get(group, {})
	var severity := float(row.get("severity", 0.0))
	var fee := int(bid.get("fee", 0))
	var ceiling := float(MarketRules.number("war", "rival_ceiling", 1.15))
	var ceiling_breach := lead > int(float(fee) * ceiling)
	var withdraw := fee > MarketFinance.cash(buyer)
	var track := MarketRationale.track_of(str(bid.get("rationale", "")))
	if track == MarketRationale.FIRST_OPTION:
		withdraw = withdraw or (ceiling_breach and lead > MarketFinance.cash(buyer))
	elif track == MarketRationale.PROSPECT:
		withdraw = withdraw or ceiling_breach
	else:
		withdraw = withdraw or severity < MarketRules.number("war", "need_floor", 0.15) \
			or ceiling_breach
	if withdraw:
		MarketWars.withdraw(str(war.get("id", "")), buyer, day, "ai_withdraw")
		return
	if MarketSeed.unit(seed_value, "war|%s|%s" % [day, str(war.get("id", ""))], 22) \
			< MarketRules.number("war", "raise_chance", 0.35):
		MarketWars.raise(str(war.get("id", "")), buyer, {}, day)
