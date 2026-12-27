class_name LeagueMarketDoors
extends RefCounted


static var ROUTES := {
	"transfer:news": func(screen: Object, _rest: String) -> bool:
		LeagueDoors.go(screen, screen.MODE_NEWS)
		screen.refresh()
		return true,
	"tpage:": func(screen: Object, rest: String) -> bool:
		return turn_page(screen, rest),
	MarketMenu.TOGGLE: func(screen: Object, _rest: String) -> bool:
		toggle(screen)
		return true,
	MarketMenu.CLOSE: func(screen: Object, _rest: String) -> bool:
		clear(screen)
		return true,
	MarketMenu.ACT: func(screen: Object, rest: String) -> bool:
		ask(screen, rest)
		return true,
	"war:pick:": func(screen: Object, rest: String) -> bool:
		pick(screen, rest)
		return true,
	"war:more": func(screen: Object, _rest: String) -> bool:
		screen.state.war_more = not bool(screen.state.war_more)
		screen.refresh()
		return true,
	"loan:pick:": func(screen: Object, rest: String) -> bool:
		pick_loan(screen, rest)
		return true,
	"deal:": func(screen: Object, rest: String) -> bool:
		open_deal(screen, rest)
		return true,
	"war:": func(screen: Object, rest: String) -> bool:
		open_war(screen, rest)
		return true,
	"god:": func(screen: Object, rest: String) -> bool:
		god(screen, rest)
		return true,
}


static func press(screen: Object, id: String) -> bool:
	if ROUTES.has(id):
		return bool((ROUTES[id] as Callable).call(screen, ""))
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return bool((ROUTES[token] as Callable).call(screen, id.substr(key.length())))
	return false


static func turn_page(screen: Object, tail: String) -> bool:
	var parts := tail.split(":")
	if parts.size() < 2:
		return false
	var key := str(parts[0])
	var step := str(parts[1])
	var pages: Dictionary = screen.state.market_pages
	var index := int(pages.get(key, 0))
	if step == "prev":
		index = maxi(index - 1, 0)
	elif step == "next":
		index += 1
	pages[key] = index
	screen.state.market_pages = pages
	screen.refresh()
	return true


static func surface(screen: Object) -> String:
	match str(screen.mode):
		"war":
			return "forcewar"
		"deal":
			return "force"
		"transfers":
			return "recall"
	return ""


static func toggle(screen: Object) -> void:
	if str(screen.state.market_menu) != "":
		clear(screen)
		return
	if surface(screen) == "":
		return
	screen.state.market_menu = surface(screen)
	screen.refresh()


static func clear(screen: Object) -> void:
	screen.state.market_menu = ""
	screen.refresh()


static func live_bid(screen: Object, bid_id: String) -> Dictionary:
	if bid_id == "":
		return {}
	var war_id := str(screen.war_id)
	var war := MarketWars.load_war(war_id)
	if war.is_empty() or str(war.get("state", "")) != MarketWars.OPEN:
		return {}
	for row in MarketWars.bids(war_id):
		var bid: Dictionary = row
		if str(bid.get("id", "")) == bid_id and str(bid.get("state", "")) == MarketWars.ACTIVE:
			return bid
	return {}


static func pick(screen: Object, bid_id: String) -> void:
	if bid_id == "" or live_bid(screen, bid_id).is_empty():
		return
	screen.state.war_pick = "" if str(screen.state.war_pick) == bid_id else bid_id
	screen.state.market_menu = ""
	screen.refresh()


static func pick_loan(screen: Object, loan_id: String) -> void:
	if loan_id == "":
		return
	screen.state.loan_pick = "" if str(screen.state.loan_pick) == loan_id else loan_id
	screen.state.market_menu = ""
	screen.refresh()


static func ask(screen: Object, verb: String) -> void:
	var script := ask_copy(screen, verb)
	if script.is_empty():
		return
	screen.state.market_menu = ""
	screen.market_confirm.ask(verb, str(script.get("rest", "")),
		str(script.get("title", "")), str(script.get("body", "")), str(script.get("ok", "")))
	screen.refresh()


