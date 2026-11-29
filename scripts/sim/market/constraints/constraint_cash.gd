class_name ConstraintCash
extends RefCounted


const KINDS := ["permanent", "free_agent"]


static func ids() -> Array:
	return ["C-CASH-01"]


static func check(ctx: Dictionary) -> Array:
	var bundle: Dictionary = ctx.get("bundle", {})
	if not bundle.is_empty():
		return _from_bundle(bundle)
	var out: Array = []
	var sql := "SELECT d.id, COALESCE(f.cash, 0) AS cash, COALESCE(f.in_arrears, 0) AS red FROM deal d "
	sql += "LEFT JOIN club_finance f ON f.club_id = d.to_club_id "
	sql += "WHERE d.state = 'signed' AND d.god <> 'force' "
	sql += "AND d.kind IN ('permanent', 'free_agent') ORDER BY d.id LIMIT 400;"
	for row in PLDatabase.rows(sql):
		if int(row.get("cash", 0)) >= 0 or int(row.get("red", 0)) != 0:
			continue
		out.append(ConstraintCommon.breach("C-CASH-01",
			"the buyer closed the deal %d in the red" % int(row.get("cash", 0)),
			str(row.get("id", ""))))
	return out


static func _from_bundle(bundle: Dictionary) -> Array:
	var out: Array = []
	var deal: Dictionary = bundle.get("deal", {})
	if str(deal.get("state", "")) != "signed" or str(deal.get("god", "")) == "force":
		return out
	if not KINDS.has(str(deal.get("kind", ""))):
		return out
	if int(deal.get("buyer_arrears", 0)) != 0:
		return out
	if int(deal.get("buyer_cash", 0)) < 0:
		out.append(ConstraintCommon.breach("C-CASH-01",
			"the buyer closed the deal %d in the red" % int(deal.get("buyer_cash", 0)),
			str(deal.get("id", ""))))
	return out
