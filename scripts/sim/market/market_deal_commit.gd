class_name MarketDealCommit
extends RefCounted


static func run(deal: Dictionary, date: String, mode: Dictionary = {}) -> Dictionary:
	var deal_id := str(deal.get("id", ""))
	var player_id := str(deal.get("player_id", ""))
	var seller := str(deal.get("from_club_id", ""))
	var buyer := str(deal.get("to_club_id", ""))
	var fault := str(mode.get("fault", ""))
	var cleared_war := str(deal.get("war_id", "")) != "" \
		and str(deal.get("reason", "")) == "cleared"
	MarketConstraints.arm_rollback()
	var forced := str(deal.get("god", "")) == "force" or bool(mode.get("force", false))
	var exempt := forced or bool(mode.get("completeness", false))
	var low := MarketClauses.top_rowid()
	PLDatabase.transaction("BEGIN TRANSACTION;")
	if not MarketClauses.arm_marker(LeagueSave.current):
		return _rolled_back(deal_id, date, "clause_marker", false)
	if bool(mode.get("force", false)) and str(deal.get("god", "")) != "force":
		MarketDealRecords.update(deal_id, {"god": "force"})
		deal["god"] = "force"
	_wage_override(deal, date)
	MarketAmortisation.dispose_player(seller, player_id, date, int(deal.get("season_index", 0)))
	_move_money(deal, date)
	if forced and MarketFinance.in_arrears(buyer):
		MarketDealRecords.event(deal_id, date, MarketDealRecords.SIGNED, "arrears_override")
	MarketAttribution.apply(deal, date)
	if fault == "contract":
		return _rolled_back(deal_id, date, "injected", true)
	if not _write_contract(deal, date):
		return _rolled_back(deal_id, date, "contract", false)
	var registration := _write_registration(deal, date, mode, exempt)
	if not bool(registration.get("ok", true)):
		return _rolled_back(deal_id, date, "registration", false)
	_history(deal, date)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO save_meta (key, value) VALUES ('market_day', ?);", [date])
	if fault == "pre_signed":
		return _rolled_back(deal_id, date, "injected", true)
	var reason := ""
	if str(registration.get("state", "")) != MarketRegistration.REGISTERED:
		reason = MarketDealRules.LIST
	if not MarketDealRecords.write_state(deal_id, MarketDealRecords.SIGNED, date, reason):
		return _rolled_back(deal_id, date, "state", false)
	if not MarketDealRecords.event(deal_id, date, MarketDealRecords.SIGNED, reason):
		return _rolled_back(deal_id, date, "event", false)
	if MarketLoanBack.requested(deal) \
			and not bool(MarketLoanBack.attach(deal, date).get("ok", false)):
		return _rolled_back(deal_id, date, MarketLoanBack.REASON, false)
	PLDatabase.transaction("COMMIT;")
	MarketConstraints.after_creation(low, MarketClauses.top_rowid())
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	MarketNews.on_state(deal_id, MarketDealRecords.SIGNED, date)
	if cleared_war:
		MarketNews.cleared(deal, date)
	MarketConstraints.after_deal(deal_id)
	var out := _answer(deal_id)
	out["registration"] = str(registration.get("state", ""))
	out["cash"] = MarketFinance.cash(buyer)
	out["headroom"] = MarketFinance.ffp_headroom(buyer)
	return out


static func _rolled_back(deal_id: String, date: String, reason: String,
		injected: bool) -> Dictionary:
	PLDatabase.transaction("ROLLBACK;")
	MarketConstraints.after_rollback()
	if injected:
		MarketDealRecords.event(deal_id, date, MarketDealRecords.AGREED, "injected")
	return {"ok": false, "rolled_back": true, "reason": reason,
		"state": MarketDealRecords.AGREED}


