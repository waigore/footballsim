class_name ConstraintClause
extends RefCounted


const CLAUSE_SQL := "COALESCE((SELECT c.release_clause FROM player_contract c " \
	+ "WHERE c.player_id = w.player_id " \
	+ "AND c.club_id = w.from_club_id " \
	+ "AND c.start_date <= b.opened_on AND c.end_date >= b.opened_on " \
	+ "ORDER BY c.start_date DESC LIMIT 1), 0)"


static func ids() -> Array:
	return ["C-CLAUSE-01", "C-CLAUSE-02"]


static func check(_ctx: Dictionary) -> Array:
	if not MarketWarRecords.available() or not MarketContracts.available():
		return []
	return _met() + _capped()


static func _met() -> Array:
	var out: Array = []
	var sql := "SELECT b.id, b.war_id, b.fee, b.clause_met, " + CLAUSE_SQL + " AS clause "
	sql += "FROM market_bid b JOIN market_war w ON w.id = b.war_id "
	sql += "ORDER BY b.rowid DESC LIMIT 400;"
	for row in PLDatabase.rows(sql):
		var clause := int(row.get("clause", 0))
		var fee := int(row.get("fee", 0))
		var expected := 1 if clause > 0 and fee >= clause else 0
		var stored := int(row.get("clause_met", 0))
		if stored != expected:
			out.append(ConstraintCommon.breach("C-CLAUSE-02",
				"bid %s stores clause_met %d but fee %d with clause %d expects %d" % [
					str(row.get("id", "")), stored, fee, clause, expected],
				str(row.get("war_id", ""))))
	return out


static func _capped() -> Array:
	var out: Array = []
	var changed := {}
	for row in PLDatabase.rows(
			"SELECT DISTINCT war_id, bidder_id FROM market_war_event "
			+ "WHERE kind IN ('raise', 'first_option');"):
		changed["%s|%s" % [str(row.get("war_id", "")), str(row.get("bidder_id", ""))]] = true
	var sql := "SELECT b.rowid AS ord, b.id, b.war_id, b.buyer_id, b.fee, " + CLAUSE_SQL
	sql += " AS clause FROM market_bid b JOIN market_war w ON w.id = b.war_id "
	sql += "WHERE w.kind = 'permanent' AND b.fee > 0 ORDER BY b.rowid DESC LIMIT 400;"
	var rows := PLDatabase.rows(sql)
	var by_war := {}
	for raw in rows:
		var row: Dictionary = raw
		var war_id := str(row.get("war_id", ""))
		if not by_war.has(war_id):
			by_war[war_id] = []
		(by_war[war_id] as Array).append(row)
	for raw in rows:
		var row: Dictionary = raw
		var clause := int(row.get("clause", 0))
		var fee := int(row.get("fee", 0))
		if clause <= 0 or fee <= clause:
			continue
		var war_id := str(row.get("war_id", ""))
		var buyer := str(row.get("buyer_id", ""))
		if changed.has("%s|%s" % [war_id, buyer]):
			continue
		if _has_rival(by_war[war_id], row, clause):
			continue
		out.append(ConstraintCommon.breach("C-CLAUSE-01",
			"bid %s opened at %d above the %d clause with no earlier rival at the clause"
			% [str(row.get("id", "")), fee, clause], war_id))
	return out


static func _has_rival(rows: Array, bid: Dictionary, clause: int) -> bool:
	var ord := int(bid.get("ord", 0))
	var buyer := str(bid.get("buyer_id", ""))
	for raw in rows:
		var other: Dictionary = raw
		if int(other.get("ord", 0)) >= ord:
			continue
		if str(other.get("buyer_id", "")) == buyer:
			continue
		if int(other.get("fee", 0)) >= clause:
			return true
	return false
