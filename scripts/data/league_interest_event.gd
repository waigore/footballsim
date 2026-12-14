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
		detail: String = "") -> bool:
	if not LeagueInterest.follows(save, club_id):
		return false
	if not LeagueInterestAlerts.allows_kind(
			LeagueInterestAlerts.mask_for(save, club_id), kind):
		return false
	var payload := JSON.stringify({"detail": detail})
	return add(save, KIND_TRANSFER, kind, date, club_id, other_club_id, player_id, "",
		ref_kind, ref_id, payload, "transfer|%s|%s|%s|%s" % [ref_id, kind, club_id, date])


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
	return PLDatabase.rows(
		"SELECT e.*, c.name AS club_name, o.name AS other_name, p.name AS player_name, "
		+ "m.name AS manager_name FROM interest_event e "
		+ "LEFT JOIN club c ON c.id = e.club_id LEFT JOIN club o ON o.id = e.other_club_id "
		+ "LEFT JOIN player p ON p.id = e.player_id "
		+ "LEFT JOIN manager m ON m.manager_id = e.manager_id "
		+ "ORDER BY e.viewed ASC, e.date DESC, e.id DESC LIMIT ?;", [maxi(limit, 1)])
