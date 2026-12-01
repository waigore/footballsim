class_name ConstraintClearance
extends RefCounted


static func ids() -> Array:
	return ["C-CLEAR-01", "C-CLEAR-02", "C-CLEAR-03", "C-CLEAR-04"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(bundle)
	return _scan()


static func _from_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if deal.is_empty():
		return out
	var deal_id := str(deal.get("id", ""))
	var state := str(deal.get("state", ""))
	var reason := str(deal.get("reason", ""))
	var cash := 0
	for row in bundle.get("ledger", []):
		if MarketFinance.CASH_KINDS.has(str(row.get("kind", ""))):
			cash += 1
	var pending := bool(bundle.get("pending", false))
	if state == "clearance_pending":
		if cash > 0:
			out.append(ConstraintCommon.breach("C-CLEAR-01",
				"a pending clearance moved cash", deal_id))
		if not pending:
			out.append(ConstraintCommon.breach("C-CLEAR-01",
				"a pending clearance has no pending registration", deal_id))
		if str(deal.get("window_id", "")) == "":
			out.append(ConstraintCommon.breach("C-CLEAR-02",
				"a clearance started with no open buying window", deal_id))
	if state == "failed" and reason == "window_closed" and str(deal.get("clears_on", "")) != "":
		out.append(ConstraintCommon.breach("C-CLEAR-02",
			"a clearance re-checked a closed window", deal_id))
	if state == "failed" and reason == "no_clearance":
		if cash > 0:
			out.append(ConstraintCommon.breach("C-CLEAR-03",
				"a refused clearance moved cash", deal_id))
		if pending:
			out.append(ConstraintCommon.breach("C-CLEAR-03",
				"a refused clearance left a pending registration", deal_id))
	if str(deal.get("god", "")) == "force" and state == "signed":
		if reason == "window_closed" and _cleared(bundle.get("events", [])):
			out.append(ConstraintCommon.breach("C-CLEAR-04",
				"a forced clearance re-imposed a closed window", deal_id))
	if str(deal.get("god", "")) == "force" and state == "failed" and reason == "no_clearance":
		if _cleared(bundle.get("events", [])):
			out.append(ConstraintCommon.breach("C-CLEAR-04",
				"a forced clearance drew the random refuse", deal_id))
	return out


static func _cleared(events: Array) -> bool:
	for row in events:
		if str(row.get("state", "")) == "agreed" and str(row.get("reason", "")) == "cleared":
			return true
	return false


static func _scan() -> Array:
	var out: Array = []
	out.append_array(_pending())
	out.append_array(_late_window())
	out.append_array(_refused())
	out.append_array(_forced())
	return out


static func _pending() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, d.window_id, COALESCE(r.state, '') AS reg FROM deal d "
	sql += "LEFT JOIN player_registration r ON r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id AND r.deal_id = d.id "
	sql += "WHERE d.state = 'clearance_pending' ORDER BY d.id LIMIT 200;"
	for row in PLDatabase.rows(sql):
		var deal_id := str(row.get("id", ""))
		var cash := _cash(deal_id)
		if cash > 0:
			out.append(ConstraintCommon.breach("C-CLEAR-01",
				"a pending clearance moved %d cash rows" % cash, deal_id))
		if str(row.get("reg", "")) != "pending":
			out.append(ConstraintCommon.breach("C-CLEAR-01",
				"a pending clearance has no pending registration (%s)" % str(row.get("reg", "")),
				deal_id))
		if str(row.get("window_id", "")) == "":
			out.append(ConstraintCommon.breach("C-CLEAR-02",
				"a clearance started with no open buying window", deal_id))
	return out


static func _late_window() -> Array:
	var out: Array = []
	var sql := "SELECT d.id FROM deal d WHERE d.state = 'failed' "
	sql += "AND d.reason = 'window_closed' AND d.clears_on <> '' ORDER BY d.id LIMIT 50;"
	for row in PLDatabase.rows(sql):
		out.append(ConstraintCommon.breach("C-CLEAR-02",
			"a clearance re-checked a closed window", str(row.get("id", ""))))
	return out


static func _refused() -> Array:
	var out: Array = []
	var sql := "SELECT d.id, COALESCE(r.state, '') AS reg FROM deal d "
	sql += "LEFT JOIN player_registration r ON r.player_id = d.player_id "
	sql += "AND r.club_id = d.to_club_id AND r.state = 'pending' "
	sql += "WHERE d.state = 'failed' AND d.reason = 'no_clearance' ORDER BY d.id LIMIT 100;"
	for row in PLDatabase.rows(sql):
		var deal_id := str(row.get("id", ""))
		if _cash(deal_id) > 0:
			out.append(ConstraintCommon.breach("C-CLEAR-03",
				"a refused clearance moved cash", deal_id))
		if str(row.get("reg", "")) == "pending":
			out.append(ConstraintCommon.breach("C-CLEAR-03",
				"a refused clearance left a pending registration", deal_id))
	return out


static func _forced() -> Array:
	var out: Array = []
	var sql := "SELECT d.id FROM deal d WHERE d.god = 'force' AND EXISTS (SELECT 1 FROM "
	sql += "deal_event e WHERE e.deal_id = d.id AND e.state = 'agreed' AND e.reason = "
	sql += "'cleared') AND ((d.state = 'signed' AND d.reason = 'window_closed') "
	sql += "OR (d.state = 'failed' AND d.reason = 'no_clearance')) ORDER BY d.id LIMIT 50;"
	for row in PLDatabase.rows(sql):
		out.append(ConstraintCommon.breach("C-CLEAR-04",
			"a forced clearance re-imposed a refusal it must skip", str(row.get("id", ""))))
	return out


static func _cash(deal_id: String) -> int:
	var marks := ConstraintCommon.marks(MarketFinance.CASH_KINDS.size())
	var binds: Array = MarketFinance.CASH_KINDS.duplicate()
	binds.append(deal_id)
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club_ledger WHERE kind IN (" + marks + ") AND deal_id = ?;",
		binds).get("n", 0))
