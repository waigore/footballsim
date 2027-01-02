class_name LeagueMarketWarView
extends RefCounted


const TOP_BIDS := 3


static func war(screen: Object) -> Dictionary:
	var war_id := str(screen.war_id)
	var war := MarketWars.load_war(war_id)
	if war.is_empty():
		return {"empty": true, "war_id": war_id, "touch": bool(screen.touch),
			"date": LeagueMarketView.date(screen)}
	var seller := str(war.get("from_club_id", ""))
	var player := str(war.get("player_id", ""))
	var all_bids := MarketWars.bids(war_id)
	var events := MarketWars.events(war_id)
	var holder := ClubLinkWars.holder(war)
	_warm_identities(seller, player, all_bids, events)
	var ranked := MarketWarMatrix.rank(war, all_bids, holder)
	var rows := _bid_rows(all_bids, ranked)
	rows.sort_custom(func(a, b) -> bool:
		var live_a := bool((a as Dictionary).get("live", false))
		if live_a != bool((b as Dictionary).get("live", false)):
			return live_a
		if int((a as Dictionary).get("fee", 0)) != int((b as Dictionary).get("fee", 0)):
			return int((a as Dictionary).get("fee", 0)) > int((b as Dictionary).get("fee", 0))
		return float((a as Dictionary).get("score", 0.0)) > float((b as Dictionary).get("score", 0.0)))
	var ask := int(war.get("ask", 0))
	var decorated := _decorate(rows, holder, str(screen.state.war_pick), ask)
	var live := int(decorated.get("live", 0))
	var picked := str(decorated.get("picked", ""))
	var state := str(war.get("state", ""))
	var closed_at := MarketWarView.closed_date(events, war)
	var winner := MarketWarView.winner_of(war, rows, events)
	var winning_bid := _winning_bid(rows, war)
	var winner_raw := str(winning_bid.get("rationale_raw", ""))
	var player_subtitle := _subtitle(rows, player)
	var fee: int = int(winner.get("fee", 0)) if state == MarketWars.SETTLED else 0
	var winner_clause := int(winning_bid.get("clause_met", 0)) == 1
	var deal_id: String = str(war.get("winner_deal_id", "")) if state == MarketWars.SETTLED else ""
	var kind := MarketWarView.outcome_kind(state)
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
		"outcome_rationale": MarketRationaleCopy.compact(winner_raw,
			str(winner.get("name", "")), fee, winner_clause),
		"outcome_rationale_raw": winner_raw,
		"player_subtitle": player_subtitle,
		"rationale_open": str(screen.state.war_rationale),
		"fee": fee, "ask_delta": MarketWarView.ask_delta(fee, ask)
			if state == MarketWars.SETTLED else "",
		"deal_id": deal_id, "can_open_deal": deal_id != "",
		"timeline": MarketWarView.timeline(events),
		"news": _related_news(screen, war_id),
		"player_id": player, "player_name": shown_name,
		"seller_id": seller, "seller_name": LeagueMarketView.club_name(seller),
		"seller_country": EntityLabel.club_country(seller),
		"ask": ask, "sole_bidder": state == MarketWars.OPEN and live == 1,
		"seller_reasons": _seller_reasons(rows),
		"closes_on": str(war.get("closes_on", "")), "opens_on": str(war.get("opens_on", "")),
		"can_act": state == MarketWars.OPEN,
		"touch": bool(screen.touch),
		"pick": picked,
		"more": bool(screen.state.war_more),
		"notice": LeagueMarketNotice.current(screen, LeagueMarketView.date(screen)),
	}


static func _decorate(rows: Array, holder: String, wanted: String, ask: int) -> Dictionary:
	var live := 0
	var picked := ""
	if wanted != "":
		for item in rows:
			var row: Dictionary = item
			if str(row.get("id", "")) == wanted and bool(row.get("live", false)):
				picked = wanted
				break
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		row["lead"] = bool(row.get("live", false)) and live == 0
		row["first_option"] = holder != "" and str(row.get("buyer_id", "")) == holder
		row["note"] = MarketWarView.bid_note(row, bool(row.get("lead", false)), picked, ask)
		if bool(row.get("live", false)):
			live += 1
	return {"live": live, "picked": picked}


