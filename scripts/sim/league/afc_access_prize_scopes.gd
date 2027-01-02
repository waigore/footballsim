class_name AfcAccessPrizeScopes
extends RefCounted


static func prizes(ctx: Dictionary) -> Array:
	var found: Array = []
	for cid in LeagueAfc.IDS:
		if LeagueAfcPrize.rule(str(cid)).is_empty():
			found.append(_breach(AfcAccessConstraints.ID_PRIZES,
				"%s has no AFC prize table" % str(cid)))
	for row in PLDatabase.rows(
			"SELECT club_id, counterparty, season_index, COUNT(*) AS n, MIN(amount) AS lo "
			+ "FROM club_ledger WHERE kind = ? AND (counterparty LIKE 'ACLE:%' "
			+ "OR counterparty LIKE 'ACL2:%') GROUP BY club_id, counterparty, season_index;",
			[MarketFinance.KIND_PRIZE]):
		if int(row.get("n", 0)) > 1:
			found.append(_breach(AfcAccessConstraints.ID_PRIZES,
				"%s paid %d times for %s"
				% [str(row["club_id"]), int(row["n"]), str(row["counterparty"])]))
		if int(row.get("lo", 0)) <= 0:
			found.append(_breach(AfcAccessConstraints.ID_PRIZES,
				"%s received a non-positive prize for %s"
				% [str(row["club_id"]), str(row["counterparty"])]))
	found.append_array(FastOnlyPrizeScopes.ledger(ctx, AfcAccessConstraints.ID_PRIZES,
		["ACLE", "ACL2"]))
	return found


static func _breach(id: String, detail: String) -> Dictionary:
	return AfcAccessConstraints.breach(id, detail)
