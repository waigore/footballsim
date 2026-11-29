class_name ConstraintFfp
extends RefCounted


const REVENUE := ["gate", "commercial", "prize"]
const COST := ["wage", "agent", "amortisation"]
const CAPITAL := ["fee", "sell_on", "solidarity", "training", "ffp"]
const DEAL_KINDS := ["fee", "agent", "solidarity", "training", "sell_on"]


static func ids() -> Array:
	return ["C-FFP-01", "C-FFP-02", "C-FFP-03"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _posted(bundle.get("deal", {}), bundle.get("ledger", []))
	var out: Array = []
	out.append_array(_same_measure(ctx))
	out.append_array(_projection(ctx))
	out.append_array(_terms(ctx))
	return out


static func _same_measure(ctx: Dictionary) -> Array:
	var out: Array = []
	var held: Dictionary = ctx.get("headroom", {})
	for club_id in _clubs(ctx):
		var measure := MarketFFP.headroom(club_id)
		if held.has(club_id):
			measure = int(held[club_id])
		if MarketFinance.ffp_headroom(club_id) != measure:
			out.append(ConstraintCommon.breach("C-FFP-01",
				"the sheet and the gate read different headroom at %s" % club_id))
	return out


static func _projection(ctx: Dictionary) -> Array:
	var out: Array = []
	for deal in ConstraintCommon.deals(ctx, " AND kind IN ('permanent', 'loan_converted')"):
		var deal_id := str(deal.get("id", ""))
		var fee := int(deal.get("fee", 0))
		var years := maxi(int(deal.get("years", 1)), 1)
		var extra: Dictionary = MarketAttribution.extras(deal)
		var documented := MarketFinance.amortisation(fee, years) \
			+ int(deal.get("wage", 0)) * 52 + int(deal.get("agent_fee", 0)) \
			+ int(deal.get("signing_bonus", 0))
		documented += int((extra.get("training", {}) as Dictionary).get("amount", 0))
		for row in extra.get("solidarity", []):
			documented += int((row as Dictionary).get("amount", 0))
		var projected := MarketFFP.projected_cost(deal)
		if projected != documented:
			out.append(ConstraintCommon.breach("C-FFP-02",
				"the projection reads %d, the deal costs %d" % [projected, documented], deal_id))
		out.append_array(_posted(deal, PLDatabase.rows(
			"SELECT kind, amount, date, club_id FROM club_ledger WHERE deal_id = ?;", [deal_id])))
	return out


static func _posted(deal: Dictionary, ledger: Array) -> Array:
	var out: Array = []
	for row in ledger:
		var kind := str(row.get("kind", ""))
		if not MarketFinance.CASH_KINDS.has(kind):
			continue
		if DEAL_KINDS.has(kind):
			continue
		out.append(ConstraintCommon.breach("C-FFP-02",
			"the deal posted an unprojected cash kind '%s'" % kind, str(deal.get("id", ""))))
	return out


static func _terms(ctx: Dictionary) -> Array:
	var out: Array = []
	var terms: Dictionary = ctx.get("terms", MarketFFP.TERMS)
	var kinds: Array = ctx.get("kinds", MarketFinance.KINDS)
	for kind in kinds:
		var assigned := str(terms.get(str(kind), ""))
		if assigned == "":
			out.append(ConstraintCommon.breach("C-FFP-03",
				"kind '%s' has no FFP term" % str(kind)))
			continue
		var hits := 0
		if REVENUE.has(str(kind)):
			hits += 1
		if COST.has(str(kind)):
			hits += 1
		if CAPITAL.has(str(kind)):
			hits += 1
		if hits != 1:
			out.append(ConstraintCommon.breach("C-FFP-03",
				"kind '%s' sits in %d term groups" % [str(kind), hits]))
		if assigned != _group(str(kind)):
			out.append(ConstraintCommon.breach("C-FFP-03",
				"kind '%s' is assigned '%s', not '%s'" % [str(kind), assigned,
					_group(str(kind))]))
	return out


static func _group(kind: String) -> String:
	if REVENUE.has(kind):
		return "revenue"
	if COST.has(kind):
		return "cost"
	if CAPITAL.has(kind):
		return "capital"
	return ""


static func _clubs(ctx: Dictionary) -> Array:
	var out: Array = ctx.get("clubs", [])
	if not out.is_empty():
		return out
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id LIMIT 200;"):
		out.append(str(row.get("club_id", "")))
	return out
