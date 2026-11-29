class_name ConstraintPrize
extends RefCounted


static func ids() -> Array:
	return ["C-PRIZE-01", "C-PRIZE-02"]


static func check(_ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_one_line_per_crown())
	out.append_array(_named())
	return out


static func _one_line_per_crown() -> Array:
	var out: Array = []
	var sql := "SELECT club_id, counterparty, season_index, COUNT(*) AS n FROM club_ledger "
	sql += "WHERE kind = ? GROUP BY club_id, counterparty, season_index HAVING COUNT(*) > 1 LIMIT 40;"
	for row in PLDatabase.rows(sql, [MarketFinance.KIND_PRIZE]):
		out.append(ConstraintCommon.breach("C-PRIZE-02",
			"the crown wrote %d prize lines for %s" % [int(row.get("n", 0)),
				str(row.get("counterparty", ""))]))
	return out


static func _named() -> Array:
	var out: Array = []
	var sql := "SELECT id, club_id, counterparty FROM club_ledger WHERE kind = ? "
	sql += "AND (counterparty = '' OR counterparty NOT LIKE '%:_%' AND counterparty NOT LIKE '_:%') "
	sql += "LIMIT 20;"
	for row in PLDatabase.rows(sql, [MarketFinance.KIND_PRIZE]):
		out.append(ConstraintCommon.breach("C-PRIZE-01",
			"the prize line names no competition and place or round"))
	return out
