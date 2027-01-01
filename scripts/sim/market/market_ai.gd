class_name MarketAi
extends RefCounted


const PROSPECT_SEVERITY := 0.5


static func run_day(save: LeagueSave, day: String) -> Dictionary:
	var out := {"signed": 0, "failed": 0, "cleared": 0, "wars_opened": 0, "joins": 0,
		"skipped": 0}
	if save == null or day == "" or not MarketDeals.available():
		return out
	MarketWars.due(save, day)
	out["cleared"] = resolve_clearances(day)
	if not MarketWindows.any_open(day):
		return out
	var seed_value := _seed(save)
	var rate := MarketRules.number("ai", "deals_per_club_day", 0.028)
	if rate <= 0.0:
		return out
	for club_id in MarketTick.clubs():
		if _unit(seed_value, day, club_id, 1) >= rate:
			continue
		var verdict := _attempt(save, day, club_id, seed_value)
		var action := str(verdict.get("action", ""))
		if action == "opened":
			out["wars_opened"] = int(out["wars_opened"]) + 1
		elif action == "joined":
			out["joins"] = int(out["joins"]) + 1
		elif action == "skipped":
			out["skipped"] = int(out["skipped"]) + 1
		elif str(verdict.get("state", "")) == MarketDealRecords.SIGNED:
			out["signed"] = int(out["signed"]) + 1
		elif str(verdict.get("state", "")) != "":
			out["failed"] = int(out["failed"]) + 1
	return out


static func resolve_clearances(day: String) -> int:
	var cleared := 0
	for row in PLDatabase.rows(
			"SELECT id FROM deal WHERE state = 'clearance_pending' AND clears_on <= ? "
			+ "ORDER BY clears_on, id;", [day]):
		var out := MarketDeals.resolve_clearance(str(row.get("id", "")), day, {})
		if str(out.get("state", "")) == MarketDealRecords.SIGNED:
			cleared += 1
	return cleared


static func _attempt(save: LeagueSave, day: String, club_id: String, seed_value: int) -> Dictionary:
	var buyer := MarketDealRules.club_row(club_id)
	if buyer.is_empty():
		return {}
	var country := MarketWindows.country_of_club(buyer)
	if country == "" or not bool(MarketWindows.state(day, country).get("open", false)):
		return {}
	var profile := MarketNeeds.profile(club_id)
	if MarketProspects.wants(club_id, seed_value, day):
		var prospect := _prospect(save, day, club_id, int(profile.get("median", 0)), seed_value)
		if not prospect.is_empty():
			return prospect
	var wants := MarketNeeds.wants(profile)
	if wants.is_empty():
		return {}
	var want: Dictionary = wants[0]
	var group := str(want.get("group", ""))
	var severity_value := float(want.get("severity", 0.0))
	var competition_id := str(buyer.get("competition_id", ""))
	if MarketRepair.over(club_id, competition_id):
		MarketRepair.repair(club_id, competition_id, day)
	var budget := MarketNeeds.budget(club_id)
	if budget <= 0:
		return {}
	var ceiling_ovr := _ceiling_ovr(profile, group)
	var pick := _pick_from(MarketShortlist.candidates(save, day, club_id, group, ceiling_ovr),
		day, club_id, budget, severity_value, MarketRationale.SQUAD_DEPTH, seed_value)
	if pick.is_empty():
		return {}
	var track := MarketRationale.shortlist_track(profile, group, bool(pick.get("willing", false)))
	return _deal(save, day, club_id, pick, severity_value, budget, seed_value, track)


static func _accept_shed_offer(club_id: String, _day: String) -> void:
	var marked := MarketRepairMarks.shed_marked(club_id)
	var ids: Array = marked.keys()
	var at_by_id := {}
	for row in PLDatabase.select_in("SELECT id, club_id FROM player WHERE", "id", ids):
		at_by_id[str(row.get("id", ""))] = str(row.get("club_id", ""))
	for player_id in ids:
		var at := str(at_by_id.get(str(player_id), ""))
		if at != club_id:
			MarketRepairMarks.unmark_available(str(player_id))


