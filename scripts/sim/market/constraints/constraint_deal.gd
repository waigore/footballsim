class_name ConstraintDeal
extends RefCounted


const DOCUMENTED := ["window", "club", "terms", "consent", "cash", "wage_budget", "ffp", "list"]
const LIVE_STATES := ["proposed", "negotiating", "agreed", "clearance_pending"]


static func ids() -> Array:
	return ["C-DEAL-01", "C-DEAL-02", "C-DEAL-03", "C-DEAL-04"]


static func check(ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_order(ctx))
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		out.append_array(_atomic_bundle(bundle))
		out.append_array(_exclusive_bundle(bundle))
		out.append_array(_location_bundle(bundle))
		return out
	out.append_array(_atomic())
	out.append_array(_exclusive())
	out.append_array(_location())
	return out


static func _location_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if str(deal.get("state", "")) != "signed":
		return out
	var to_club := str(deal.get("to_club_id", ""))
	var at_club := str(deal.get("player_club", ""))
	if at_club != to_club:
		out.append(ConstraintCommon.breach("C-DEAL-04",
			"the signed player sits at %s, not the buyer %s" % [at_club, to_club],
			str(deal.get("id", ""))))
	return out


static func _location() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, d.to_club_id, " + ConstraintCommon.HOME_CLUB + " AS at_club FROM deal d "
	sql += "LEFT JOIN player p ON p.id = d.player_id WHERE d.state = 'signed' "
	sql += "AND d.id = (SELECT d2.id FROM deal d2 WHERE d2.player_id = d.player_id "
	sql += "AND d2.state = 'signed' ORDER BY d2.signed_on DESC, d2.rowid DESC LIMIT 1) "
	sql += "ORDER BY d.id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		var deal_id := str(row.get("id", ""))
		var to_club := str(row.get("to_club_id", ""))
		var at_club := str(row.get("at_club", ""))
		if at_club != to_club:
			out.append(ConstraintCommon.breach("C-DEAL-04",
				"the signed player sits at %s, not the buyer %s" % [at_club, to_club], deal_id))
	return out


static func _order(ctx: Dictionary) -> Array:
	var out: Array = []
	var order: Array = ctx.get("order", MarketDealRules.ORDER)
	if order != DOCUMENTED:
		out.append(ConstraintCommon.breach("C-DEAL-01",
			"the validator order is %s" % ", ".join(PackedStringArray(order))))
	var seen := {}
	for name in order:
		if seen.has(str(name)):
			out.append(ConstraintCommon.breach("C-DEAL-01",
				"the validator order repeats '%s'" % str(name)))
		seen[str(name)] = true
	for name in DOCUMENTED:
		if not order.has(name):
			out.append(ConstraintCommon.breach("C-DEAL-01",
				"the validator order has no '%s'" % name))
	return out


static func _atomic_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	var deal_id := str(deal.get("id", ""))
	if str(deal.get("state", "")) != "signed":
		return out
	var signed_on := str(deal.get("signed_on", ""))
	var events := 0
	for row in bundle.get("events", []):
		if str(row.get("state", "")) == "signed":
			events += 1
	if signed_on == "":
		out.append(ConstraintCommon.breach("C-DEAL-02", "a signed deal has no signed date", deal_id))
	if events < 1:
		out.append(ConstraintCommon.breach("C-DEAL-02",
			"a signed deal carries no signed event", deal_id))
	for row in bundle.get("ledger", []):
		if not MarketFinance.CASH_KINDS.has(str(row.get("kind", ""))):
			continue
		if str(row.get("date", "")) != signed_on:
			out.append(ConstraintCommon.breach("C-DEAL-02",
				"money left the transaction that wrote signed", deal_id))
			break
	return out


static func _exclusive_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if not LIVE_STATES.has(str(deal.get("state", ""))):
		return out
	if int(bundle.get("live", 0)) > 0:
		out.append(ConstraintCommon.breach("C-DEAL-03",
			"%d live deals for one player" % int(bundle.get("live", 0)), str(deal.get("id", ""))))
	return out


static func _atomic() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, d.signed_on, "
	sql += "(SELECT COUNT(*) FROM deal_event e WHERE e.deal_id = d.id AND e.state = 'signed') AS ev, "
	sql += "(SELECT COUNT(DISTINCT l.date) FROM club_ledger l WHERE l.deal_id = d.id AND l.kind IN ("
	sql += ConstraintCommon.cash_marks() + ")) AS dates, "
	sql += "(SELECT COALESCE(MIN(l.date), '') FROM club_ledger l WHERE l.deal_id = d.id "
	sql += "AND l.kind IN (" + ConstraintCommon.cash_marks() + ")) AS lo, "
	sql += "(SELECT COALESCE(MAX(l.date), '') FROM club_ledger l WHERE l.deal_id = d.id "
	sql += "AND l.kind IN (" + ConstraintCommon.cash_marks() + ")) AS hi "
	sql += "FROM deal d WHERE d.state = 'signed' ORDER BY d.id LIMIT 400;"
	var binds: Array = MarketFinance.CASH_KINDS.duplicate()
	binds.append_array(MarketFinance.CASH_KINDS)
	binds.append_array(MarketFinance.CASH_KINDS)
	for row in PLDatabase.rows(sql, binds):
		var deal_id := str(row.get("id", ""))
		var signed_on := str(row.get("signed_on", ""))
		if signed_on == "":
			out.append(ConstraintCommon.breach("C-DEAL-02", "a signed deal has no signed date",
				deal_id))
		if int(row.get("ev", 0)) < 1:
			out.append(ConstraintCommon.breach("C-DEAL-02",
				"a signed deal carries no signed event", deal_id))
		if int(row.get("dates", 0)) > 0:
			if str(row.get("lo", "")) != signed_on or str(row.get("hi", "")) != signed_on:
				out.append(ConstraintCommon.breach("C-DEAL-02",
					"money left the transaction that wrote signed", deal_id))
	return out


static func _exclusive() -> Array:
	var out: Array = []
	var marks := ConstraintCommon.marks(LIVE_STATES.size())
	var sql := "SELECT player_id, COUNT(*) AS n FROM deal WHERE state IN (" + marks + ")"
	sql += " GROUP BY player_id HAVING COUNT(*) > 1 LIMIT 5;"
	for row in PLDatabase.rows(sql, LIVE_STATES.duplicate()):
		out.append(ConstraintCommon.breach("C-DEAL-03",
			"%d live deals for one player (%s)" % [int(row.get("n", 0)),
				str(row.get("player_id", ""))]))
	return out
