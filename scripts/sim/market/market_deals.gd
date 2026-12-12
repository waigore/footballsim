class_name MarketDeals
extends RefCounted


const PERMANENT := "permanent"
const LOAN := "loan"


static func available() -> bool:
	return MarketDealOpen.available()


static func propose(save: LeagueSave, from_club_id: String, to_club_id: String,
		player_id: String, terms: Dictionary, date: String = "") -> Dictionary:
	return MarketDealOpen.propose(save, from_club_id, to_club_id, player_id, terms, date)


static func negotiate(deal_id: String, date: String) -> Dictionary:
	return MarketDealOpen.negotiate(deal_id, date)


static func agree(deal_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	return MarketDealOpen.agree(deal_id, date, mode)


static func seal(deal_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	var state := str(deal.get("state", ""))
	if state == MarketDealRecords.SIGNED:
		var done := answer(deal_id)
		done["duplicate"] = true
		return done
	if state == MarketDealRecords.CLEARANCE_PENDING:
		return answer(deal_id)
	if state != MarketDealRecords.AGREED:
		return answer(deal_id)
	var verdict := MarketDealRules.validate(deal, date, mode)
	if not bool(verdict.get("ok", false)):
		var code := str(verdict.get("code", MarketDealRules.TERMS))
		MarketDealRecords.set_state(deal_id, MarketDealRecords.FAILED, date, code)
		return answer(deal_id)
	return commit(deal, date, mode)


static func resolve_clearance(deal_id: String, date: String, mode: Dictionary = {}) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	if str(deal.get("state", "")) != MarketDealRecords.CLEARANCE_PENDING:
		return answer(deal_id)
	var forced := str(mode.get("clearance", ""))
	var passed := forced == "pass"
	if forced == "":
		if date < str(deal.get("clears_on", "")):
			var waiting := answer(deal_id)
			waiting["ok"] = false
			return waiting
		passed = MarketSeed.unit(MarketDealOpen.seed_value(), deal_id, 5) \
			>= MarketRules.number("deal", "clearance_fail_share", 0.08)
	if not passed:
		MarketDealRecords.set_state(deal_id, MarketDealRecords.FAILED, date,
			MarketDealRules.CLEARANCE)
		_close_pending_registration(deal)
		return answer(deal_id)
	MarketDealRecords.update(deal_id, {"clears_on": ""})
	MarketDealRecords.set_state(deal_id, MarketDealRecords.AGREED, date, "cleared")
	if bool(mode.get("defer", false)):
		var cleared := answer(deal_id)
		cleared["ok"] = true
		return cleared
	return seal(deal_id, date, {"allow_all_list": bool(mode.get("allow_all_list", false)),
		"cleared": true})


static func block(deal_id: String, date: String, note: String = "") -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	if str(deal.get("state", "")) == MarketDealRecords.SIGNED:
		return answer(deal_id)
	MarketDealRecords.update(deal_id, {"god": "block"})
	MarketDealRecords.set_state(deal_id, MarketDealRecords.BLOCKED, date, MarketDealRules.BLOCKED)
	var out := answer(deal_id)
	out["note"] = note
	return out


static func force(deal_id: String, date: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	if str(deal.get("state", "")) == MarketDealRecords.SIGNED:
		return answer(deal_id)
	MarketDealRecords.update(deal_id, {"god": "force"})
	if str(deal.get("state", "")) == MarketDealRecords.CLEARANCE_PENDING:
		MarketDealRecords.update(deal_id, {"clears_on": ""})
		MarketDealRecords.set_state(deal_id, MarketDealRecords.AGREED, date, "cleared")
		return seal(deal_id, date, {"force": true, "cleared": true})
	var agreed := agree(deal_id, date, {"force": true})
	if not bool(agreed.get("ok", false)):
		return agreed
	return seal(deal_id, date, {"force": true})


static func rewrite(deal_id: String, terms: Dictionary, date: String) -> Dictionary:
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return {"ok": false, "reason": "no_deal"}
	if str(deal.get("state", "")) == MarketDealRecords.SIGNED:
		return answer(deal_id)
	var fields := {"state": MarketDealRecords.PROPOSED, "reason": "", "god": "rewrite",
		"deal_terms": JSON.stringify(terms)}
	for key in ["fee", "wage", "signing_bonus", "agent_fee", "years"]:
		if terms.has(key):
			fields[key] = int(terms[key])
	MarketDealRecords.update(deal_id, fields)
	MarketDealRecords.event(deal_id, date, MarketDealRecords.PROPOSED, "rewrite")
	return agree(deal_id, date, {})


static func answer(deal_id: String) -> Dictionary:
	return MarketDealOpen.answer(deal_id)


static func needs_clearance(deal: Dictionary) -> bool:
	return MarketDealOpen.needs_clearance(deal)


static func clearance_days(deal_id: String) -> int:
	return MarketDealOpen.clearance_days(deal_id)


static func commit(deal: Dictionary, date: String, mode: Dictionary = {}) -> Dictionary:
	return MarketDealCommit.run(deal, date, mode)


static func _close_pending_registration(deal: Dictionary) -> void:
	var player_id := str(deal.get("player_id", ""))
	var buyer := str(deal.get("to_club_id", ""))
	if player_id == "" or buyer == "":
		return
	PLDatabase.execute(
		"DELETE FROM player_registration WHERE club_id = ? AND state = 'pending' "
		+ "AND player_id = ?;", [buyer, player_id])
