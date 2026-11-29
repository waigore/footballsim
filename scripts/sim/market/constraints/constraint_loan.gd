class_name ConstraintLoan
extends RefCounted


static func ids() -> Array:
	return ["C-OBLIG-01", "C-LOAN-01", "C-LOAN-02"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(bundle)
	var out: Array = []
	out.append_array(_obligation())
	out.append_array(_plain_loans())
	return out


static func _from_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if str(deal.get("kind", "")) != "loan_converted" or str(deal.get("state", "")) != "signed":
		return out
	var deal_id := str(deal.get("id", ""))
	var events := 0
	for row in bundle.get("events", []):
		if str(row.get("state", "")) == "signed":
			events += 1
	if events != 1:
		out.append(ConstraintCommon.breach("C-OBLIG-01",
			"the conversion wrote %d signed events" % events, deal_id))
	var fee := int(deal.get("fee", 0))
	if fee <= 0:
		return out
	var years := maxi(int(deal.get("years", 1)), 1)
	var slices: Array = bundle.get("schedule", [])
	var total := 0
	for row in slices:
		total += int(row.get("amount", 0))
	if slices.size() != years:
		out.append(ConstraintCommon.breach("C-LOAN-02",
			"the conversion scheduled %d slices for %d years" % [slices.size(), years], deal_id))
	if total != fee:
		out.append(ConstraintCommon.breach("C-LOAN-02",
			"the conversion amorises %d, not the buy fee %d" % [total, fee], deal_id))
	return out


static func _obligation() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, "
	sql += "(SELECT COUNT(*) FROM deal_event e WHERE e.deal_id = d.id AND e.state = 'signed') AS ev "
	sql += "FROM deal d WHERE d.kind = 'loan_converted' AND d.state = 'signed' "
	sql += "ORDER BY d.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		if int(row.get("ev", 0)) != 1:
			out.append(ConstraintCommon.breach("C-OBLIG-01",
				"the conversion wrote %d signed events" % int(row.get("ev", 0)),
				str(row.get("id", ""))))
	return out


static func _plain_loans() -> Array:
	var out: Array = []
	var sql := "SELECT l.id FROM player_loan l WHERE l.status = 'active' AND EXISTS "
	sql += "(SELECT 1 FROM club_ledger z WHERE z.player_id = l.player_id AND z.deal_id = '' "
	sql += "AND z.kind IN (?, ?) AND z.season_index = l.season_index) LIMIT 20;"
	for row in PLDatabase.rows(sql, [MarketFinance.KIND_FEE, MarketFinance.KIND_AMORTISATION]):
		out.append(ConstraintCommon.breach("C-LOAN-01",
			"the loan posted a fee or amortisation as a deal (%s)" % str(row.get("id", ""))))
	return out
