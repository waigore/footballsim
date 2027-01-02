class_name FastOnlyPrizeScopes
extends RefCounted


static func ledger(ctx: Dictionary, id: String, prefixes: Array) -> Array:
	var found: Array = []
	if not PLDatabase.table_exists("club_finance"):
		return found
	var fast: Array = _fast_competitions(ctx)
	if fast.is_empty():
		return found
	var clauses: Array = []
	for raw in prefixes:
		clauses.append("l.counterparty LIKE '" + str(raw) + ":%'")
	var markers: Array = []
	var binds: Array = [MarketFinance.KIND_PRIZE]
	for raw in fast:
		markers.append("?")
		binds.append(str(raw))
	var query := "SELECT l.club_id AS club_id, l.counterparty AS counterparty "
	query += "FROM club_ledger l JOIN club c ON c.id = l.club_id WHERE l.kind = ? "
	query += "AND (" + " OR ".join(clauses) + ") "
	query += "AND c.competition_id IN (" + ", ".join(markers) + ") "
	query += "AND NOT EXISTS (SELECT 1 FROM club_finance f WHERE f.club_id = l.club_id);"
	for row in PLDatabase.rows(query, binds):
		found.append(ConstraintDomain.breach(id,
			"%s received a prize for %s without a club_finance row"
			% [str(row["club_id"]), str(row["counterparty"])]))
	return found


static func _fast_competitions(ctx: Dictionary) -> Array:
	var out: Array = []
	if ctx.has("fast_competitions"):
		for raw in (ctx["fast_competitions"] as Array):
			out.append(str(raw))
		return out
	var details: Dictionary = LeagueSaveSchema.active_details()
	var detail: Dictionary = details.get("detail", {})
	for raw in (details.get("actives", []) as Array):
		if str(detail.get(str(raw), "full")) == "fast":
			out.append(str(raw))
	return out
