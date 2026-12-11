class_name MarketDealRecords
extends RefCounted


const TABLE := "deal"
const EVENT_TABLE := "deal_event"
const REGISTRATION := "player_registration"

const PROPOSED := "proposed"
const NEGOTIATING := "negotiating"
const AGREED := "agreed"
const CLEARANCE_PENDING := "clearance_pending"
const SIGNED := "signed"
const WITHDRAWN := "withdrawn"
const FAILED := "failed"
const BLOCKED := "blocked"

const LIVE := [PROPOSED, NEGOTIATING, AGREED, CLEARANCE_PENDING]

const FIELDS := ["id", "kind", "season_index", "state", "from_club_id", "to_club_id", "player_id",
	"fee", "wage", "signing_bonus", "agent_fee", "years", "sell_on", "window_id", "reason",
	"god", "opened_on", "signed_on", "clears_on", "deal_terms", "war_id"]


static func available() -> bool:
	return PLDatabase.table_exists(TABLE)


static func next_id(player_id: String, date: String) -> String:
	var count := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM deal WHERE player_id = ? AND opened_on = ?;",
		[player_id, date]).get("n", 0))
	return "deal:%s:%s:%d" % [player_id, date, count + 1]


static func create(row: Dictionary) -> bool:
	if not available() or str(row.get("id", "")) == "":
		return false
	var marks := PackedStringArray()
	var values: Array = []
	for key in FIELDS:
		marks.append("?")
		values.append(row.get(key, ""))
	if not PLDatabase.execute(
			"INSERT INTO deal (" + ", ".join(PackedStringArray(FIELDS)) + ") VALUES ("
			+ ", ".join(marks) + ");", values):
		return false
	return true


static func load(deal_id: String) -> Dictionary:
	if deal_id == "" or not available():
		return {}
	return PLDatabase.row("SELECT * FROM deal WHERE id = ?;", [deal_id])


static func signed_movers(season_index: int, limit: int) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT d.*, COALESCE(p.name, d.player_id) AS player_name, "
		+ "COALESCE(fc.name, '') AS from_name, COALESCE(tc.name, '') AS to_name "
		+ "FROM deal d LEFT JOIN player p ON p.id = d.player_id "
		+ "LEFT JOIN club fc ON fc.id = d.from_club_id LEFT JOIN club tc ON tc.id = d.to_club_id "
		+ "WHERE d.season_index = ? AND d.state = 'signed' "
		+ "ORDER BY d.fee DESC, d.id LIMIT ?;", [season_index, maxi(limit, 1)])


static func free_agents(limit: int) -> Array:
	if not available():
		return []
	return PLDatabase.rows(
		"SELECT p.id, p.name, p.pos, p.ovr, p.club_id, "
		+ "(SELECT c.club_id FROM player_contract c WHERE c.player_id = p.id "
		+ "ORDER BY c.end_date DESC LIMIT 1) AS last_club FROM player p "
		+ "WHERE 1" + PlayerRoster.senior()
		+ " AND NOT EXISTS (SELECT 1 FROM player_contract c "
		+ "WHERE c.player_id = p.id AND c.status = 'active') "
		+ "ORDER BY p.ovr DESC, p.id LIMIT ?;", [maxi(limit, 1)])


static func update(deal_id: String, fields: Dictionary) -> bool:
	if deal_id == "" or fields.is_empty():
		return false
	var sets := PackedStringArray()
	var values: Array = []
	for key in fields:
		if not FIELDS.has(str(key)):
			continue
		sets.append(str(key) + " = ?")
		values.append(fields[key])
	if sets.is_empty():
		return false
	values.append(deal_id)
	return PLDatabase.execute(
		"UPDATE deal SET " + ", ".join(sets) + " WHERE id = ?;", values)


static func write_state(deal_id: String, state: String, date: String,
		reason: String = "") -> bool:
	var fields := {"state": state, "reason": reason}
	if state == SIGNED:
		fields["signed_on"] = date
	return update(deal_id, fields)


static func set_state(deal_id: String, state: String, date: String, reason: String = "") -> bool:
	if not write_state(deal_id, state, date, reason):
		return false
	if not event(deal_id, date, state, reason):
		return false
	MarketNews.on_state(deal_id, state, date)
	return true


static func event(deal_id: String, date: String, state: String, reason: String = "") -> bool:
	if deal_id == "" or not available():
		return false
	return PLDatabase.execute(
		"INSERT INTO deal_event (deal_id, date, state, reason) VALUES (?, ?, ?, ?);",
		[deal_id, date, state, reason])


static func events(deal_id: String) -> Array:
	if deal_id == "" or not available():
		return []
	return PLDatabase.rows(
		"SELECT date, state, reason FROM deal_event WHERE deal_id = ? ORDER BY id;", [deal_id])


static func live_for(player_id: String, exclude: String = "") -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM deal WHERE player_id = ? AND state IN ('proposed', 'negotiating', "
		+ "'agreed', 'clearance_pending') AND id <> ? ORDER BY opened_on DESC, id DESC LIMIT 1;",
		[player_id, exclude])


static func last_for(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM deal WHERE player_id = ? ORDER BY rowid DESC LIMIT 1;", [player_id])


static func vetoed(player_id: String, to_club_id: String, window_id: String) -> bool:
	if player_id == "" or window_id == "" or not available():
		return false
	return not PLDatabase.row(
		"SELECT id FROM deal WHERE player_id = ? AND to_club_id = ? AND window_id = ? "
		+ "AND state = 'blocked' LIMIT 1;", [player_id, to_club_id, window_id]).is_empty()


static func war_blocked(player_id: String, window_id: String) -> bool:
	if player_id == "" or window_id == "" or not available():
		return false
	return not PLDatabase.row(
		"SELECT player_id FROM market_war_block WHERE player_id = ? AND window_id = ? LIMIT 1;",
		[player_id, window_id]).is_empty()


static func active_contract(player_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM player_contract WHERE player_id = ? AND status = 'active' "
		+ "ORDER BY start_date DESC LIMIT 1;", [player_id])


static func registration(player_id: String, competition_id: String) -> Dictionary:
	if player_id == "" or not available():
		return {}
	return PLDatabase.row(
		"SELECT * FROM player_registration WHERE player_id = ? AND competition_id = ?;",
		[player_id, competition_id])