static func _seller_reasons(rows: Array) -> String:
	var raws: Array = []
	for item in rows:
		raws.append(str((item as Dictionary).get("rationale_raw", "")))
	return MarketRationaleCopy.war_seller_reasons(raws)


static func _winning_bid(rows: Array, war: Dictionary) -> Dictionary:
	var target := str(war.get("winner_bid_id", ""))
	for item in rows:
		var row: Dictionary = item
		if target != "" and str(row.get("id", "")) == target:
			return row
	if target != "":
		return {}
	for item in rows:
		var row: Dictionary = item
		if str(row.get("state", "")) == MarketWars.WON:
			return row
	return {}


static func _subtitle(rows: Array, player: String) -> String:
	for item in rows:
		var row: Dictionary = item
		var line := MarketRationaleCopy.subtitle(str(row.get("rationale_raw", "")))
		if line != "":
			return line
	return MarketRationaleCopy.subtitle(DevelopmentView.card(player))


static func _bid_rows(all_bids: Array, ranked: Array) -> Array:
	var lead_fee := 1
	for bid in ranked:
		lead_fee = maxi(lead_fee, int((bid as Dictionary).get("fee", 0)))
	var rows: Array = []
	for bid in ranked:
		rows.append(bid_row(bid, 0, false, true, lead_fee))
	for bid in all_bids:
		if str(bid.get("state", "")) == "active":
			continue
		rows.append(bid_row(bid, -1, false, false, lead_fee))
	return rows


static func _warm_identities(seller: String, player: String, bids: Array,
		events: Array) -> void:
	var clubs: Array = []
	if seller != "":
		clubs.append(seller)
	for row in bids:
		var buyer := str((row as Dictionary).get("buyer_id", ""))
		if buyer != "":
			clubs.append(buyer)
	for row in events:
		var bidder := str((row as Dictionary).get("bidder_id", ""))
		if bidder != "":
			clubs.append(bidder)
	if not clubs.is_empty():
		PLRepository.shared().club_rows_by_ids(clubs)
	if player != "":
		PLRepository.shared().player_names_by_ids([player])


static func bid_row(bid: Dictionary, rank: int, lead: bool, live: bool,
		max_fee: int) -> Dictionary:
	var buyer := str(bid.get("buyer_id", ""))
	var fee := int(bid.get("fee", 0))
	var score := float(bid.get("seller_score", 0.0))
	var fee_norm: float = clampf(float(fee) / maxf(float(max_fee), 1.0), 0.0, 1.0)
	var raw := str(bid.get("rationale", ""))
	if not MarketRationaleCopy.valid(raw):
		raw = ""
	var buyer_name := LeagueMarketView.club_name(buyer)
	var clause_met := int(bid.get("clause_met", 0)) == 1
	return {
		"id": str(bid.get("id", "")), "state": str(bid.get("state", "")),
		"buyer_id": buyer, "buyer_name": buyer_name,
		"buyer_country": EntityLabel.club_country(buyer),
		"fee": fee, "score": score, "rank": rank, "lead": lead, "live": live,
		"weight": fee_norm, "clause_met": 1 if clause_met else 0,
		"rationale": MarketRationaleCopy.compact(raw, buyer_name, fee, clause_met),
		"rationale_raw": raw,
	}


static func _related_news(screen: Object, war_id: String) -> Array:
	var save: LeagueSave = LeagueSave.current
	var raw: Variant = screen.season
	if raw is LeagueSeason:
		save = (raw as LeagueSeason).save
	if save == null:
		return []
	return NewsQuery.for_war(save, war_id)
