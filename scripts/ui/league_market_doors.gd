class_name LeagueMarketDoors
extends RefCounted


static func press(screen: Object, id: String) -> bool:
	if id == "transfer:news":
		LeagueDoors.go(screen, screen.MODE_NEWS)
		return true
	if id.begins_with("deal:"):
		open_deal(screen, id.substr(5))
		return true
	if id.begins_with("war:"):
		open_war(screen, id.substr(4))
		return true
	if id.begins_with("god:"):
		god(screen, id.substr(4))
		return true
	return false


static func open_war(screen: Object, war_id: String) -> void:
	if war_id == "":
		return
	screen.war_id = war_id
	LeagueDoors.go(screen, screen.MODE_WAR)
	screen.refresh()


static func open_deal(screen: Object, deal_id: String) -> void:
	if deal_id == "":
		return
	screen.deal_id = deal_id
	LeagueDoors.go(screen, screen.MODE_DEAL)
	screen.refresh()


static func god(screen: Object, rest: String) -> void:
	var cut := rest.find(":")
	if cut <= 0:
		return
	var verb := rest.substr(0, cut)
	var deal_id := rest.substr(cut + 1)
	var date := ""
	if screen.season != null and screen.season.save != null:
		date = screen.season.save.current_date()
	var out := {}
	match verb:
		"force":
			out = MarketDeals.force(deal_id, date)
		"block":
			out = MarketDeals.block(deal_id, date)
		"recall":
			out = MarketLoans.recall(deal_id, date)
		"exercise":
			out = MarketLoans.exercise_option(deal_id, date)
			if str(out.get("state", "")) == MarketLoanRecords.CONVERTED \
					and str(out.get("deal", "")) != "":
				open_deal(screen, str(out["deal"]))
		"rewrite":
			out = MarketDeals.rewrite(deal_id, rewrite_terms(deal_id), date)
		"forcewar":
			var cut_bid := deal_id.find(":bid:")
			if cut_bid > 0:
				out = MarketWars.force(deal_id.substr(0, cut_bid), deal_id.substr(cut_bid + 1),
					date)
		"blockwar":
			out = MarketWars.block(deal_id, date)
	if not out.is_empty():
		screen.market_view = "%s:%s" % [str(out.get("state", "")), str(out.get("reason", ""))]
	screen.refresh()


static func rewrite_terms(deal_id: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {}
	return {"fee": int(deal.get("fee", 0)), "wage": int(deal.get("wage", 0)),
		"signing_bonus": int(deal.get("signing_bonus", 0)),
		"agent_fee": int(deal.get("agent_fee", 0)), "years": int(deal.get("years", 1)),
		"sell_on": float(deal.get("sell_on", 0.0)), "kind": str(deal.get("kind", "permanent"))}
