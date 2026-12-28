class_name LeagueMarketWarView
extends RefCounted


const TOP_BIDS := 3


static func war(screen: Object) -> Dictionary:
	var war_id := str(screen.war_id)
	var war := MarketWars.load_war(war_id)
	if war.is_empty():
		return {"empty": true, "war_id": war_id, "touch": bool(screen.touch),
			"date": LeagueMarketView.date(screen)}
	var ranked := MarketWarMatrix.rank(war, MarketWars.bids(war_id, true))
	var rows: Array = []
	var lead_fee := 1
	for bid in ranked:
		lead_fee = maxi(lead_fee, int((bid as Dictionary).get("fee", 0)))
	for bid in ranked:
		rows.append(bid_row(bid, 0, false, true, lead_fee))
	for bid in MarketWars.bids(war_id):
		if str(bid.get("state", "")) == "active":
			continue
		rows.append(bid_row(bid, -1, false, false, lead_fee))
	rows.sort_custom(func(a, b) -> bool:
		var live_a := bool((a as Dictionary).get("live", false))
		if live_a != bool((b as Dictionary).get("live", false)):
			return live_a
		if int((a as Dictionary).get("fee", 0)) != int((b as Dictionary).get("fee", 0)):
			return int((a as Dictionary).get("fee", 0)) > int((b as Dictionary).get("fee", 0))
		return float((a as Dictionary).get("score", 0.0)) > float((b as Dictionary).get("score", 0.0)))
	var live := 0
	var picked := ""
	var wanted := str(screen.state.war_pick)
	for item in rows:
		var row: Dictionary = item
		if wanted != "" and str(row.get("id", "")) == wanted and bool(row.get("live", false)):
			picked = wanted
			break
	var ask := int(war.get("ask", 0))
	var holder := ClubLinkWars.holder(war)
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		row["lead"] = bool(row.get("live", false)) and live == 0
		row["first_option"] = holder != "" and str(row.get("buyer_id", "")) == holder
		row["note"] = MarketWarView.bid_note(row, bool(row.get("lead", false)), picked, ask)
		if bool(row.get("live", false)):
			live += 1
	var state := str(war.get("state", ""))
	var events := MarketWars.events(war_id)
	var closed_at := MarketWarView.closed_date(events, war)
	var winner := MarketWarView.winner_of(war, rows, events)
	var fee: int = int(winner.get("fee", 0)) if state == MarketWars.SETTLED else 0
	var deal_id: String = str(war.get("winner_deal_id", "")) if state == MarketWars.SETTLED else ""
	var kind := MarketWarView.outcome_kind(state)
	var seller := str(war.get("from_club_id", ""))
	var player := str(war.get("player_id", ""))
	var shown_name := LeagueMarketView.player_name(player)
	return {
		"empty": false, "war_id": war_id, "war": war, "date": LeagueMarketView.date(screen),
		"state": state, "layout": MarketWarView.layout_for(state), "bids": rows,
		"top": rows.slice(0, mini(rows.size(), TOP_BIDS)),
		"rest": rows.slice(mini(rows.size(), TOP_BIDS)),
		"total": live,
		"status_line": MarketWarView.status_line(state, war, closed_at),
		"outcome_kind": kind,
		"outcome_note": MarketWarView.outcome_note(kind, events)
			if state != MarketWars.OPEN else "",
		"settle_date": closed_at,
		"winner": winner, "winner_id": str(winner.get("id", "")),
		"winner_name": str(winner.get("name", "")),
		"winner_country": str(winner.get("country", "")),
		"fee": fee, "ask_delta": MarketWarView.ask_delta(fee, ask)
			if state == MarketWars.SETTLED else "",
		"deal_id": deal_id, "can_open_deal": deal_id != "",
		"timeline": MarketWarView.timeline(events),
		"player_id": player, "player_name": shown_name,
		"seller_id": seller, "seller_name": LeagueMarketView.club_name(seller),
		"seller_country": EntityLabel.club_country(seller),
		"ask": ask, "sole_bidder": state == MarketWars.OPEN and live == 1,
		"closes_on": str(war.get("closes_on", "")), "opens_on": str(war.get("opens_on", "")),
		"can_act": state == MarketWars.OPEN,
		"touch": bool(screen.touch),
		"pick": picked,
		"more": bool(screen.state.war_more),
		"notice": LeagueMarketNotice.current(screen, LeagueMarketView.date(screen)),
	}


static func bid_row(bid: Dictionary, rank: int, lead: bool, live: bool,
		max_fee: int) -> Dictionary:
	var buyer := str(bid.get("buyer_id", ""))
	var fee := int(bid.get("fee", 0))
	var score := float(bid.get("seller_score", 0.0))
	var fee_norm: float = clampf(float(fee) / maxf(float(max_fee), 1.0), 0.0, 1.0)
	return {
		"id": str(bid.get("id", "")), "state": str(bid.get("state", "")),
		"buyer_id": buyer, "buyer_name": LeagueMarketView.club_name(buyer),
		"buyer_country": EntityLabel.club_country(buyer),
		"fee": fee, "score": score, "rank": rank, "lead": lead, "live": live,
		"weight": fee_norm,
	}