static func _answer(deal_id: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	var state := str(deal.get("state", ""))
	return {
		"ok": state == MarketDealRecords.SIGNED,
		"deal": deal_id, "state": state,
		"reason": str(deal.get("reason", "")), "god": str(deal.get("god", "")),
		"player": str(deal.get("player_id", "")), "from": str(deal.get("from_club_id", "")),
		"to": str(deal.get("to_club_id", "")), "fee": int(deal.get("fee", 0)),
		"window_id": str(deal.get("window_id", "")),
		"clears_on": str(deal.get("clears_on", "")),
	}


static func _wage_override(deal: Dictionary, date: String) -> void:
	if str(deal.get("god", "")) != "force":
		return
	if MarketDealRules.wage_fits(deal):
		return
	MarketDealRecords.event(str(deal.get("id", "")), date, MarketDealRecords.AGREED,
		"wage_budget_override")


static func _move_money(deal: Dictionary, date: String) -> void:
	var buyer := str(deal.get("to_club_id", ""))
	var seller := str(deal.get("from_club_id", ""))
	var player_id := str(deal.get("player_id", ""))
	var deal_id := str(deal.get("id", ""))
	var fee := int(deal.get("fee", 0))
	var agent := int(deal.get("agent_fee", 0))
	var bonus := int(deal.get("signing_bonus", 0))
	if fee > 0:
		MarketFinance.post(buyer, date, MarketFinance.KIND_FEE, -fee, seller, player_id, deal_id)
		if seller != "":
			MarketFinance.post(seller, date, MarketFinance.KIND_FEE, fee, buyer, player_id, deal_id)
	MarketAmortisation.schedule(deal, date)
	if agent > 0:
		MarketFinance.post(buyer, date, MarketFinance.KIND_AGENT, -agent, "", player_id, deal_id)
	if bonus > 0:
		MarketFinance.post(buyer, date, MarketFinance.KIND_AGENT, -bonus, player_id, player_id,
			deal_id)


static func _write_contract(deal: Dictionary, date: String) -> bool:
	var player_id := str(deal.get("player_id", ""))
	var club_id := str(deal.get("to_club_id", ""))
	var years := maxi(int(deal.get("years", 1)), 1)
	var player := PLDatabase.row(
		"SELECT p.number, p.pos, p.role, p.ovr, p.age, p.extras, "
		+ "COALESCE(d.potential, 0) AS dev_potential FROM player p "
		+ "LEFT JOIN player_development d ON d.player_id = p.id WHERE p.id = ?;", [player_id])
	var old := MarketDealRecords.active_contract(player_id)
	if not old.is_empty():
		var old_start := str(old.get("start_date", ""))
		var moved_start := old_start
		if old_start == date:
			moved_start = FixtureCalendar.add_days(date, -1)
		PLDatabase.execute(
			"UPDATE player_contract SET status = 'moved', start_date = ? WHERE player_id = ? AND start_date = ?;",
			[moved_start, player_id, old_start])
	var end := FixtureCalendar.add_days(FixtureCalendar.add_years(date, years), -1)
	var club := MarketDealRules.club_row(club_id)
	var ovr := int(player.get("ovr", 0))
	var facts := {"id": player_id, "pos": str(player.get("pos", player.get("role", ""))),
		"role": str(player.get("role", "")), "ovr": ovr, "age": int(player.get("age", 0))}
	var potential := MarketClauses.resolve_potential(ovr, int(player.get("dev_potential", 0)),
		player.get("extras", null))
	var clause := MarketClauses.price(facts, club, date, end, MarketClauses.seed_value(),
		potential)
	if not PLDatabase.execute(
			"INSERT OR REPLACE INTO player_contract (player_id, club_id, season_index, start_date, "
			+ "end_date, wage, signing_bonus, agent_fee, release_clause, option_years, status, "
			+ "deal_id, declined) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, 0, 'active', ?, 0);",
			[player_id, club_id, int(deal.get("season_index", 0)), date, end,
				int(deal.get("wage", 0)), int(deal.get("signing_bonus", 0)),
				int(deal.get("agent_fee", 0)), clause, str(deal.get("id", ""))]):
		return false
	var number := _number_for(club_id, player_id, int(player.get("number", 0)))
	return PLDatabase.execute("UPDATE player SET club_id = ?, number = ? WHERE id = ?;",
		[club_id, number, player_id])


static func _write_registration(deal: Dictionary, date: String, mode: Dictionary = {},
		exempt: bool = false) -> Dictionary:
	var player_id := str(deal.get("player_id", ""))
	var buyer := str(deal.get("to_club_id", ""))
	var seller := str(deal.get("from_club_id", ""))
	var club := MarketDealRules.club_row(buyer)
	var competition_id := str(club.get("competition_id", ""))
	var season_index := int(deal.get("season_index", 0))
	var kind := str(deal.get("kind", "permanent"))
	var writes_ok := true
	if seller != "":
		MarketRegistrationGate.close(player_id, seller, str(deal.get("id", "")))
	var state := SquadList.REGISTERED
	if str(mode.get("registration", "")) == "refuse":
		state = SquadList.INELIGIBLE
	if not MarketRegistration.available():
		return {"ok": true, "state": state}
	var permit := MarketRegistrationGate.permit(player_id, buyer)
	var permit_state := MarketRegistration.OK
	var permit_reason := ""
	if not bool(permit.get("ok", true)):
		permit_state = MarketRegistration.INELIGIBLE
		permit_reason = MarketRegistration.PERMIT
	var in_window := str(deal.get("reason", "")) == "cleared"
	if state == SquadList.INELIGIBLE:
		var player := MarketRegistration.player_of(player_id)
		if not MarketRegistrationGate.write(player_id, competition_id, buyer, kind,
				SquadList.INELIGIBLE, MarketDealRules.LIST, str(deal.get("id", "")), season_index,
				str(player.get("homegrown_club_id", "")),
				MarketEligibility.association_of_club(club), permit_state, permit_reason):
			writes_ok = false
	else:
		var registered := MarketRegistrationGate.register(player_id, buyer, competition_id, kind,
			str(deal.get("id", "")), season_index, date, MarketDealRules.is_free_agent(deal), exempt,
			in_window)
		state = str(registered.get("state", SquadList.REGISTERED))
		if str(registered.get("code", "")) == MarketRegistrationGate.WRITE_FAILED:
			return {"ok": false, "state": state}
		if not bool(registered.get("ok", false)):
			var forced := str(deal.get("god", "")) == "force" or bool(mode.get("force", false))
			var code := str(registered.get("code", MarketDealRules.LIST))
			var signed := MarketRegistration.player_of(player_id)
			if not MarketRegistrationGate.write(player_id, competition_id, buyer, kind,
					SquadList.INELIGIBLE, code,
					str(deal.get("id", "")), season_index,
					str(signed.get("homegrown_club_id", "")),
					MarketEligibility.association_of_club(club), permit_state, permit_reason):
				writes_ok = false
			state = SquadList.INELIGIBLE
			if not forced:
				MarketNews.registration(buyer, player_id, competition_id, code, date,
					str(deal.get("id", "")), str(deal.get("war_id", "")))
	var refused := state == SquadList.INELIGIBLE
	var refused_code := ""
	if refused:
		refused_code = str(MarketRegistration.row(player_id, competition_id).get("reason",
			MarketDealRules.LIST))
	if refused_code == "":
		refused_code = MarketDealRules.LIST
	for listed_id in SquadList.entries(buyer):
		if str(listed_id) == competition_id:
			continue
		var already := SubsequentRegistration.listed(buyer, str(listed_id), player_id)
		var checked := SquadListEligibility.verdict(buyer, str(listed_id), player_id)
		var ok := bool(checked.get("ok", true))
		var code := "" if ok and not refused else str(checked.get("code", ""))
		if code == "" and (refused or not ok):
			code = refused_code
		var placed := ok and not refused
		if placed and not already \
				and not SquadListEligibility.exempt(player_id, str(listed_id)):
			SubsequentRegistration.record_if_open(buyer, str(listed_id), player_id, date)
		if not SquadList.register(buyer, str(listed_id), player_id,
				SquadList.REGISTERED if placed else SquadList.INELIGIBLE,
				code, str(deal.get("id", "")), season_index, kind):
			writes_ok = false
	return {"ok": writes_ok, "state": state}


static func _history(deal: Dictionary, date: String) -> void:
	var player_id := str(deal.get("player_id", ""))
	var seller := str(deal.get("from_club_id", ""))
	MarketContracts.rehome(player_id, str(deal.get("to_club_id", "")))
	if seller == "":
		return
	var old := PLDatabase.row(
		"SELECT start_date FROM player_contract WHERE club_id = ? AND player_id = ? "
		+ "AND status = 'moved' ORDER BY start_date DESC LIMIT 1;", [seller, player_id])
	var club := MarketDealRules.club_row(seller)
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, competition_id, "
		+ "kind, from_date, to_date) VALUES (?, ?, ?, ?, 'spell', ?, ?);",
		[player_id, int(deal.get("season_index", 0)), seller,
			str(club.get("competition_id", "")), str(old.get("start_date", "")), date])


static func _number_for(club_id: String, player_id: String, keep: int) -> int:
	var taken := {}
	for row in PLDatabase.rows("SELECT number FROM player WHERE club_id = ? AND id <> ?;",
			[club_id, player_id]):
		taken[int(row.get("number", 0))] = true
	if keep > 0 and not taken.has(keep):
		return keep
	for number in range(1, 100):
		if not taken.has(number):
			return number
	return maxi(taken.size() + 1, 1)
