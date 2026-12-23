class_name LeagueMarketView
extends RefCounted


const TOP_BIDS := 3
const NEWS_HUB_PAGE := 8
const LOAN_PAGE := 12
const FREE_PAGE := 8
const MOVER_PAGE := 6
const WAR_PAGE := 8
const LINK_PAGE := 6
const WIDE := 500


static func starred(screen: Object) -> Dictionary:
	if screen == null or screen.season == null or screen.season.record == null:
		return {}
	return MarketPin.starred_set(screen.season.record.player_interest.list())


static func band(screen: Object, key: String, rows: Array, page_size: int,
		id_key: String = "player_id", marks: Variant = null) -> Dictionary:
	var pinned_marks: Dictionary = starred(screen) if marks == null else marks
	var pinned: Array = MarketPin.partition(rows, pinned_marks, id_key)
	var page_map: Dictionary = screen.state.market_pages
	var index := int(page_map.get(key, 0))
	var out := MarketPin.page(pinned, index, page_size)
	out["key"] = key
	out["starred"] = pinned_marks
	out["page_size"] = page_size
	return out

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
	var marks := starred(screen)
	var news := band(screen, "news", MarketNews.feed(index, WIDE), NEWS_HUB_PAGE,
		"player_id", marks)
	var loans := band(screen, "loans", all_loans(), LOAN_PAGE, "player_id", marks)
	var agents := band(screen, "free", free_agents(WIDE), FREE_PAGE, "id", marks)
	var movers_page := band(screen, "movers", movers(index, WIDE), MOVER_PAGE, "player_id", marks)
	var war_page := band(screen, "wars", wars(index, WIDE), WAR_PAGE, "player_id", marks)
	var recent_page := band(screen, "recent_wars", recent_wars(index, day, 7), WAR_PAGE,
		"player_id", marks)
	var links_page := band(screen, "links", ClubLinkFlows.networks(), LINK_PAGE, "hub_id", marks)
	return {
		"date": day, "season_index": index, "windows": windows, "any_open": open_one,
		"news": news["rows"], "news_page": news,
		"free_agents": agents["rows"], "free_page": agents,
		"movers": movers_page["rows"], "movers_page": movers_page,
		"wars": war_page["rows"], "wars_page": war_page,
		"recent_wars": recent_page["rows"], "recent_page": recent_page,
		"loans": loans["rows"], "loans_page": loans,
		"pipelines": links_page["rows"], "pipelines_page": links_page,
		"corridors": ClubLinkFlows.corridors(index, 4),
		"touch": bool(screen.touch), "deal": "",
		"menu": str(screen.state.market_menu), "loan_pick": str(screen.state.loan_pick),
	}


static func all_loans() -> Array:
	if not MarketLoans.available():
		return []
	var records := MarketLoanRecords.all_active()
	var players: Array = []
	var clubs: Array = []
	for row in records:
		players.append(str(row.get("player_id", "")))
		clubs.append(str(row.get("parent_club_id", "")))
		clubs.append(str(row.get("loanee_club_id", "")))
	PLRepository.shared().player_names_by_ids(players)
	PLRepository.shared().club_names_by_ids(clubs)
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["parent_name"] = club_name(str(row.get("parent_club_id", "")))
		item["loanee_name"] = club_name(str(row.get("loanee_club_id", "")))
		item["loanee_country"] = EntityLabel.club_country(str(row.get("loanee_club_id", "")))
		item["parent_country"] = EntityLabel.club_country(str(row.get("parent_club_id", "")))
		item["can_recall"] = str(row.get("option_kind", "none")) != "obligation"
		item["can_exercise"] = str(row.get("option_kind", "none")) == "option"
		item["exercise_deal"] = str(row.get("deal_id", "")) if str(
			row.get("status", "")) == MarketLoanRecords.CONVERTED else ""
		out.append(item)
	return out


static func wars(index: int, limit: int) -> Array:
	if not MarketWars.available():
		return []
	var records := MarketWarRecords.open_board(index, limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("from_club_id", "")))
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["lead"] = int(row.get("lead", 0))
		item["bidders"] = int(row.get("bidders", 0))
		item["seller_country"] = EntityLabel.club_country(str(row.get("from_club_id", "")))
		out.append(item)
	return out


static func recent_wars(index: int, day: String, days: int) -> Array:
	if not MarketWars.available() or day == "":
		return []
	var since := FixtureCalendar.add_days(day, -maxi(days, 1))
	return MarketWarRecords.recent_board(index, since, 8)


static func war(screen: Object) -> Dictionary:
	var war_id := str(screen.war_id)
	var war := MarketWars.load_war(war_id)
	if war.is_empty():
		return {"empty": true, "war_id": war_id, "touch": bool(screen.touch),
			"date": date(screen)}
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
	var picked := str(screen.state.war_pick)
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
	var fee := int(winner.get("fee", 0)) if state == MarketWars.SETTLED else 0
	var deal_id := str(war.get("winner_deal_id", "")) if state == MarketWars.SETTLED else ""
	var kind := MarketWarView.outcome_kind(state)
	var seller := str(war.get("from_club_id", ""))
	var player := str(war.get("player_id", ""))
	var shown_name := player_name(player)
	return {
		"empty": false, "war_id": war_id, "war": war, "date": date(screen),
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
		"seller_id": seller, "seller_name": club_name(seller),
		"seller_country": EntityLabel.club_country(seller),
		"ask": ask, "sole_bidder": state == MarketWars.OPEN and live == 1,
		"closes_on": str(war.get("closes_on", "")), "opens_on": str(war.get("opens_on", "")),
		"can_act": state == MarketWars.OPEN,
		"touch": bool(screen.touch),
		"pick": picked,
		"more": bool(screen.state.war_more),
		"menu": str(screen.state.market_menu),
	}


