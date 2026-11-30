class_name ConstraintWage
extends RefCounted


static func ids() -> Array:
	return ["C-WAGE-01", "C-WAGE-02", "C-WAGE-03"]


static func check(ctx: Dictionary) -> Array:
	match str(ctx.get("scope", "")):
		"deal":
			return []
		"month":
			return _posted(ctx) + _budget()
	return _checked(ctx)


static func _checked(ctx: Dictionary) -> Array:
	var out: Array = []
	for club_id in _clubs(ctx):
		if MarketFinance.wage_budget(club_id) <= 0:
			continue
		var probe := _probe(club_id)
		out.append_array(_refuses(ctx, probe))
		out.append_array(_stamps(ctx, probe))
	out.append_array(_stamped())
	return out


static func _posted(ctx: Dictionary) -> Array:
	var out: Array = []
	if not MarketFinance.available():
		return out
	var held: Array = ctx.get("wage_short", [])
	if not held.is_empty():
		var row: Dictionary = held[0]
		out.append(ConstraintCommon.breach("C-WAGE-03",
			"%s posted %d of wages, not a twelfth of %d" % [str(row.get("club_id", "")),
				int(row.get("amount", 0)), MarketFinance.annual_wages(str(row.get("club_id", "")))]))
		return out
	var latest := str(PLDatabase.row(
		"SELECT MAX(date) AS day FROM club_ledger WHERE kind = ?;",
		[MarketFinance.KIND_WAGE]).get("day", ""))
	if latest == "":
		return out
	for row in PLDatabase.rows(
			"SELECT club_id, amount FROM club_ledger WHERE kind = ? AND date = ? "
			+ "AND amount < 0 ORDER BY club_id, id LIMIT 400;",
			[MarketFinance.KIND_WAGE, latest]):
		var club_id := str(row.get("club_id", ""))
		var paid := absi(int(row.get("amount", 0)))
		var bill := MarketFinance.annual_wages(club_id)
		var twelfth := int(round(float(bill) / 12.0))
		if twelfth <= 0 or absi(paid - twelfth) <= 1:
			continue
		out.append(ConstraintCommon.breach("C-WAGE-03",
			"%s posted %d of wages, a twelfth of %d is %d" % [club_id, paid, bill, twelfth]))
	return out


static func _budget() -> Array:
	var out: Array = []
	var share := MarketRules.number("wage", "budget_share", 0.55)
	for row in PLDatabase.rows("SELECT club_id, revenue_base, wage_budget FROM club_finance "
		+ "WHERE revenue_base > 0 ORDER BY club_id LIMIT 4;"):
		var expected := int(round(float(row.get("revenue_base", 0)) * share))
		if int(row.get("wage_budget", 0)) >= expected:
			continue
		out.append(ConstraintCommon.breach("C-WAGE-03",
			"%s holds a %d budget, below the %d its revenue anchors" % [
				str(row.get("club_id", "")), int(row.get("wage_budget", 0)), expected]))
	return out


static func _probe(club_id: String) -> Dictionary:
	var room := MarketDealRules.wage_headroom(club_id, "")
	return {
		"id": "probe:wage", "to_club_id": club_id, "from_club_id": "probe:from",
		"player_id": "", "fee": 0, "wage": room / 52 + 1000, "years": 1,
		"signing_bonus": 0, "agent_fee": 0, "sell_on": 0.0, "kind": "permanent",
	}


static func _refuses(ctx: Dictionary, probe: Dictionary) -> Array:
	var out: Array = []
	var verdict: Dictionary = ctx.get("wage_probe",
		MarketDealRules.check("wage_budget", probe, "", {}))
	if bool(verdict.get("ok", false)):
		out.append(ConstraintCommon.breach("C-WAGE-01",
			"an over-budget signing was not refused at %s" % str(probe["to_club_id"])))
	elif str(verdict.get("code", "")) != MarketDealRules.WAGE_BUDGET:
		out.append(ConstraintCommon.breach("C-WAGE-01",
			"the refusal code is '%s', not wage_budget" % str(verdict.get("code", ""))))
	return out


static func _stamps(ctx: Dictionary, probe: Dictionary) -> Array:
	var out: Array = []
	var forced: Dictionary = ctx.get("wage_forced",
		MarketDealRules.check("wage_budget", probe, "", {"force": true}))
	if not bool(forced.get("ok", false)):
		out.append(ConstraintCommon.breach("C-WAGE-02",
			"force did not skip the wage check at %s" % str(probe["to_club_id"])))
	elif str(forced.get("detail", "")) != "wage_budget_override":
		out.append(ConstraintCommon.breach("C-WAGE-02",
			"force skipped the wage check without its override note"))
	return out


static func _stamped() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, "
	sql += "(SELECT COUNT(*) FROM deal_event e WHERE e.deal_id = d.id "
	sql += "AND e.reason = 'wage_budget_override') AS stamps FROM deal d "
	sql += "WHERE d.state = 'signed' AND d.god = 'force' ORDER BY d.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		var deal := MarketDealRecords.load(str(row.get("id", "")))
		if deal.is_empty() or MarketDealRules.wage_fits(deal):
			continue
		if int(row.get("stamps", 0)) < 1:
			out.append(ConstraintCommon.breach("C-WAGE-02",
				"a forced over-budget signing carries no durable stamp",
				str(row.get("id", ""))))
	return out


static func _clubs(ctx: Dictionary) -> Array:
	var out: Array = ctx.get("clubs", [])
	if not out.is_empty():
		return out
	for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id LIMIT 4;"):
		out.append(str(row.get("club_id", "")))
	return out
