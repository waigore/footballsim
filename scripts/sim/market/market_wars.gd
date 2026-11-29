class_name MarketWars
extends RefCounted


const WAR := "market_war"
const BID := "market_bid"
const OPEN := "open"
const SETTLED := "settled"
const COLLAPSED := "collapsed"
const BLOCKED := "blocked"
const EXPIRED := "expired"
const ACTIVE := "active"
const WITHDRAWN := "withdrawn"
const LOST := "lost"
const WON := "won"

static var _due_key := ""


static func available() -> bool:
	return MarketWarRecords.available()


static func load_war(war_id: String) -> Dictionary:
	return MarketWarRecords.load(war_id)


static func bids(war_id: String, only_active: bool = false) -> Array:
	return MarketWarRecords.bids(war_id, only_active)


static func events(war_id: String) -> Array:
	return MarketWarRecords.events(war_id)


static func live_for(player_id: String) -> Dictionary:
	return MarketWarRecords.live_for(player_id)


static func blocked(player_id: String, window_id: String) -> bool:
	return MarketWarRecords.blocked(player_id, window_id)


static func committed(club_id: String) -> int:
	return MarketNeeds.committed(club_id)


static func open(save: LeagueSave, buyer_id: String, player_id: String, terms: Dictionary,
		date: String) -> Dictionary:
	if not available() or buyer_id == "" or player_id == "" or date == "":
		return {"ok": false, "reason": "terms_incomplete"}
	var existing := live_for(player_id)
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
	var worth := MarketValuation.value(player, MarketDealRecords.active_contract(player_id), date)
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
		MarketWarRecords.set_war(war_id, {"state": EXPIRED})
		return {"ok": false, "reason": "could_not_write"}
	MarketNews.war(MarketNews.INTEREST_OPEN, MarketWarRecords.load(war_id), date, buyer_id, "")
	var out := MarketWarRecords.answer(war_id)
	out["action"] = "opened"
	return out


