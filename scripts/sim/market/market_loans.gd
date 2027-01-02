class_name MarketLoans
extends RefCounted


static func available() -> bool:
	return MarketLoanRecords.available() and MarketDeals.available()


static func propose(save_in: Variant, parent_id: String, loanee_id: String, player_id: String,
		terms: Dictionary, date: String = "") -> Dictionary:
	if parent_id == "" or loanee_id == "" or player_id == "" or not available():
		return {"ok": false, "reason": MarketLoanRules.TERMS}
	var save: LeagueSave = null
	if save_in is LeagueSave:
		save = save_in
	elif save_in != null:
		save = save_in.save as LeagueSave
	var day := str(terms.get("start_date", date))
	var index := int(terms.get("season_index", 0))
	if save != null:
		index = save.season_index()
		if day == "":
			day = save.current_date()
	if day == "":
		return {"ok": false, "reason": "no_date"}
	var id := loan_id(player_id, day)
	var wage := int(terms.get("wage", 0))
	var loanee_share := clampi(int(terms.get("wage_loanee", wage)), 0, wage)
	var row := {
		"id": id, "player_id": player_id, "parent_club_id": parent_id,
		"loanee_club_id": loanee_id, "season_index": index, "start_date": day,
		"end_date": str(terms.get("end_date", "")),
		"wage_parent": wage - loanee_share,
		"wage_loanee": loanee_share,
		"fee": int(terms.get("fee", 0)), "option_kind": str(terms.get("option_kind", "none")),
		"buy_fee": int(terms.get("buy_fee", 0)),
		"years": maxi(int(terms.get("years", 3)), 1),
		"trigger_kind": str(terms.get("trigger_kind", "")),
		"trigger_value": str(terms.get("trigger_value", "")),
		"status": MarketLoanRecords.ACTIVE,
		"rationale": MarketRationale.normalize(terms.get("rationale", "")),
	}
	if not MarketLoanRecords.create(row):
		return {"ok": false, "reason": "could_not_write"}
	return answer(id)


static func seal(loan_id: String, date: String, windowed: bool = true) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	if str(loan.get("status", "")) != MarketLoanRecords.ACTIVE:
		return answer(loan_id)
	var verdict := MarketLoanRules.validate(null, str(loan.get("parent_club_id", "")),
		str(loan.get("loanee_club_id", "")), str(loan.get("player_id", "")),
		terms_of(loan), date, loan_id, windowed)
	if not bool(verdict.get("ok", false)):
		PLDatabase.execute("DELETE FROM player_loan WHERE id = ?;", [loan_id])
		return {"ok": false, "loan": loan_id, "state": "failed",
			"reason": str(verdict.get("code", MarketLoanRules.TERMS)),
			"detail": str(verdict.get("detail", ""))}
	var split: Dictionary = verdict.get("split", {})
	PLDatabase.transaction("BEGIN TRANSACTION;")
	MarketLoanRecords.update(loan_id, {
		"wage_parent": int(split.get("parent", 0)),
		"wage_loanee": int(split.get("loanee", 0)),
		"start_date": str(verdict.get("start_date", date)),
		"end_date": str(verdict.get("end_date", "")),
	})
	if not MarketLoanRegister.apply(loan):
		PLDatabase.transaction("ROLLBACK;")
		PLDatabase.execute("DELETE FROM player_loan WHERE id = ?;", [loan_id])
		return {"ok": false, "loan": loan_id, "reason": "registration",
			"state": "failed"}
	PLDatabase.transaction("COMMIT;")
	return answer(loan_id)


static func return_loan(loan_id: String, date: String) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	if str(loan.get("status", "")) != MarketLoanRecords.ACTIVE:
		return answer(loan_id)
	var player_id := str(loan.get("player_id", ""))
	var parent := str(loan.get("parent_club_id", ""))
	var loanee := str(loan.get("loanee_club_id", ""))
	var index := int(loan.get("season_index", 0))
	PLDatabase.transaction("BEGIN TRANSACTION;")
	MarketLoanRegister.close(player_id, loanee)
	PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [parent, player_id])
	PLDatabase.execute(
		"INSERT OR REPLACE INTO player_history (player_id, season_index, club_id, competition_id, "
		+ "kind, from_date, to_date) VALUES (?, ?, ?, ?, 'loan', ?, ?);",
		[player_id, index, loanee, MarketLoanRegister.competition_of(loanee),
			str(loan.get("start_date", "")), date])
	MarketLoanRegister.mark(player_id, parent, index)
	MarketContracts.rehome(player_id, parent)
	MarketLoanRecords.update(loan_id, {"status": MarketLoanRecords.RETURNED, "returned_on": date})
	PLDatabase.transaction("COMMIT;")
	PLDatabase.execute(
		"INSERT INTO save_meta (key, value) VALUES ('fast_roster_gen', '1') "
		+ "ON CONFLICT(key) DO UPDATE SET value = CAST(CAST(value AS INTEGER) + 1 AS TEXT);")
	return answer(loan_id)


static func recall(loan_id: String, date: String) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	if str(loan.get("status", "")) != MarketLoanRecords.ACTIVE:
		return answer(loan_id)
	if str(loan.get("option_kind", "none")) == "obligation":
		var refused := answer(loan_id)
		refused["ok"] = false
		refused["reason"] = "recall_obligation"
		return refused
	var out := return_loan(loan_id, date)
	if str(out.get("state", "")) == MarketLoanRecords.RETURNED:
		MarketLoanRecords.update(loan_id, {"return_reason": "god_recall"})
		out["reason"] = "god_recall"
	return out