static func bid_row(bid: Dictionary, rank: int, lead: bool, live: bool,
		max_fee: int) -> Dictionary:
	var buyer := str(bid.get("buyer_id", ""))
	var fee := int(bid.get("fee", 0))
	var score := float(bid.get("seller_score", 0.0))
	var fee_norm: float = clampf(float(fee) / maxf(float(max_fee), 1.0), 0.0, 1.0)
	return {
		"id": str(bid.get("id", "")), "state": str(bid.get("state", "")),
		"buyer_id": buyer, "buyer_name": club_name(buyer),
		"buyer_country": EntityLabel.club_country(buyer),
		"fee": fee, "score": score, "rank": rank, "lead": lead, "live": live,
		"weight": fee_norm,
	}


static func news(screen: Object) -> Dictionary:
	var index := season_index(screen)
	var page := band(screen, "feed", MarketNews.feed(index, WIDE), 25)
	return {"date": date(screen), "feed": page["rows"], "page": page,
		"count": MarketNews.count(index), "touch": bool(screen.touch)}


static func deal(screen: Object) -> Dictionary:
	var deal_id := str(screen.deal_id)
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"empty": true, "deal_id": deal_id, "touch": bool(screen.touch),
			"date": date(screen)}
	var day := date(screen)
	var state := str(deal.get("state", ""))
	var signed := state == MarketDealRecords.SIGNED
	var mode := {"sealed": true} if signed else {}
	var buyer := str(deal.get("to_club_id", ""))
	var buyer_club := MarketDealRules.club_row(buyer)
	var window := MarketWindows.state(day, MarketWindows.country_of_club(buyer_club)) \
		if not buyer_club.is_empty() else {"open": true, "opens_on": "", "closes_on": ""}
	var free := MarketDealRules.is_free_agent(deal)
	var reason := str(deal.get("reason", ""))
	var checks: Array = []
	for name in MarketDealRules.ORDER:
		if name == "window" and free and not signed:
			checks.append({"name": "window", "ok": true, "code": "ok",
				"detail": "free agent", "warning": false})
			continue
		var verdict := MarketDealRules.check(str(name), deal, day, mode)
		var warning := signed and str(name) == "list" and reason == MarketDealRules.LIST
		checks.append({"name": str(name), "ok": bool(verdict.get("ok", false)),
			"code": str(verdict.get("code", "")), "detail": str(verdict.get("detail", "")),
			"warning": warning})
	var cup_tied := _cup_tied_note(deal)
	if cup_tied != "":
		checks.append({"name": MarketDealCopy.REASON_CUP_TIED, "ok": true,
			"code": MarketDealCopy.REASON_CUP_TIED, "detail": cup_tied, "warning": true})
	var permit := _permit_preview(deal)
	if not permit.is_empty():
		permit["warning"] = true
		checks.append(permit)
	var from_id := str(deal.get("from_club_id", ""))
	var player_id := str(deal.get("player_id", ""))
	var panels := MarketDealCopy.session_panels(screen, state)
	var view := {
		"empty": false, "deal_id": deal_id, "deal": deal, "date": day,
		"state": state, "god": str(deal.get("god", "")),
		"reason": reason, "checks": checks,
		"timeline": MarketDealRecords.events(deal_id), "window": window,
		"free_agent": free, "touch": bool(screen.touch),
		"player_id": player_id, "player_name": player_name(player_id),
		"from_id": from_id, "from_name": club_name(from_id), "to_id": buyer,
		"to_name": club_name(buyer),
		"from_country": EntityLabel.club_country(from_id),
		"to_country": EntityLabel.club_country(buyer),
		"fee_text": MarketCurrency.format(int(deal.get("fee", 0))),
		"wage_text": MarketWages.weekly(int(deal.get("wage", 0))),
		"agent_text": MarketCurrency.format(int(deal.get("agent_fee", 0))),
		"bonus_text": MarketCurrency.format(int(deal.get("signing_bonus", 0))),
		"sell_on_text": "%d%%" % int(round(float(deal.get("sell_on", 0.0)) * 100.0)),
		"loan_back_text": MarketDealCopy.loan_back(MarketLoanBack.of_deal(deal_id), club_name(from_id)),
		"years": int(deal.get("years", 1)),
		"clears_on": str(deal.get("clears_on", "")),
		"details": bool(panels.get("details", false)),
		"trail": bool(panels.get("trail", false)),
		"menu": str(screen.state.market_menu),
		"can_act": not signed and (bool(window.get("open", false)) or free),
	}
	view["briefing"] = MarketDealCopy.briefing(view)
	return view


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
	var records := MarketDealRecords.free_agents(limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("last_club", "")))
	PLRepository.shared().club_names_by_ids(clubs)
	var out: Array = []
	for row in records:
		out.append({"id": str(row["id"]), "name": str(row.get("name", "")),
			"pos": str(row.get("pos", "")), "ovr": int(row.get("ovr", 0)),
			"last_club": club_name(str(row.get("last_club", "")))})
	return out


static func movers(index: int, limit: int) -> Array:
	var records := MarketDealRecords.signed_movers(index, limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("to_club_id", "")))
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["to_country"] = EntityLabel.club_country(str(row.get("to_club_id", "")))
		out.append(item)
	return out


static func player_name(player_id: String) -> String:
	if player_id == "":
		return "A PLAYER"
	var found := PLRepository.shared().player_name(player_id)
	return found if found != "" else player_id


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id
