class_name LeagueMarketDoors
extends RefCounted

const ACTION_AUTHORITY := {
	"transfer:news": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"transfer:networks": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"networks:filter:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"tpage:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"war:pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"war:more": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"loan:pick:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"deal:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"war:rationale:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"war:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"market:act:force": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},
	"market:act:forceback": {"category": "god", "scope": "world", "sim_entry": ["MarketLoanBack.force"], "god_coupled": false},
	"market:act:block": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.block"], "god_coupled": false},
	"market:act:rewrite": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.rewrite"], "god_coupled": false},
	"market:act:forcewar": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.force"], "god_coupled": false},
	"market:act:blockwar": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.block"], "god_coupled": false},
	"market:act:recall": {"category": "manager", "scope": "loan_parent", "sim_entry": ["MarketLoans.recall"], "god_coupled": true},
	"market:act:exercise": {"category": "manager", "scope": "loan_loanee", "sim_entry": ["MarketLoans.exercise_option"], "god_coupled": false},
	"god:force:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.force"], "god_coupled": false},
	"god:forceback:": {"category": "god", "scope": "world", "sim_entry": ["MarketLoanBack.force"], "god_coupled": false},
	"god:block:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.block"], "god_coupled": false},
	"god:rewrite:": {"category": "god", "scope": "world", "sim_entry": ["MarketDeals.rewrite"], "god_coupled": false},
	"god:forcewar:": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.force"], "god_coupled": false},
	"god:blockwar:": {"category": "god", "scope": "world", "sim_entry": ["MarketWars.block"], "god_coupled": false},
	"god:recall:": {"category": "manager", "scope": "loan_parent", "sim_entry": ["MarketLoans.recall"], "god_coupled": true},
	"god:exercise:": {"category": "manager", "scope": "loan_loanee", "sim_entry": ["MarketLoans.exercise_option"], "god_coupled": false},
}



static var ROUTES := {
	"transfer:news": func(screen: Object, _rest: String) -> bool:
		return LeagueNewsDoors.open_hub(screen, {"category": "transfers"}),
	"transfer:networks": func(screen: Object, _rest: String) -> bool:
		LeagueDoors.go(screen, screen.MODE_NETWORKS)
		screen.refresh()
		return true,
	"networks:filter:": func(screen: Object, rest: String) -> bool:
		set_filter(screen, rest)
		return true,
	"tpage:": func(screen: Object, rest: String) -> bool:
		return turn_page(screen, rest),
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
	"war:rationale:": func(screen: Object, rest: String) -> bool:
		toggle_war_rationale(screen, rest)
		return true,
	"war:": func(screen: Object, rest: String) -> bool:
		open_war(screen, rest)
		return true,
	"god:": func(screen: Object, rest: String) -> bool:
		god(screen, rest)
		return true,
}


static func press(screen: Object, id: String) -> bool:
	return DoorRoutes.press(ROUTES, screen, id)


static func set_filter(screen: Object, value: String) -> void:
	var filter := value if LeagueNetworksView.FILTERS.has(value) else "all"
	screen.set_meta("networks_filter", filter)
	screen.state.market_pages["networks"] = 0
	screen.refresh()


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
	if key == "loans":
		screen.state.loan_pick = ""
	LeagueMarketNotice.clear(screen)
	screen.refresh()
	return true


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
	var rationale := str(screen.state.war_rationale)
	if rationale != "" and rationale != bid_id:
		screen.state.war_rationale = ""
	LeagueMarketNotice.clear(screen)
	screen.refresh()
	if str(screen.state.war_pick) != "":
		LeagueMarketScroll.reveal(screen, "war:pick:" + bid_id)


static func pick_loan(screen: Object, loan_id: String) -> void:
	if loan_id == "":
		return
	screen.state.loan_pick = "" if str(screen.state.loan_pick) == loan_id else loan_id
	LeagueMarketNotice.clear(screen)
	screen.refresh()
	if str(screen.state.loan_pick) != "":
		LeagueMarketScroll.reveal(screen, "loan:pick:" + loan_id)


static func ask(screen: Object, verb: String) -> void:
	if not enabled(screen, verb):
		return
	var script := ask_copy(screen, verb)
	if script.is_empty():
		return
	LeagueMarketNotice.clear(screen)
	screen.market_confirm.ask(verb, str(script.get("rest", "")),
		str(script.get("title", "")), str(script.get("body", "")), str(script.get("ok", "")))
	screen.refresh()