static func buy(loan_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	if str(loan.get("status", "")) != MarketLoanRecords.ACTIVE:
		return answer(loan_id)
	return _convert(loan, date, mode, true)


static func exercise_option(loan_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	if str(loan.get("status", "")) != MarketLoanRecords.ACTIVE:
		return answer(loan_id)
	if str(loan.get("option_kind", "none")) != "option":
		var out := answer(loan_id)
		out["ok"] = false
		out["reason"] = "not_an_option"
		return out
	return _convert(loan, date, mode, false)


static func _convert(loan: Dictionary, date: String, mode: Dictionary,
		skip: bool) -> Dictionary:
	var loan_id := str(loan.get("id", ""))
	var parent := str(loan.get("parent_club_id", ""))
	var loanee := str(loan.get("loanee_club_id", ""))
	var player_id := str(loan.get("player_id", ""))
	var contract := MarketDealRecords.active_contract(player_id)
	var seasons := maxi(int(loan.get("years", "3")), 1)
	var terms := {
		"fee": int(loan.get("buy_fee", 0)),
		"wage": int(contract.get("wage", 0)),
		"years": seasons,
		"agent_fee": 0,
		"signing_bonus": 0,
		"sell_on": 0.0,
		"kind": MarketDeals.PERMANENT,
	}
	if not bool(mode.get("force", false)):
		terms["rationale"] = MarketRationale.build(MarketRationale.OPTION_EXERCISE, loanee,
			player_id, date, int(terms["fee"]), int(terms["wage"]),
			{"ask": int(terms["fee"]), "kind": "obligation" if skip else "option",
				"trigger_kind": str(loan.get("trigger_kind", ""))})
		terms["ai"] = true
	var deal := MarketDeals.propose(null, parent, loanee, player_id, terms, date)
	var deal_id := str(deal.get("deal", ""))
	if deal_id == "":
		return {"ok": false, "reason": "no_deal"}
	PLDatabase.execute(
		"UPDATE deal SET kind = ?, season_index = ? WHERE id = ?;",
		["loan_converted" if skip else "loan_option",
			int(loan.get("season_index", 0)), deal_id])
	if bool(mode.get("force", false)):
		PLDatabase.execute("UPDATE deal SET god = 'force' WHERE id = ?;", [deal_id])
	MarketLoanRecords.update(loan_id, {"deal_id": deal_id})
	var agreed := MarketDeals.agree(deal_id, date, mode)
	var sealed := MarketDeals.seal(deal_id, date, mode)
	if str(sealed.get("state", "")) != MarketDealRecords.SIGNED:
		return {"ok": false, "loan": loan_id, "deal": deal_id,
			"reason": str(sealed.get("reason", ""))}
	MarketLoanRecords.update(loan_id, {"status": MarketLoanRecords.CONVERTED,
		"returned_on": date})
	var out := answer(loan_id)
	out["deal"] = deal_id
	return out


static func due(_save: LeagueSave, date: String) -> Array:
	return MarketLoanObligations.due(_save, date)


static func review(save: LeagueSave, date: String) -> Dictionary:
	return MarketLoanObligations.review(save, date)


static func fire_obligations(save: LeagueSave, date: String) -> int:
	return MarketLoanObligations.fire(save, date)


static func trigger(loan_id: String, date: String) -> Dictionary:
	return MarketLoanObligations.trigger(loan_id, date)


static func triggered(save: LeagueSave, loan: Dictionary, date: String) -> bool:
	return MarketLoanObligations.triggered(save, loan, date)


static func answer(loan_id: String) -> Dictionary:
	var loan := MarketLoanRecords.load(loan_id)
	if loan.is_empty():
		return {"ok": false, "reason": "no_loan"}
	var status := str(loan.get("status", ""))
	return {
		"ok": status == MarketLoanRecords.ACTIVE or status == MarketLoanRecords.RETURNED
			or status == MarketLoanRecords.CONVERTED,
		"loan": loan_id, "state": status,
		"player": str(loan.get("player_id", "")),
		"parent": str(loan.get("parent_club_id", "")),
		"loanee": str(loan.get("loanee_club_id", "")),
		"wage_parent": int(loan.get("wage_parent", 0)),
		"wage_loanee": int(loan.get("wage_loanee", 0)),
		"end_date": str(loan.get("end_date", "")),
		"returned_on": str(loan.get("returned_on", "")),
		"return_reason": str(loan.get("return_reason", "")),
		"option_kind": str(loan.get("option_kind", "none")),
		"buy_fee": int(loan.get("buy_fee", 0)),
		"years": maxi(int(loan.get("years", 3)), 1),
		"trigger_kind": str(loan.get("trigger_kind", "")),
	}


static func terms_of(loan: Dictionary) -> Dictionary:
	return {
		"wage": int(loan.get("wage_parent", 0)) + int(loan.get("wage_loanee", 0)),
		"wage_loanee": int(loan.get("wage_loanee", 0)),
		"start_date": str(loan.get("start_date", "")),
		"end_date": str(loan.get("end_date", "")),
		"option_kind": str(loan.get("option_kind", "none")),
		"buy_fee": int(loan.get("buy_fee", 0)),
		"years": maxi(int(loan.get("years", 3)), 1),
		"trigger_kind": str(loan.get("trigger_kind", "")),
		"trigger_value": str(loan.get("trigger_value", "")),
	}


static func loan_id(player_id: String, date: String) -> String:
	var count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM player_loan WHERE player_id = ? AND start_date = ?;",
		[player_id, date]).get("n", 0))
	return "loan:%s:%s:%d" % [player_id, date, count + 1]