static func ask_copy(screen: Object, verb: String) -> Dictionary:
	match verb:
		"forcewar":
			var bid := str(screen.state.war_pick)
			if bid == "" or live_bid(screen, bid).is_empty():
				return {}
			var war := LeagueMarketWarView.war(screen)
			var row := bid_of(war, bid)
			return {"rest": "%s:%s" % [str(screen.war_id), bid], "title": "FORCE THE TRANSFER?",
				"body": "%s joins %s for %s. The seller accepts and the war closes." % [
					str(war.get("player_name", "this player")), str(row.get("buyer_name", "the bidder")),
					MarketCurrency.format(int(row.get("fee", 0)))],
				"ok": "FORCE"}
		"blockwar":
			var war_view := LeagueMarketWarView.war(screen)
			return {"rest": str(screen.war_id), "title": "BLOCK THE WINDOW?",
				"body": "No club may sign %s this window. The war collapses and the player is vetoed for every buyer." \
					% str(war_view.get("player_name", "the player")),
				"ok": "BLOCK"}
		"force":
			var deal := LeagueMarketDealView.deal(screen)
			return {"rest": str(screen.deal_id), "title": "FORCE THE DEAL?",
				"body": "%s signs for %s." % [
					LeagueMarketView.player_name(player_of(deal)),
					LeagueMarketView.club_name(club_of(deal))], "ok": "FORCE"}
		"forceback":
			var sale := LeagueMarketDealView.deal(screen)
			return {"rest": str(screen.deal_id), "title": "FORCE BUY + LOAN BACK?",
				"body": "%s signs for %s and goes straight back to %s on loan." % [
					LeagueMarketView.player_name(player_of(sale)),
					LeagueMarketView.club_name(club_of(sale)),
					LeagueMarketView.club_name(str((sale.get("deal", {}) as Dictionary).get(
						"from_club_id", "")))], "ok": "FORCE"}
		"block":
			return {"rest": str(screen.deal_id), "title": "BLOCK THE DEAL?",
				"body": "The deal is refused and the player stays where he is.", "ok": "BLOCK"}
		"rewrite":
			return {"rest": str(screen.deal_id), "title": "REWRITE THE TERMS?",
				"body": "The deal re-opens on the book's own terms for a fresh answer.",
				"ok": "REWRITE"}
		"recall":
			var loan := loan_of(screen)
			if loan.is_empty():
				return {}
			return {"rest": str(loan.get("id", "")), "title": "RECALL THE LOAN?",
				"body": "%s returns to %s now." % [str(loan.get("player_name", "the player")),
					str(loan.get("parent_name", "his club"))], "ok": "RECALL"}
		"exercise":
			var loan := loan_of(screen)
			if loan.is_empty():
				return {}
			return {"rest": str(loan.get("id", "")), "title": "EXERCISE THE OPTION?",
				"body": "%s makes the transfer permanent." % str(loan.get("loanee_name", "The club")),
				"ok": "EXERCISE"}
	return {}


static func bid_of(war: Dictionary, bid_id: String) -> Dictionary:
	for row in war.get("bids", []):
		if str((row as Dictionary).get("id", "")) == bid_id:
			return row
	return {}


static func loan_of(screen: Object) -> Dictionary:
	var target := str(screen.state.loan_pick)
	if target == "":
		return {}
	for row in LeagueMarketView.hub(screen).get("loans", []):
		if str((row as Dictionary).get("id", "")) == target:
			return row
	return {}


static func player_of(deal: Dictionary) -> String:
	return str((deal.get("deal", {}) as Dictionary).get("player_id", ""))


static func club_of(deal: Dictionary) -> String:
	return str((deal.get("deal", {}) as Dictionary).get("to_club_id", ""))


static func open_war(screen: Object, war_id: String) -> void:
	if war_id == "":
		return
	screen.war_id = war_id
	screen.state.clear_market()
	LeagueDoors.go(screen, screen.MODE_WAR)
	screen.refresh()


static func open_deal(screen: Object, deal_id: String) -> void:
	if deal_id == "details" or deal_id == "trail":
		var deal := MarketDealRecords.load(str(screen.deal_id))
		MarketDealCopy.toggle_panel(screen, str(deal.get("state", "")), deal_id)
		screen.refresh()
		return
	if deal_id == "":
		return
	MarketDealCopy.clear_panels(screen)
	screen.deal_id = deal_id
	screen.state.clear_market()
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
		"forceback":
			out = MarketLoanBack.force(deal_id, date)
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