static func enabled(screen: Object, verb: String) -> bool:
	match verb:
		"forcewar":
			var war := LeagueMarketWarView.war(screen)
			return bool(war.get("can_act", false)) and str(war.get("pick", "")) != ""
		"blockwar":
			return bool(LeagueMarketWarView.war(screen).get("can_act", false))
		"force", "forceback", "block", "rewrite":
			return LeagueDealSheet.verb_enabled(LeagueMarketDealView.deal(screen), verb)
		"recall":
			var loan := loan_of(screen)
			return not loan.is_empty() and bool(loan.get("can_recall", false))
		"exercise":
			var loan := loan_of(screen)
			return not loan.is_empty() and bool(loan.get("can_exercise", false))
	return false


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


static func toggle_war_rationale(screen: Object, key: String) -> void:
	if key == "":
		return
	screen.state.war_rationale = "" if str(screen.state.war_rationale) == key else key
	LeagueMarketNotice.clear(screen)
	screen.refresh()
	if str(screen.state.war_rationale) != "":
		LeagueMarketScroll.reveal(screen, "war:rationale:" + key)


static func open_war(screen: Object, war_id: String) -> void:
	if war_id == "":
		return
	screen.war_id = war_id
	screen.state.clear_market()
	LeagueDoors.go(screen, screen.MODE_WAR)
	screen.refresh()


static func open_deal(screen: Object, deal_id: String) -> void:
	if deal_id == "details" or deal_id == "trail" or deal_id == "rationale":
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
	var before_loan := {}
	if verb == "recall" or verb == "exercise":
		before_loan = _loan_row(screen, deal_id)
	LeagueMarketNotice.clear(screen)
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
			if str(out.get("state", "")) == MarketLoanRecords.RETURNED:
				screen.state.loan_pick = ""
		"exercise":
			out = MarketLoans.exercise_option(deal_id, date)
			if str(out.get("state", "")) == MarketLoanRecords.CONVERTED:
				screen.state.loan_pick = ""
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
	_settle_notice(screen, verb, deal_id, out, before_loan, date)
	if not out.is_empty():
		screen.market_view = "%s:%s" % [str(out.get("state", "")), str(out.get("reason", ""))]
	screen.refresh()


static func _settle_notice(screen: Object, verb: String, target: String, out: Dictionary,
		before_loan: Dictionary, date: String) -> void:
	if out.is_empty():
		return
	var ok := bool(out.get("ok", false))
	if verb == "recall":
		if str(out.get("state", "")) == MarketLoanRecords.RETURNED:
			LeagueMarketNotice.record(screen, _recall_done(before_loan), date)
		elif not ok:
			LeagueMarketNotice.record(screen, _not_done(out), date)
		return
	if verb == "exercise":
		if not ok:
			LeagueMarketNotice.record(screen, _not_done(out), date)
		return
	if verb == "forcewar" or verb == "blockwar":
		if ok:
			return
		var war_id := _war_of(target)
		if str(MarketWarRecords.load(war_id).get("state", "")) == MarketWars.OPEN:
			if verb == "forcewar":
				screen.state.war_pick = ""
			LeagueMarketNotice.record(screen, _not_done(out), date)
		return
	if not ok and str(out.get("state", "")) == "":
		LeagueMarketNotice.record(screen, _not_done(out), date)


static func _war_of(target: String) -> String:
	var cut := target.find(":bid:")
	return target.substr(0, cut) if cut > 0 else target


static func _not_done(out: Dictionary) -> String:
	return "NOT DONE · %s" % MarketDealCopy.refusal(str(out.get("reason", "")))


static func _recall_done(loan: Dictionary) -> String:
	var player := str(loan.get("player_name", "THE PLAYER")).to_upper()
	var club := str(loan.get("parent_name", "HIS CLUB")).to_upper()
	return "DONE · %s IS BACK AT %s" % [player, club]


static func _loan_row(screen: Object, loan_id: String) -> Dictionary:
	for row in LeagueMarketView.hub(screen).get("loans", []):
		if str((row as Dictionary).get("id", "")) == loan_id:
			return row
	return {}


static func rewrite_terms(deal_id: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {}
	return {"fee": int(deal.get("fee", 0)), "wage": int(deal.get("wage", 0)),
		"signing_bonus": int(deal.get("signing_bonus", 0)),
		"agent_fee": int(deal.get("agent_fee", 0)), "years": int(deal.get("years", 1)),
		"sell_on": float(deal.get("sell_on", 0.0)), "kind": str(deal.get("kind", "permanent"))}
