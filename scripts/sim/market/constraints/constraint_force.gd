class_name ConstraintForce
extends RefCounted


const REFUSING := [MarketDealRules.WINDOW_CLOSED, MarketDealRules.NOT_AT_CLUB,
	MarketDealRules.TERMS]


static func ids() -> Array:
	return ["C-FORCE-01", "C-FORCE-02", "C-FORCE-03"]


static func check(ctx: Dictionary) -> Array:
	var out: Array = []
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		var deal: Dictionary = bundle.get("deal", {})
		if str(deal.get("state", "")) != "signed" or str(deal.get("god", "")) != "force":
			return out
		var deal_id := str(deal.get("id", ""))
		out.append_array(_window(deal, deal_id, bundle.get("events", [])))
		out.append_array(_matrix(deal, deal_id))
		return out
	var sql := "SELECT d.*, "
	sql += "(SELECT COUNT(*) FROM deal_event e WHERE e.deal_id = d.id "
	sql += "AND e.reason = 'wage_budget_override') AS stamps, "
	sql += "COALESCE(r.state, '') AS reg_state, "
	sql += "EXISTS (SELECT 1 FROM deal_event e WHERE e.deal_id = d.id "
	sql += "AND e.state = 'agreed' AND e.reason = 'cleared') AS cleared FROM deal d "
	sql += "LEFT JOIN player_registration r ON r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id "
	sql += "AND r.competition_id = COALESCE((SELECT competition_id FROM club WHERE id = d.to_club_id), '') "
	sql += "WHERE d.state = 'signed' AND d.god = 'force' ORDER BY d.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		var deal: Dictionary = row.duplicate()
		var deal_id := str(deal.get("id", ""))
		var events: Array = [{"state": "agreed", "reason": "cleared"}] \
			if int(deal.get("cleared", 0)) == 1 else []
		out.append_array(_window(deal, deal_id, events))
		out.append_array(_matrix(deal, deal_id))
	return out


static func _window(deal: Dictionary, deal_id: String, events: Array = []) -> Array:
	var out: Array = []
	if MarketDealRules.is_obligation(deal) or _cleared(events):
		return out
	var verdict := MarketDealRules.window(deal, str(deal.get("signed_on", "")))
	if not bool(verdict.get("ok", false)):
		out.append(ConstraintCommon.breach("C-FORCE-01",
			"force signed through a closed window (%s)" % str(verdict.get("code", "")), deal_id))
	return out


static func _cleared(events: Array) -> bool:
	for row in events:
		if str((row as Dictionary).get("state", "")) == "agreed" \
				and str((row as Dictionary).get("reason", "")) == "cleared":
			return true
	return false


static func _matrix(deal: Dictionary, deal_id: String) -> Array:
	var out: Array = []
	var reason := str(deal.get("reason", ""))
	if REFUSING.has(reason):
		out.append(ConstraintCommon.breach("C-FORCE-02",
			"force overrode a refusal it must not override (%s)" % reason, deal_id))
	if reason == MarketDealRules.LIST:
		out.append_array(_list(deal, deal_id))
	elif str(deal.get("reg_state", "")) == "ineligible":
		out.append(ConstraintCommon.breach("C-FORCE-02",
			"an ineligible registration carries no list refusal", deal_id))
	return out


static func _list(deal: Dictionary, deal_id: String) -> Array:
	var out: Array = []
	if not ["ineligible", "closed"].has(str(deal.get("reg_state", ""))):
		out.append(ConstraintCommon.breach("C-FORCE-03",
			"a forced deal past a full list registered the player (%s)" % str(
				deal.get("reg_state", "")), deal_id))
	return out
