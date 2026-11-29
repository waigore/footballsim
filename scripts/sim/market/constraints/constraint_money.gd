class_name ConstraintMoney
extends RefCounted


static func ids() -> Array:
	return ["C-MONEY-01", "C-MONEY-02", "C-MONEY-03", "C-MONEY-04", "C-MONEY-05"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(ctx, bundle)
	var out: Array = []
	out.append_array(_kinds(ctx))
	out.append_array(_orphans(ctx))
	out.append_array(_durability(ctx))
	out.append_array(_conservation(ctx))
	out.append_array(_currency(ctx))
	return out


static func _from_bundle(ctx: Dictionary, bundle: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_partition(ctx))
	var deal: Dictionary = bundle.get("deal", {})
	var signed := str(deal.get("state", "")) == "signed"
	var net := 0
	var agent := 0
	for row in bundle.get("ledger", []):
		var kind := str(row.get("kind", ""))
		var kinds: Array = ctx.get("kinds", MarketFinance.KINDS)
		if not kinds.has(kind):
			out.append(ConstraintCommon.breach("C-MONEY-01",
				"the ledger holds unknown kind '%s'" % kind, str(deal.get("id", ""))))
		if not MarketFinance.CASH_KINDS.has(kind):
			continue
		if not signed:
			out.append(ConstraintCommon.breach("C-MONEY-02",
				"a cash row outlives a deal that is not signed", str(deal.get("id", ""))))
		if kind == MarketFinance.KIND_AGENT:
			agent += int(row.get("amount", 0))
			continue
		net += int(row.get("amount", 0))
	if net != 0:
		out.append(ConstraintCommon.breach("C-MONEY-04",
			"the deal's club-to-club rows sum to %d" % net, str(deal.get("id", ""))))
	if agent > 0:
		out.append(ConstraintCommon.breach("C-MONEY-04",
			"an external party was credited %d on a deal" % agent, str(deal.get("id", ""))))
	return out


static func _kinds(ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_partition(ctx))
	for row in PLDatabase.rows("SELECT DISTINCT kind FROM club_ledger LIMIT 200;"):
		var kind := str(row.get("kind", ""))
		var kinds: Array = ctx.get("kinds", MarketFinance.KINDS)
		if not kinds.has(kind):
			out.append(ConstraintCommon.breach("C-MONEY-01",
				"the ledger holds unknown kind '%s'" % kind))
	return out


static func _partition(ctx: Dictionary) -> Array:
	var out: Array = []
	var kinds: Array = ctx.get("kinds", MarketFinance.KINDS)
	var cash: Array = ctx.get("cash_kinds", MarketFinance.CASH_KINDS)
	for kind in cash:
		if not kinds.has(kind):
			out.append(ConstraintCommon.breach("C-MONEY-01",
				"cash kind '%s' is not a ledger kind" % str(kind)))
	for kind in kinds:
		if cash.has(kind):
			if str(kind) == MarketFinance.KIND_AMORTISATION:
				out.append(ConstraintCommon.breach("C-MONEY-01",
					"amortisation is in the cash kinds"))
			continue
		if str(kind) != MarketFinance.KIND_AMORTISATION:
			out.append(ConstraintCommon.breach("C-MONEY-01",
				"kind '%s' is in neither cash nor non-cash" % str(kind)))
	return out


static func _orphans(_ctx: Dictionary) -> Array:
	var out: Array = []
	var sql := "SELECT DISTINCT l.club_id FROM club_ledger l LEFT JOIN club c "
	sql += "ON c.id = l.club_id WHERE c.id IS NULL AND l.kind IN ("
	sql += ConstraintCommon.cash_marks() + ")"
	for row in PLDatabase.rows(sql + " LIMIT 5;", MarketFinance.CASH_KINDS.duplicate()):
		out.append(ConstraintCommon.breach("C-MONEY-01",
			"cash landed on an unknown club: %s" % str(row.get("club_id", ""))))
	return out


static func _durability(_ctx: Dictionary) -> Array:
	var out: Array = []
	var sql := "SELECT l.deal_id, COUNT(*) AS n, MIN(d.state) AS state FROM club_ledger l "
	sql += "LEFT JOIN deal d ON d.id = l.deal_id WHERE l.kind IN ("
	sql += ConstraintCommon.cash_marks() + ") AND l.deal_id <> '' "
	sql += "AND (d.id IS NULL OR d.state <> 'signed')"
	for row in PLDatabase.rows(sql + " GROUP BY l.deal_id LIMIT 5;",
			MarketFinance.CASH_KINDS.duplicate()):
		out.append(ConstraintCommon.breach("C-MONEY-02",
			"%d cash rows outlive a deal that is not signed (%s)" % [
				int(row.get("n", 0)), str(row.get("state", "no deal"))],
			str(row.get("deal_id", ""))))
	return out


static func _conservation(_ctx: Dictionary) -> Array:
	var out: Array = []
	var sql := "SELECT deal_id, SUM(CASE WHEN kind = ? THEN 0 ELSE amount END) AS net, "
	sql += "SUM(CASE WHEN kind = ? THEN amount ELSE 0 END) AS agent FROM club_ledger "
	sql += "WHERE deal_id <> '' AND kind IN (" + ConstraintCommon.cash_marks() + ")"
	sql += " GROUP BY deal_id LIMIT 200;"
	var bindings: Array = [MarketFinance.KIND_AGENT, MarketFinance.KIND_AGENT]
	bindings.append_array(MarketFinance.CASH_KINDS)
	for row in PLDatabase.rows(sql, bindings):
		var deal_id := str(row.get("deal_id", ""))
		if int(row.get("net", 0)) != 0:
			out.append(ConstraintCommon.breach("C-MONEY-04",
				"the deal's club-to-club rows sum to %d" % int(row.get("net", 0)), deal_id))
		if int(row.get("agent", 0)) > 0:
			out.append(ConstraintCommon.breach("C-MONEY-04",
				"an external party was credited %d on a deal" % int(row.get("agent", 0)),
				deal_id))
	return out


static func _currency(ctx: Dictionary) -> Array:
	var out: Array = []
	if not MarketFinance.available():
		return out
	var club_ids: Array = ctx.get("clubs", [])
	if club_ids.is_empty():
		for row in PLDatabase.rows("SELECT club_id FROM club_finance ORDER BY club_id LIMIT 2;"):
			club_ids.append(str(row.get("club_id", "")))
	for club_id in club_ids:
		var before := MarketFinance.cash(str(club_id))
		var formatter: Callable = ctx.get("formatter", Callable())
		for code in MarketCurrency.currencies():
			if formatter.is_valid():
				formatter.call(before, str(code))
				continue
			MarketCurrency.format(before, str(code))
			MarketCurrency.format_units(before, str(code))
		if MarketFinance.cash(str(club_id)) != before:
			out.append(ConstraintCommon.breach("C-MONEY-05",
				"formatting moved stored pounds at %s" % str(club_id)))
	return out
