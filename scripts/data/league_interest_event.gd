class_name LeagueInterestEvent
extends RefCounted


const KIND_INJURY := "injury"
const KIND_SUSPENSION := "suspension"
const KIND_TRANSFER := "transfer"
const KIND_JOB := "job"

const TRANSFER_KINDS := [
	"signed", "forced", "war_resolved", "interest_open", "bid_raised", "bid_withdrawn",
	"failed", "blocked", "war_collapsed", "war_blocked", "loan", "loan_converted",
	"loan_option", "loan_recall", "loan_expiry", "unregistered", "shed", "relisted",
	"released", "ffp_embargo", "ffp_lift", "ffp_book", "ffp_clear", "rumour",
]

const JOB_KINDS := [
	"sack", "appoint", "poach", "promote", "retire", "expire", "resign", "mutual",
	"review", "trophy",
]

const SAGA_KEY_SQL := "CASE WHEN e.ref_kind = 'war' AND e.ref_id <> '' THEN 'war|' || " \
	+ "e.ref_id WHEN e.ref_kind = 'deal' AND e.ref_id <> '' THEN CASE WHEN " \
	+ "COALESCE(d.war_id, '') <> '' THEN 'war|' || d.war_id ELSE 'deal|' || e.ref_id END " \
	+ "ELSE '' END"


static func available() -> bool:
	return PLDatabase.table_exists("interest_event")


static func add(save: LeagueSave, kind: String, subkind: String, date: String,
		club_id: String, other_club_id: String = "", player_id: String = "",
		manager_id: String = "", ref_kind: String = "", ref_id: String = "",
		payload: String = "", dedupe: String = "") -> bool:
	if save == null or kind == "" or date == "":
		return false
	if not LeagueInterest.ready(save):
		return false
	var key := dedupe
	if key == "":
		key = "%s|%s|%s|%s|%s|%s|%s" % [kind, date, club_id, other_club_id, player_id,
			manager_id, ref_id]
	var season := save.season_index()
	return PLDatabase.execute(
		"INSERT OR IGNORE INTO interest_event (season_index, date, kind, subkind, club_id, "
		+ "other_club_id, player_id, manager_id, ref_kind, ref_id, payload, viewed, dedupe_key) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, 0, ?);",
		[season, date, kind, subkind, club_id, other_club_id, player_id, manager_id,
			ref_kind, ref_id, payload, key])


static func is_transfer(kind: String) -> bool:
	return kind == KIND_TRANSFER or TRANSFER_KINDS.has(kind)


static func capture_injury(save: LeagueSave, date: String, club_id: String,
		player_id: String, grade: String, days: int, due_on: String) -> bool:
	if not LeagueInterest.follows(save, club_id):
		return false
	var payload := JSON.stringify({"grade": grade, "days": days, "due_on": due_on})
	return add(save, KIND_INJURY, grade, date, club_id, "", player_id, "", "absence",
		"%s|%s" % [player_id, date], payload,
		"injury|%s|%s|%s" % [player_id, date, club_id])


static func capture_suspension(save: LeagueSave, date: String, club_id: String,
		player_id: String, reason: String, matches: int, competition_id: String) -> bool:
	if not LeagueInterest.follows(save, club_id):
		return false
	var payload := JSON.stringify({"matches": matches, "competition": competition_id})
	return add(save, KIND_SUSPENSION, reason, date, club_id, "", player_id, "", "absence",
		"%s|%s" % [player_id, date], payload,
		"suspension|%s|%s|%s" % [player_id, date, club_id])


