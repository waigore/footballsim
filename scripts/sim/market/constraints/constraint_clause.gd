class_name ConstraintClause
extends RefCounted


const CLAUSE_SQL := "COALESCE((SELECT c.release_clause FROM player_contract c " \
	+ "WHERE c.player_id = w.player_id " \
	+ "AND c.club_id = w.from_club_id " \
	+ "ORDER BY (c.start_date <= b.opened_on AND c.end_date >= b.opened_on) DESC, " \
	+ "c.start_date ASC LIMIT 1), 0)"


static func ids() -> Array:
	return ["C-CLAUSE-01", "C-CLAUSE-02", "C-CLAUSE-03"]


static func check(ctx: Dictionary = {}) -> Array:
	if not MarketWarRecords.available() or not MarketContracts.available():
		return []
	return _met() + _capped() + _stored(ctx)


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


static func _stored(_ctx: Dictionary = {}) -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("player_contract"):
		return out
	var mark := MarketClauses.marker()
	if mark < 0:
		return out
	var prohibited := MarketClauses.associations("prohibited_associations")
	var mandatory := MarketClauses.associations("mandatory_associations")
	var floor_value := MarketRules.count("clause", "floor", 100000)
	var threshold := MarketRules.count("clause", "round_major_threshold", 1000000)
	var major := maxi(MarketRules.count("clause", "round_major", 100000), 1)
	var minor := maxi(MarketRules.count("clause", "round_minor", 10000), 1)
	for raw in PLDatabase.rows(
			"SELECT player_id, release_clause FROM player_contract "
			+ "WHERE rowid > ? AND release_clause > 0 AND release_clause < ? "
			+ "ORDER BY rowid LIMIT 400;", [mark, floor_value]):
		var row: Dictionary = raw
		out.append(ConstraintCommon.breach("C-CLAUSE-03",
			"the %d clause on %s is below the %d floor" % [int(row.get("release_clause", 0)),
				str(row.get("player_id", "")), floor_value], str(row.get("player_id", ""))))
	for raw in PLDatabase.rows(
			"SELECT player_id, release_clause FROM player_contract WHERE rowid > ? "
			+ "AND release_clause > 0 AND ((release_clause >= ? AND release_clause % ? <> 0) "
			+ "OR (release_clause < ? AND release_clause % ? <> 0)) ORDER BY rowid LIMIT 400;",
			[mark, threshold, major, threshold, minor]):
		var row: Dictionary = raw
		out.append(ConstraintCommon.breach("C-CLAUSE-03",
			"the %d clause on %s is not rounded to the configured step"
			% [int(row.get("release_clause", 0)), str(row.get("player_id", ""))],
			str(row.get("player_id", ""))))
	if (prohibited.is_empty() and mandatory.is_empty()) or not PLDatabase.table_exists("club"):
		return out
	var names := {}
	for code in MarketWindows.codes():
		names[MarketWindows.name(str(code))] = str(code)
	var assoc_cache := {}
	var assoc_by_club := {}
	for crow in PLDatabase.rows("SELECT id, competition_id, country FROM club;"):
		var c: Dictionary = crow
		var key := "%s|%s" % [str(c.get("competition_id", "")), str(c.get("country", ""))]
		if not assoc_cache.has(key):
			assoc_cache[key] = _association_of(str(c.get("competition_id", "")),
				str(c.get("country", "")), names)
		assoc_by_club[str(c.get("id", ""))] = str(assoc_cache[key])
	for crow in PLDatabase.rows(
			"SELECT c.club_id, MIN(c.player_id) AS player_id, COUNT(*) AS n, "
			+ "SUM(CASE WHEN c.release_clause > 0 THEN 1 ELSE 0 END) AS with_clause "
			+ "FROM player_contract c WHERE c.rowid > ? GROUP BY c.club_id;", [mark]):
		var row: Dictionary = crow
		var club_id := str(row.get("club_id", ""))
		var association := str(assoc_by_club.get(club_id, ""))
		var positive := int(row.get("with_clause", 0))
		var player_id := str(row.get("player_id", ""))
		if prohibited.has(association) and positive > 0:
			out.append(ConstraintCommon.breach("C-CLAUSE-03",
				"%d contract(s) at a prohibited %s club carry a clause, such as %s"
				% [positive, association, player_id], player_id))
		elif mandatory.has(association) and positive < int(row.get("n", 0)):
			out.append(ConstraintCommon.breach("C-CLAUSE-03",
				"%d contract(s) at a mandatory %s club carry no clause, such as %s"
				% [int(row.get("n", 0)) - positive, association, player_id], player_id))
	return out


static func creation_breaches(low: int, high: int, seed_value: int = -1) -> Array:
	var out: Array = []
	if high <= low or not PLDatabase.table_exists("player_contract") \
			or not PLDatabase.table_exists("player"):
		return out
	var seed := seed_value if seed_value >= 0 else MarketClauses.db_seed()
	var from_row := low
	var names := {}
	for code in MarketWindows.codes():
		names[MarketWindows.name(str(code))] = str(code)
	var assoc_cache := {}
	for raw in PLDatabase.rows(
			"SELECT c.player_id, c.start_date, c.end_date, c.release_clause, "
			+ "p.pos, p.role, p.ovr, p.age, p.extras, COALESCE(d.potential, 0) AS dev_potential, "
			+ "COALESCE(cl.competition_id, '') AS competition_id, COALESCE(cl.country, '') AS country "
			+ "FROM player_contract c JOIN player p ON p.id = c.player_id "
			+ "LEFT JOIN club cl ON cl.id = c.club_id "
			+ "LEFT JOIN player_development d ON d.player_id = p.id "
			+ "WHERE c.rowid > ? AND c.rowid <= ? ORDER BY c.rowid;", [from_row, high]):
		var row: Dictionary = raw
		var player_id := str(row.get("player_id", ""))
		var comp := str(row.get("competition_id", ""))
		var country := str(row.get("country", ""))
		var key := "%s|%s" % [comp, country]
		if not assoc_cache.has(key):
			assoc_cache[key] = _association_of(comp, country, names)
		var association := str(assoc_cache[key])
		var clause := int(row.get("release_clause", 0))
		var start_date := str(row.get("start_date", ""))
		if clause <= 0:
			if MarketClauses.holds(seed, player_id, start_date, association):
				out.append(ConstraintCommon.breach("C-CLAUSE-03",
					"the clause on %s is 0 but the rule expects one" % player_id, player_id))
			continue
		var ovr := int(row.get("ovr", 0))
		var potential := MarketClauses.resolve_potential(ovr,
			int(row.get("dev_potential", 0)), row.get("extras", null))
		var expected := MarketClauses.price({"id": player_id,
			"pos": str(row.get("pos", row.get("role", ""))),
			"role": str(row.get("role", "")), "ovr": ovr,
			"age": int(row.get("age", 0))},
			{"competition_id": comp, "country": country}, start_date,
			str(row.get("end_date", "")), seed, potential)
		if clause != expected:
			out.append(ConstraintCommon.breach("C-CLAUSE-03",
				"the clause on %s is %d but the rule expects %d" % [player_id, clause, expected],
				player_id))
	return out


static func _association_of(competition_id: String, country: String,
		names: Dictionary) -> String:
	var linked := LeagueTiers.country_of(competition_id)
	if linked != "" and names.has(linked):
		return str(names[linked])
	return country if MarketWindows.known(country) else ""