static func _prospect(save: LeagueSave, day: String, club_id: String, median: int,
		seed_value: int) -> Dictionary:
	var budget := MarketNeeds.budget(club_id)
	if budget <= 0:
		return {}
	var pick := _pick_from(MarketProspects.candidates(day, club_id, median, seed_value), day,
		club_id, budget, PROSPECT_SEVERITY, MarketRationale.PROSPECT, seed_value)
	if pick.is_empty():
		return {}
	return _deal(save, day, club_id, pick, PROSPECT_SEVERITY, budget, seed_value,
		MarketRationale.PROSPECT)


static func _pick_from(wanted: Array, day: String, club_id: String, budget: int,
		severity_value: float = -1.0, track: String = "", seed_value: int = 0) -> Dictionary:
	var marks := _marked_everywhere()
	wanted.sort_custom(func(a, b):
		var mark_a := 0 if marks.has(str(a)) else 1
		var mark_b := 0 if marks.has(str(b)) else 1
		return mark_a < mark_b)
	var room := MarketAustralia.room_of(club_id)
	for player_id in wanted:
		var player := PLRepository.shared().player(str(player_id))
		if player.is_empty():
			continue
		var seller := str(player.get("club_id", ""))
		if seller == "" or seller == club_id:
			continue
		if not MarketLoanRecords.active_for(str(player_id)).is_empty():
			continue
		var contract := MarketDealRecords.active_contract(str(player_id))
		var pot := MarketShortlist.potential_of(str(player_id))
		if pot <= 0:
			pot = DevelopmentView.potential(str(player_id), int(player.get("ovr", 0)))
		var breakdown := MarketValuation.breakdown(player, contract, day, pot)
		var worth := int(breakdown.get("value", 0))
		if worth <= 0 or worth > int(float(budget) * 1.2):
			continue
		if not MarketAustralia.admissible(room, str(player_id), player,
				int(contract.get("wage", 0))):
			continue
		var willing := marks.has(str(player_id))
		if severity_value >= 0.0 and not _landable(str(player_id), player, seller, worth,
				willing, pot, budget, severity_value, track, club_id, day, seed_value):
			continue
		return {
			"player": player, "player_id": str(player_id), "seller": seller,
			"contract": contract, "value": worth,
			"base_value": int(breakdown.get("base_value", worth)), "potential": pot,
			"willing": willing,
		}
	return {}


static func _landable(player_id: String, player: Dictionary, seller: String, worth: int,
		willing: bool, pot: int, budget: int, severity_value: float, track: String,
		club_id: String, day: String, seed_value: int) -> bool:
	var pricing := MarketSellerPricing.evaluate(player, seller, club_id, worth, willing, pot)
	var clause := MarketAttribution.release_clause(player_id)
	var fee := _opening_fee(player_id, worth, budget, severity_value, day, seed_value)
	var gated := _agreed_fee(fee, clause,
		clause > 0 and _rival_at_clause(player_id, club_id, clause), willing, pricing, budget,
		severity_value, track, club_id, seller)
	return not gated.is_empty()


static func _opening_fee(player_id: String, worth: int, budget: int, severity_value: float,
		day: String, seed_value: int) -> int:
	var bid_mult := 0.94 + 0.16 * _unit(seed_value, day, player_id, 2)
	var ceiling := MarketNeeds.need_ceiling(severity_value)
	var fee := int(round(float(worth) * minf(bid_mult, ceiling)))
	return mini(fee, int(float(budget) * 0.85))


static func _marked_everywhere() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("market_shed"):
		return out
	for row in PLDatabase.rows("SELECT player_id FROM market_shed;"):
		out[str(row.get("player_id", ""))] = true
	return out