static func capture_transfer(save: LeagueSave, date: String, kind: String, club_id: String,
		other_club_id: String, player_id: String, ref_kind: String, ref_id: String,
		detail: String = "", extra: Dictionary = {}) -> bool:
	if not LeagueInterest.follows(save, club_id):
		return false
	if not LeagueInterestAlerts.allows_kind(
			LeagueInterestAlerts.mask_for(save, club_id), kind):
		return false
	var payload := {"detail": detail}
	for key in extra:
		payload[str(key)] = extra[key]
	var dedupe := "transfer|%s|%s|%s|%s|%s|%s|%s" % [ref_kind, ref_id, kind, club_id,
		other_club_id, player_id, date]
	return add(save, KIND_TRANSFER, kind, date, club_id, other_club_id, player_id, "",
		ref_kind, ref_id, JSON.stringify(payload), dedupe)


static func capture_job(save: LeagueSave, date: String, kind: String, club_id: String,
		manager_id: String, from_club_id: String, detail: String, news_id: int) -> bool:
	if not LeagueInterest.follows(save, club_id):
		return false
	var payload := JSON.stringify({"from_club_id": from_club_id, "detail": detail})
	return add(save, KIND_JOB, kind, date, club_id, from_club_id, "", manager_id, "job_news",
		str(news_id), payload, "job|%s|%s|%s|%s" % [kind, date, club_id, manager_id])


static func unviewed(save: LeagueSave, date: String) -> Array:
	if save == null or date == "" or not available():
		return []
	var rows := PLDatabase.rows(
		"SELECT e.* FROM interest_event e JOIN league_interest i ON i.club_id = e.club_id "
		+ "WHERE e.viewed = 0 AND e.date <= ? ORDER BY e.date, e.id;", [date])
	var out: Array = []
	for row in rows:
		var row_kind := str(row.get("kind", ""))
		if is_transfer(row_kind):
			var detail := str(row.get("subkind", "")) if row_kind == KIND_TRANSFER \
				else row_kind
			if not LeagueInterestAlerts.allows_kind(
					LeagueInterestAlerts.mask_for(save, str(row.get("club_id", ""))), detail):
				continue
		out.append(row)
	return out


static func mark_viewed(save: LeagueSave, date: String) -> int:
	if save == null or date == "" or not available():
		return 0
	save.ensure_open()
	var rows := PLDatabase.rows(
		"SELECT e.id FROM interest_event e JOIN league_interest i ON i.club_id = e.club_id "
		+ "WHERE e.viewed = 0 AND e.date <= ?;", [date])
	if rows.is_empty():
		return 0
	var ids: Array = []
	for row in rows:
		ids.append(int(row["id"]))
	var marks := PackedStringArray()
	for i in range(ids.size()):
		marks.append("?")
	PLDatabase.execute(
		"UPDATE interest_event SET viewed = 1 WHERE id IN (" + ", ".join(marks) + ");", ids)
	return ids.size()


static func count(save: LeagueSave, viewed: int = -1) -> int:
	if save == null or not available():
		return 0
	var sql := ("SELECT COUNT(*) AS n FROM interest_event e "
		+ "JOIN league_interest i ON i.club_id = e.club_id")
	var binds: Array = []
	if viewed >= 0:
		sql += " WHERE e.viewed = ?"
		binds.append(viewed)
	return int(PLDatabase.row(sql + ";", binds).get("n", 0))


static func feed(save: LeagueSave, limit: int = 200) -> Array:
	if save == null or not available():
		return []
	save.ensure_open()
	return PLDatabase.rows(_base_select()
		+ " ORDER BY e.viewed ASC, e.date DESC, e.id DESC LIMIT ?;", [maxi(limit, 1)])


static func sagas(save: LeagueSave, keys: Array) -> Array:
	if save == null or not available() or keys.is_empty():
		return []
	save.ensure_open()
	var marks := _marks(keys.size())
	var binds: Array = []
	for key in keys:
		binds.append(str(key))
	return PLDatabase.rows("SELECT * FROM (" + _base_select() + ") WHERE saga_key IN ("
		+ marks + ") ORDER BY date, id;", binds)


