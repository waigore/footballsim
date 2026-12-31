class_name MarketWarRecords
extends RefCounted


const WAR := "market_war"
const BID := "market_bid"
const EVENT := "market_war_event"
const BLOCK := "market_war_block"

const OPEN := "open"
const SETTLED := "settled"
const COLLAPSED := "collapsed"
const BLOCKED := "blocked"
const EXPIRED := "expired"

const ACTIVE := "active"
const WITHDRAWN := "withdrawn"
const LOST := "lost"
const WON := "won"
const INVALID := "invalid"


static func available() -> bool:
	return PLDatabase.table_exists("market_war")


static func load(war_id: String) -> Dictionary:
	if war_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM market_war WHERE id = ?;", [war_id])


static func bids(war_id: String, only_active: bool = false) -> Array:
	if war_id == "" or not available():
		return []
	var sql := "SELECT * FROM market_bid WHERE war_id = ?"
	if only_active:
		sql += " AND state = 'active'"
	sql += " ORDER BY opened_on, id;"
	return PLDatabase.rows(sql, [war_id])


static func events(war_id: String) -> Array:
	if war_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT date, kind, bidder_id, detail FROM market_war_event WHERE war_id = ? "
		+ "ORDER BY id;", [war_id])


static func live_for(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM market_war WHERE player_id = ? AND state = 'open' "
		+ "ORDER BY opens_on DESC, id DESC LIMIT 1;", [player_id])


static func open_board(season_index: int, limit: int) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT w.*, COALESCE(p.name, w.player_id) AS player_name, "
		+ "COALESCE(c.name, '') AS seller_name, "
		+ "(SELECT COUNT(*) FROM market_bid b WHERE b.war_id = w.id AND b.state = 'active') "
		+ "AS bidders, (SELECT MAX(fee) FROM market_bid b WHERE b.war_id = w.id "
		+ "AND b.state = 'active') AS lead FROM market_war w "
		+ "LEFT JOIN player p ON p.id = w.player_id LEFT JOIN club c ON c.id = w.from_club_id "
		+ "WHERE w.season_index = ? AND w.state = 'open' "
		+ "ORDER BY w.closes_on, lead DESC, w.id LIMIT ?;", [season_index, maxi(limit, 1)])


static func recent_board(season_index: int, since: String, limit: int) -> Array:
	if since == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT w.*, COALESCE(p.name, w.player_id) AS player_name, "
		+ "COALESCE(c.name, '') AS seller_name FROM market_war w "
		+ "LEFT JOIN player p ON p.id = w.player_id LEFT JOIN club c ON c.id = w.from_club_id "
		+ "WHERE w.season_index = ? AND w.state <> 'open' AND w.closes_on >= ? "
		+ "ORDER BY w.closes_on DESC, w.id LIMIT ?;", [season_index, since, maxi(limit, 1)])


static func open_for_club(club_id: String) -> Array:
	if club_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT w.* FROM market_war w WHERE w.state = 'open' AND "
		+ "(w.from_club_id = ? OR EXISTS (SELECT 1 FROM market_bid b WHERE b.war_id = w.id "
		+ "AND b.buyer_id = ? AND b.state = 'active')) ORDER BY w.closes_on, w.id;",
		[club_id, club_id])


static func blocked(player_id: String, window_id: String) -> bool:
	if player_id == "" or window_id == "" or not available():
		return false
	return not PLDatabase.row(
		"SELECT player_id FROM market_war_block WHERE player_id = ? AND window_id = ? LIMIT 1;",
		[player_id, window_id]).is_empty()


static func count_active(club_id: String) -> int:
	if club_id == "":
		return 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_bid b JOIN market_war w ON w.id = b.war_id "
		+ "WHERE b.buyer_id = ? AND b.state = 'active' AND w.state = 'open';",
		[club_id]).get("n", 0))


static func active_bid(war_id: String, buyer_id: String) -> Dictionary:
	if war_id == "" or buyer_id == "":
		return {}
	return PLDatabase.row(
		"SELECT * FROM market_bid WHERE war_id = ? AND buyer_id = ? AND state = 'active' LIMIT 1;",
		[war_id, buyer_id])