static func _deal(save: LeagueSave, day: String, club_id: String, pick: Dictionary,
		severity_value: float, budget: int, seed_value: int,
		track: String = MarketRationale.SQUAD_DEPTH) -> Dictionary:
	var player: Dictionary = pick["player"]
	var player_id := str(pick["player_id"])
	var seller := str(pick["seller"])
	var worth := int(pick["value"])
	var base_value := int(pick.get("base_value", worth))
	var contract: Dictionary = pick["contract"]
	var pot := int(pick.get("potential", 0))
	if pot <= 0:
		pot = MarketSellerPricing.resolve_potential(player, -1)
	var willing := bool(pick.get("willing", false))
	var pricing := MarketSellerPricing.evaluate(player, seller, club_id, worth, willing, pot)
	var factors: Array = pricing.get("factors", [])
	var refusal_floor := int(pricing.get("refusal_floor", 0))
	var fee := _opening_fee(player_id, worth, budget, severity_value, day, seed_value)
	var clause := MarketAttribution.release_clause(player_id)
	var gated := _agreed_fee(fee, clause,
		clause > 0 and _rival_at_clause(player_id, club_id, clause), willing, pricing, budget,
		severity_value, track, club_id, seller)
	if gated.is_empty():
		return {}
	var clause_capped := bool(gated.get("capped", false))
	fee = int(gated.get("fee", fee))
	var current_wage := int(contract.get("wage", 0))
	var wage := MarketValuation.weekly_wage(base_value, current_wage)
	var room := MarketDealRules.wage_headroom(club_id, player_id)
	if room >= 0:
		var step := maxi(MarketRules.count("wage", "round_to", 10), 1)
		wage = mini(wage, (room / 52) / step * step)
	if wage < MarketRules.count("deal", "wage_min", 1):
		return {}
	if current_wage > 0 and wage < current_wage:
		if not MarketAttribution.clause_met(player_id, fee) and not willing:
			return {}
	var terms := {
		"kind": MarketDeals.PERMANENT, "fee": fee, "wage": wage,
		"years": _years(seed_value, day, player_id),
		"agent_fee": int(round(float(fee) * 0.05)), "signing_bonus": 0,
		"sell_on": MarketPipeline.sell_on(seller, club_id, player, seed_value, day),
		"clause_met": 1 if MarketAttribution.clause_met(player_id, fee) else 0,
		"loan_back": MarketLoanBack.wants(player, seller, club_id),
	}
	if not _consents(day, club_id, player, current_wage, wage, seed_value):
		return {}
	var breakdown := MarketValuation.breakdown(player, contract, day, pot)
	terms["rationale"] = MarketRationale.build(track, club_id, player_id, day, fee, wage,
		{"release_clause": clause, "clause_capped": clause_capped,
			"ask": int(pricing.get("ask", 0)),
			"pricing": {
				"base_value": int(breakdown.get("base_value", base_value)),
				"potential_mult": float(breakdown.get("potential_mult", 1.0)),
				"ask_mult": float(pricing.get("ask_mult", 0.0)), "refusal_floor": refusal_floor,
				"factors": factors,
			}})
	terms["ai"] = true
	if MarketWarMatrix.meaningful(terms, club_id, player_id):
		var war := MarketWars.open(save, club_id, player_id, terms, day)
		var action := str(war.get("action", ""))
		if not bool(war.get("ok", false)):
			action = "skipped"
		return {"war": str(war.get("war", "")), "state": "war", "action": action,
			"reason": str(war.get("reason", ""))}
	var opened := MarketDeals.propose(save, seller, club_id, player_id, terms, day)
	var deal_id := str(opened.get("deal", ""))
	if deal_id == "":
		return {}
	var agreed := MarketDeals.agree(deal_id, day, {})
	if str(agreed.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		_forget(seller, club_id)
		return {"deal": deal_id, "state": MarketDealRecords.CLEARANCE_PENDING}
	if not bool(agreed.get("ok", false)):
		return {"deal": deal_id, "state": MarketDealRecords.FAILED}
	var done := MarketDeals.seal(deal_id, day, {})
	_forget(seller, club_id)
	return done


static func _rival_at_clause(player_id: String, club_id: String, clause: int) -> bool:
	var war := MarketWars.live_for(player_id)
	if war.is_empty():
		return false
	for raw in MarketWars.bids(str(war.get("id", "")), true):
		var bid: Dictionary = raw
		if str(bid.get("buyer_id", "")) == club_id:
			continue
		if int(bid.get("fee", 0)) >= clause:
			return true
	return false


static func _agreed_fee(fee: int, clause: int, rival_at_clause: bool, willing: bool,
		pricing: Dictionary, budget: int, severity_value: float, track: String,
		club_id: String, seller: String) -> Dictionary:
	var factors: Array = pricing.get("factors", [])
	var refusal_floor := int(pricing.get("refusal_floor", 0))
	var capped := false
	if clause > 0 and fee >= clause:
		if not rival_at_clause and fee > clause:
			fee = clause
			capped = true
	elif not willing and fee < refusal_floor:
		if factors.is_empty():
			return {}
		if not _overpay_allowed(pricing, budget, severity_value, track, club_id, seller):
			return {}
		fee = refusal_floor
		if clause > 0 and not rival_at_clause and fee > clause:
			fee = clause
			capped = true
	if fee < MarketRules.count("deal", "fee_min", 0):
		return {}
	return {"fee": fee, "capped": capped}


static func _overpay_allowed(pricing: Dictionary, budget: int, severity_value: float,
		track: String, club_id: String, seller: String) -> bool:
	if float(pricing.get("refusal_mult", 0.0)) \
			> MarketRules.number("seller_pricing", "overpay_cap", 1.60):
		return false
	var floor_fee := int(pricing.get("refusal_floor", 0))
	if float(floor_fee) > float(budget) \
			* MarketRules.number("seller_pricing", "overpay_budget_share", 0.70):
		return false
	if severity_value >= MarketRules.number("seller_pricing", "overpay_min_severity", 0.65):
		return true
	if track != MarketRationale.PROSPECT:
		return false
	var gap := MarketFinance.reputation(club_id) - MarketFinance.reputation(seller)
	return gap >= MarketRules.count("seller_pricing", "overpay_prospect_rep_gap", 10)


static func _forget(seller: String, buyer: String) -> void:
	MarketNeeds.forget(seller)
	MarketNeeds.forget(buyer)
	MarketShortlist.rebuild_for(seller, buyer)


static func _consents(day: String, club_id: String, player: Dictionary,
		current_wage: int, wage: int, seed_value: int) -> bool:
	var buyer_rep := MarketFinance.reputation(club_id)
	var ovr := int(player.get("ovr", 0))
	var wanted_rep := int(20.0 + float(maxi(ovr - 60, 0)) * 2.2)
	var uplift := 1.0
	if current_wage > 0:
		uplift = float(wage) / float(current_wage)
	if buyer_rep < wanted_rep and uplift < 1.30:
		if _unit(seed_value, day, str(player.get("id", "")), 3) < 0.75:
			return false
	return true


static func _ceiling_ovr(profile: Dictionary, group: String) -> int:
	var median := int(profile.get("median", 0))
	var groups: Dictionary = profile.get("groups", {})
	var row: Dictionary = groups.get(group, {})
	var best := int(row.get("best", 0))
	var gap := MarketRules.count("need", "quality_gap", 3)
	return maxi(median + gap + 2, best + gap + 2)


static func _years(seed_value: int, day: String, player_id: String) -> int:
	var low := maxi(MarketRules.count("deal", "years_min", 1), 1)
	var high := maxi(MarketRules.count("deal", "years_max", 5), low)
	var span := high - low + 1
	return low + MarketSeed.mix(seed_value, "%s|%s" % [day, player_id], 4) % span


static func _unit(seed_value: int, day: String, key: String, salt: int) -> float:
	return MarketSeed.unit(seed_value, "market|%s|%s" % [day, key], salt)


static func _seed(save: LeagueSave) -> int:
	if save == null:
		return 0
	return absi(int(str(save.meta.get("seed", "0"))))