static func saga_context(keys: Array) -> Dictionary:
	var out := {"deals": {}, "wars": {}, "clubs": {}, "players": {}}
	var deal_ids: Array = []
	var war_ids: Array = []
	for raw in keys:
		var key := str(raw)
		var cut := key.find("|")
		if cut <= 0:
			continue
		var kind := key.substr(0, cut)
		var ref_id := key.substr(cut + 1)
		if kind == "deal" and ref_id != "" and not deal_ids.has(ref_id):
			deal_ids.append(ref_id)
		elif kind == "war" and ref_id != "" and not war_ids.has(ref_id):
			war_ids.append(ref_id)
	var club_ids: Array = []
	var player_ids: Array = []
	if not deal_ids.is_empty() and PLDatabase.table_exists("deal"):
		for row in PLDatabase.select_in("SELECT * FROM deal WHERE", "id", deal_ids):
			var deal: Dictionary = row
			out["deals"][str(deal.get("id", ""))] = deal
			_push_id(club_ids, str(deal.get("from_club_id", "")))
			_push_id(club_ids, str(deal.get("to_club_id", "")))
			_push_id(player_ids, str(deal.get("player_id", "")))
	if not war_ids.is_empty() and PLDatabase.table_exists("market_war"):
		var sql := "SELECT w.*, COALESCE(wd.fee, 0) AS fee, "
		sql += "COALESCE(wb.clause_met, 0) AS clause_met, "
		sql += "COALESCE(wd.to_club_id, wb.buyer_id, (SELECT b.buyer_id "
		sql += "FROM market_bid b WHERE b.war_id = w.id AND b.state = 'active' "
		sql += "ORDER BY b.fee DESC, b.id LIMIT 1), '') AS buyer_id, "
		sql += "COALESCE(wd.player_id, w.player_id) AS resolved_player_id, "
		sql += "COALESCE(NULLIF(NULLIF(wd.rationale, ''), '{}'), NULLIF(NULLIF(wb.rationale, "
		sql += "'')"
		sql += ", '{}'), (SELECT b.rationale FROM market_bid b WHERE b.war_id = w.id AND "
		sql += "b.state = 'active' ORDER BY b.fee DESC, b.id LIMIT 1), '{}') AS rationale "
		sql += "FROM market_war w "
		sql += "LEFT JOIN deal wd ON wd.id = w.winner_deal_id "
		sql += "LEFT JOIN market_bid wb ON wb.id = w.winner_bid_id WHERE w.id IN ("
		sql += _marks(war_ids.size()) + ");"
		for row in PLDatabase.rows(sql, war_ids):
			var war: Dictionary = row
			out["wars"][str(war.get("id", ""))] = war
			_push_id(club_ids, str(war.get("from_club_id", "")))
			_push_id(club_ids, str(war.get("buyer_id", "")))
			_push_id(player_ids, str(war.get("resolved_player_id", "")))
	if not club_ids.is_empty() and PLDatabase.table_exists("club"):
		out["clubs"] = PLRepository.shared().club_names_by_ids(club_ids)
	if not player_ids.is_empty() and PLDatabase.table_exists("player"):
		out["players"] = PLRepository.shared().player_names_by_ids(player_ids)
	return out


static func _base_select() -> String:
	var sql := "SELECT e.*, c.name AS club_name, o.name AS other_name, p.name AS player_name, "
	sql += "m.name AS manager_name, " + SAGA_KEY_SQL + " AS saga_key FROM interest_event e "
	sql += "LEFT JOIN club c ON c.id = e.club_id "
	sql += "LEFT JOIN club o ON o.id = e.other_club_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id "
	sql += "LEFT JOIN manager m ON m.manager_id = e.manager_id "
	sql += "LEFT JOIN deal d ON e.ref_kind = 'deal' AND d.id = e.ref_id"
	return sql


static func _marks(count: int) -> String:
	var marks := PackedStringArray()
	for _i in range(count):
		marks.append("?")
	return ", ".join(marks)


static func _push_id(ids: Array, value: String) -> void:
	if value != "" and not ids.has(value):
		ids.append(value)