static func add_bid(war_id: String, buyer_id: String, terms: Dictionary, date: String) -> String:
	var count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_bid WHERE war_id = ?;", [war_id]).get("n", 0))
	var bid_id := "bid:%s:%s:%d" % [war_id, date, count + 1]
	var fee := int(terms.get("fee", 0))
	var ok := PLDatabase.execute(
		"INSERT INTO market_bid (id, war_id, buyer_id, fee, wage, years, agent_fee, signing_bonus, "
		+ "sell_on, loan_fee, obligation_kind, buy_fee, clause_met, state, reason, opened_on, "
		+ "updated_on, rationale) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 'active', '', ?, "
		+ "?, ?);",
		[bid_id, war_id, buyer_id, fee, int(terms.get("wage", 0)),
		 int(terms.get("years", 1)), int(terms.get("agent_fee", 0)),
		 int(terms.get("signing_bonus", 0)), float(terms.get("sell_on", 0.0)),
		 int(terms.get("loan_fee", 0)), str(terms.get("obligation_kind", "none")),
		 int(terms.get("buy_fee", 0)), _clause_met(war_id, fee), date, date,
		 MarketRationale.normalize(terms.get("rationale", ""))])
	return bid_id if ok else ""


static func _clause_met(war_id: String, fee: int) -> int:
	var war := MarketWarRecords.load(war_id)
	var player_id := str(war.get("player_id", ""))
	return 1 if MarketAttribution.clause_met(player_id, fee) else 0


static func set_war(war_id: String, fields: Dictionary) -> void:
	var allowed := ["season_index", "player_id", "from_club_id", "kind", "window_id", "country",
		"opens_on", "closes_on", "state", "winner_bid_id", "winner_deal_id", "ask", "god"]
	var sets := PackedStringArray()
	var values: Array = []
	for key in fields:
		if not allowed.has(str(key)):
			continue
		sets.append(str(key) + " = ?")
		values.append(fields[key])
	if sets.is_empty() or war_id == "":
		return
	values.append(war_id)
	PLDatabase.execute("UPDATE market_war SET " + ", ".join(sets) + " WHERE id = ?;", values)


static func set_bid(bid_id: String, fields: Dictionary) -> void:
	var allowed := ["fee", "wage", "years", "agent_fee", "signing_bonus", "sell_on", "loan_fee",
		"obligation_kind", "buy_fee", "clause_met", "state", "reason", "updated_on"]
	var next := fields.duplicate()
	if next.has("fee"):
		var bid := PLDatabase.row("SELECT war_id FROM market_bid WHERE id = ?;", [bid_id])
		if not bid.is_empty():
			next["clause_met"] = _clause_met(str(bid.get("war_id", "")),
				int(next.get("fee", 0)))
	var sets := PackedStringArray()
	var values: Array = []
	for key in next:
		if not allowed.has(str(key)):
			continue
		sets.append(str(key) + " = ?")
		values.append(next[key])
	if sets.is_empty() or bid_id == "":
		return
	values.append(bid_id)
	PLDatabase.execute("UPDATE market_bid SET " + ", ".join(sets) + " WHERE id = ?;", values)


static func event(war_id: String, date: String, kind: String, bidder: String,
		detail: String) -> void:
	PLDatabase.execute(
		"INSERT INTO market_war_event (war_id, date, kind, bidder_id, detail) "
		+ "VALUES (?, ?, ?, ?, ?);", [war_id, date, kind, bidder, detail])


static func answer(war_id: String) -> Dictionary:
	var war: Dictionary = MarketWarRecords.load(war_id)
	if war.is_empty():
		return {"ok": false, "reason": "no_war"}
	var state := str(war.get("state", ""))
	return {
		"ok": state == OPEN, "war": war_id, "state": state,
		"player": str(war.get("player_id", "")), "from": str(war.get("from_club_id", "")),
		"kind": str(war.get("kind", "")), "window_id": str(war.get("window_id", "")),
		"opens_on": str(war.get("opens_on", "")), "closes_on": str(war.get("closes_on", "")),
		"winner_bid_id": str(war.get("winner_bid_id", "")),
		"winner_deal_id": str(war.get("winner_deal_id", "")),
		"ask": int(war.get("ask", 0)), "god": str(war.get("god", "")),
		"bidders": bids(war_id).size(), "events": events(war_id).size(),
	}