static func join(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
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
	var out := MarketWarRecords.answer(war_id)
	out["action"] = "joined"
	return out


static func raise(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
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
		{"state": WITHDRAWN, "reason": reason, "updated_on": date})
	MarketWarRecords.event(war_id, date, "withdraw", buyer_id, reason)
	MarketNews.war(MarketNews.BID_WITHDRAWN, war, date, buyer_id, reason)
	if bids(war_id, true).is_empty():
		return collapse(war_id, date, "no_bids")
	return MarketWarRecords.answer(war_id)


static func collapse(war_id: String, date: String, reason: String = "") -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
		return MarketWarRecords.answer(war_id)
	MarketWarRecords.set_war(war_id, {"state": COLLAPSED})
	for bid in bids(war_id, true):
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": LOST, "reason": reason})
	MarketWarRecords.event(war_id, date, "collapse", "", reason)
	MarketNews.war(MarketNews.WAR_COLLAPSED, war, date, "", reason)
	return MarketWarRecords.answer(war_id)


static func collapse_open(date: String, reason: String = "season_end") -> int:
	if not available() or date == "":
		return 0
	var closed := 0
	for row in PLDatabase.rows(
			"SELECT id FROM market_war WHERE state = 'open' ORDER BY id;"):
		var out := collapse(str(row["id"]), date, reason)
		if str(out.get("state", "")) == COLLAPSED:
			closed += 1
	return closed


static func block(war_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
		return {"ok": false, "reason": "war_closed"}
	MarketWarRecords.set_war(war_id, {"state": BLOCKED, "god": "block"})
	for bid in bids(war_id, true):
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": BLOCKED, "reason": MarketDealRules.BLOCKED})
	PLDatabase.execute(
		"INSERT OR REPLACE INTO market_war_block (player_id, window_id, war_id, date) "
		+ "VALUES (?, ?, ?, ?);",
		[str(war.get("player_id", "")), str(war.get("window_id", "")), war_id, date])
	MarketWarRecords.event(war_id, date, "block", "", "")
	MarketNews.war(MarketNews.WAR_BLOCKED, war, date, "", "")
	return MarketWarRecords.answer(war_id)


static func force(war_id: String, bid_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
		return {"ok": false, "reason": "war_closed"}
	var bid := PLDatabase.row("SELECT * FROM market_bid WHERE id = ? AND war_id = ?;",
		[bid_id, war_id])
	if bid.is_empty() or str(bid.get("state", "")) != ACTIVE:
		return {"ok": false, "reason": "no_bid"}
	var out := _settle(war, bid, date, true)
	if not bool(out.get("ok", false)):
		MarketWarRecords.set_bid(bid_id, {"state": LOST, "reason": str(out.get("reason", "failed"))})
		return out
	MarketWarRecords.set_war(war_id, {"god": "force"})
	return MarketWarRecords.answer(war_id)


static func resolve(war_id: String, date: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty() or str(war.get("state", "")) != OPEN:
		return MarketWarRecords.answer(war_id)
	if blocked(str(war.get("player_id", "")), str(war.get("window_id", ""))):
		return block(war_id, date)
	for bid in MarketWarMatrix.rank(war, bids(war_id, true)):
		var out := _settle(war, bid, date, false)
		if bool(out.get("ok", false)):
			return out
		MarketWarRecords.set_bid(str((bid as Dictionary).get("id", "")),
			{"state": LOST, "reason": str(out.get("reason", "failed"))})
	return collapse(war_id, date, "no_valid_bid")


static func due(save: LeagueSave, day: String) -> Dictionary:
	if not available() or day == "":
		return {"ok": false, "resolved": 0}
	var key := "%s|%s" % [PLDatabase.current_path(), day]
	if key == _due_key:
		return {"ok": true, "resolved": 0, "skipped": true}
	_due_key = key
	var resolved := 0
	var quiet := MarketRules.count("war", "quiet_days", 3)
	for row in PLDatabase.rows(
			"SELECT * FROM market_war WHERE state = 'open' ORDER BY closes_on, id;"):
		var war: Dictionary = row
		var active := bids(str(war.get("id", "")), true)
		var clause_due := false
		for bid in active:
			if int((bid as Dictionary).get("clause_met", 0)) == 1 \
					and day > str(war.get("opens_on", "")):
				clause_due = true
		var last := str(war.get("opens_on", ""))
		for event in events(str(war.get("id", ""))):
			var when := str((event as Dictionary).get("date", ""))
			if when > last:
				last = when
		var quiet_due := active.size() == 1 and day >= FixtureCalendar.add_days(last, quiet)
		if str(war.get("closes_on", "")) <= day or clause_due or quiet_due:
			resolve(str(war.get("id", "")), day)
			resolved += 1
		else:
			_tick_bid(war, day)
	return {"ok": true, "resolved": resolved}


static func _settle(war: Dictionary, bid: Dictionary, date: String,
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
		var option := "none"
		if str(bid.get("obligation_kind", "none")) == "obligation":
			option = "obligation"
		elif int(bid.get("buy_fee", 0)) > 0:
			option = "option"
		var loan_terms := {"start_date": date, "end_date": end,
			"wage": int(bid.get("wage", 0)), "wage_loanee": int(bid.get("wage", 0)),
			"fee": int(bid.get("loan_fee", 0)), "option_kind": option,
			"buy_fee": int(bid.get("buy_fee", 0)), "war_id": str(war.get("id", ""))}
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
			_terms_of(war, bid), date)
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
		MarketWarRecords.set_war(str(war.get("id", "")), {"state": SETTLED,
			"winner_bid_id": str(bid.get("id", "")), "winner_deal_id": deal_id})
		MarketWarRecords.set_bid(str(bid.get("id", "")), {"state": WON, "updated_on": date})
		for other in bids(str(war.get("id", "")), true):
			MarketWarRecords.set_bid(str((other as Dictionary).get("id", "")),
				{"state": LOST, "reason": "outbid"})
		MarketWarRecords.event(str(war.get("id", "")), date, "settle", buyer, deal_id)
		var deal := MarketDealRecords.load(deal_id) if deal_id.begins_with("deal:") else {}
		if forced and not deal.is_empty():
			MarketNews.create(MarketNews.FORCED, deal, date)
		else:
			MarketNews.war(MarketNews.WAR_RESOLVED, war, date, buyer, deal_id)
		return {"ok": true, "state": state, "deal": deal_id, "reason": reason}
	return {"ok": false, "state": "failed", "deal": deal_id, "reason": reason}


static func _terms_of(war: Dictionary, bid: Dictionary) -> Dictionary:
	return {
		"kind": str(war.get("kind", MarketDeals.PERMANENT)),
		"fee": int(bid.get("fee", 0)), "wage": int(bid.get("wage", 0)),
		"years": int(bid.get("years", 1)), "agent_fee": int(bid.get("agent_fee", 0)),
		"signing_bonus": int(bid.get("signing_bonus", 0)),
		"sell_on": float(bid.get("sell_on", 0.0)),
		"war_id": str(war.get("id", "")),
	}


static func _tick_bid(war: Dictionary, day: String) -> void:
	var active := bids(str(war.get("id", "")), true)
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
	if severity < MarketRules.number("war", "need_floor", 0.15) \
			or int(bid.get("fee", 0)) > MarketFinance.cash(buyer) \
			or lead > int(float(int(bid.get("fee", 0)))
				* MarketRules.number("war", "rival_ceiling", 1.15)):
		withdraw(str(war.get("id", "")), buyer, day, "ai_withdraw")
		return
	if MarketSeed.unit(seed_value, "war|%s|%s" % [day, str(war.get("id", ""))], 22) \
			< MarketRules.number("war", "raise_chance", 0.35):
		raise(str(war.get("id", "")), buyer, {}, day)
