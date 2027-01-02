class_name LeagueMarketDealView
extends RefCounted


static func deal(screen: Object) -> Dictionary:
	var deal_id := str(screen.deal_id)
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"empty": true, "deal_id": deal_id, "touch": bool(screen.touch),
			"date": LeagueMarketView.date(screen), "notice": ""}
	var day := LeagueMarketView.date(screen)
	var state := str(deal.get("state", ""))
	var signed := state == MarketDealRecords.SIGNED
	var mode: Dictionary = {"sealed": true} if signed else {}
	var buyer := str(deal.get("to_club_id", ""))
	var buyer_club := MarketDealRules.club_row(buyer)
	var window: Dictionary = MarketWindows.state(day, MarketWindows.country_of_club(buyer_club)) \
		if not buyer_club.is_empty() else {"open": true, "opens_on": "", "closes_on": ""}
	var free := MarketDealRules.is_free_agent(deal)
	var reason := str(deal.get("reason", ""))
	var checks := _checks(deal, day, mode, free, signed, reason)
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
	var raw := str(deal.get("rationale", ""))
	if not MarketRationaleCopy.valid(raw):
		raw = ""
	var buyer_name := LeagueMarketView.club_name(buyer)
	var deal_fee := int(deal.get("fee", 0))
	var compact := MarketRationaleCopy.compact(raw, buyer_name, deal_fee)
	var pricing_reasons := MarketRationaleCopy.pricing_reason_line(raw, true)
	var player_subtitle := _player_subtitle(raw, player_id)
	var view := {
		"empty": false, "deal_id": deal_id, "deal": deal, "date": day,
		"state": state, "god": str(deal.get("god", "")),
		"kind": str(deal.get("kind", "")),
		"reason": reason, "checks": checks,
		"timeline": MarketDealRecords.events(deal_id), "window": window,
		"free_agent": free, "touch": bool(screen.touch),
		"player_id": player_id, "player_name": LeagueMarketView.player_name(player_id),
		"player_subtitle": player_subtitle,
		"from_id": from_id, "from_name": LeagueMarketView.club_name(from_id), "to_id": buyer,
		"to_name": buyer_name,
		"from_country": EntityLabel.club_country(from_id),
		"to_country": EntityLabel.club_country(buyer),
		"fee_text": MarketCurrency.format(int(deal.get("fee", 0))),
		"wage_text": MarketWages.weekly(int(deal.get("wage", 0))),
		"agent_text": MarketCurrency.format(int(deal.get("agent_fee", 0))),
		"bonus_text": MarketCurrency.format(int(deal.get("signing_bonus", 0))),
		"sell_on_text": "%d%%" % int(round(float(deal.get("sell_on", 0.0)) * 100.0)),
		"loan_back_text": MarketDealCopy.loan_back(MarketLoanBack.of_deal(deal_id),
			LeagueMarketView.club_name(from_id)),
		"years": int(deal.get("years", 1)),
		"clears_on": str(deal.get("clears_on", "")),
		"details": bool(panels.get("details", false)),
		"trail": bool(panels.get("trail", false)),
		"rationale": compact, "rationale_raw": raw,
		"rationale_open": bool(panels.get("rationale", false)),
		"briefing_rationale": "Why %s moved: %s." % [buyer_name, compact] \
			if compact != "" else "",
		"briefing_pricing": "Seller pricing: %s." % pricing_reasons \
			if pricing_reasons != "" else "",
		"notice": LeagueMarketNotice.current(screen, day),
	}
	view["can_act"] = LeagueDealSheet.can_show_strip(view)
	view["briefing"] = MarketDealCopy.briefing(view)
	view["news"] = _related_news(screen, deal_id, str(deal.get("war_id", "")))
	return view


static func _checks(deal: Dictionary, day: String, mode: Dictionary, free: bool,
		signed: bool, reason: String) -> Array:
	var checks: Array = []
	for name in MarketDealRules.ORDER:
		if name == "window" and free and not signed:
			checks.append({"name": "window", "ok": true, "code": "ok",
				"detail": "free agent", "warning": false})
			continue
		var verdict := MarketDealRules.check(str(name), deal, day, mode)
		var warning: bool = signed and str(name) == "list" and reason == MarketDealRules.LIST
		checks.append({"name": str(name), "ok": bool(verdict.get("ok", false)),
			"code": str(verdict.get("code", "")), "detail": str(verdict.get("detail", "")),
			"warning": warning})
	return checks


static func _player_subtitle(raw: String, player_id: String) -> String:
	var subtitle := MarketRationaleCopy.subtitle(raw)
	if subtitle == "":
		subtitle = MarketRationaleCopy.subtitle(DevelopmentView.card(player_id))
	return subtitle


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


static func _related_news(screen: Object, deal_id: String, war_id: String) -> Array:
	var save: LeagueSave = LeagueSave.current
	var raw: Variant = screen.season
	if raw is LeagueSeason:
		save = (raw as LeagueSeason).save
	if save == null:
		return []
	return NewsQuery.for_deal(save, deal_id, war_id)
