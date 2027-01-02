class_name ConstraintLoan
extends RefCounted


static func ids() -> Array:
	return ["C-OBLIG-01", "C-OBLIG-02", "C-OBLIG-03", "C-OBLIG-04", "C-LOAN-01",
		"C-LOAN-02", "C-LOAN-03", "C-LOAN-04", "C-LOAN-05", "C-LOAN-06", "C-LOAN-07"]


static func check(ctx: Dictionary) -> Array:
	var out: Array = []
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		out.append_array(_from_bundle(bundle))
	else:
		out.append_array(_obligation())
		out.append_array(_option_auto())
		out.append_array(_plain_loans())
	out.append_array(_return_rules())
	return out


static func _from_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	var kind := str(deal.get("kind", ""))
	if kind != "loan_converted" and kind != "loan_option":
		return out
	if str(deal.get("state", "")) != "signed":
		return out
	var deal_id := str(deal.get("id", ""))
	var events := 0
	for row in bundle.get("events", []):
		if str(row.get("state", "")) == "signed":
			events += 1
	if events < 1:
		out.append(ConstraintCommon.breach("C-OBLIG-01",
			"the conversion wrote no signed event", deal_id))
	if kind == "loan_option" and int(deal.get("fee", 0)) <= 0:
		out.append(ConstraintCommon.breach("C-OBLIG-04",
			"the option conversion charged no fee", deal_id))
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
	var sql := "SELECT d.id, d.kind, d.fee, "
	sql += "(SELECT COUNT(*) FROM deal_event e WHERE e.deal_id = d.id AND e.state = 'signed') AS ev "
	sql += "FROM deal d WHERE d.kind IN ('loan_converted', 'loan_option') "
	sql += "AND d.state = 'signed' ORDER BY d.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		if int(row.get("ev", 0)) < 1:
			out.append(ConstraintCommon.breach("C-OBLIG-01",
				"the conversion wrote no signed event", str(row.get("id", ""))))
		if str(row.get("kind", "")) == "loan_option" and int(row.get("fee", 0)) <= 0:
			out.append(ConstraintCommon.breach("C-OBLIG-04",
				"the option conversion charged no fee", str(row.get("id", ""))))
	return out


static func _option_auto() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT l.id FROM player_loan l JOIN deal d ON d.id = l.deal_id WHERE "
			+ "l.option_kind = 'option' AND l.status = 'converted' AND d.god <> 'force' "
			+ "AND d.kind = 'loan_converted' LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-OBLIG-02",
			"an option auto-converted from a trigger (%s)" % str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT id FROM player_loan WHERE option_kind = 'obligation' AND trigger_kind = '' "
			+ "LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-OBLIG-03",
			"an obligation names no trigger (%s)" % str(row.get("id", ""))))
	return out


static func _return_rules() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player_loan WHERE end_date = '' OR end_date <= start_date LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-LOAN-03",
			"the loan has no clear end day (%s)" % str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT l.id FROM player_loan l JOIN deal d ON d.id = l.deal_id "
			+ "WHERE l.status = 'returned' AND d.state = 'signed' LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-LOAN-04",
			"a signed buy-out was cancelled by a return (%s)" % str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT id FROM player_loan WHERE return_reason = 'god_recall' "
			+ "AND option_kind = 'obligation' LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-LOAN-05",
			"a recall cut through a compulsory buy (%s)" % str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT id FROM player_loan WHERE return_reason = 'god_recall' "
			+ "AND deal_id <> '' LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-LOAN-06",
			"the recall posted a deal (%s)" % str(row.get("id", ""))))
	for row in PLDatabase.rows(
			"SELECT l.id FROM player_loan l JOIN deal d ON d.player_id = l.player_id "
			+ "WHERE l.status = 'active' AND d.state = 'signed' "
			+ "AND d.from_club_id = l.parent_club_id "
			+ "AND d.kind NOT IN ('loan_converted', 'loan_option') LIMIT 20;"):
		out.append(ConstraintCommon.breach("C-LOAN-07",
			"the parent sold a player who is out on loan (%s)" % str(row.get("id", ""))))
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
