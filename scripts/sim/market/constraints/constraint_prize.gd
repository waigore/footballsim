class_name ConstraintPrize
extends RefCounted


static func ids() -> Array:
	return ["C-PRIZE-01", "C-PRIZE-02"]


static func check(_ctx: Dictionary) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, COUNT(*) AS n FROM club_ledger "
			+ "WHERE kind = 'prize' GROUP BY club_id, counterparty, season_index "
			+ "HAVING COUNT(*) > 1 LIMIT 200;"):
		out.append(ConstraintCommon.breach("C-PRIZE-02",
			"a crown paid twice for %s" % str(row.get("counterparty", "")),
			str(row.get("club_id", ""))))
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_ledger WHERE kind = 'prize' "
			+ "AND COALESCE(counterparty, '') = '' LIMIT 200;"):
		out.append(ConstraintCommon.breach("C-PRIZE-01",
			"a prize line names no competition event", str(row.get("club_id", ""))))
	return out
