class_name JobNews
extends RefCounted


const SACK := "sack"
const APPOINT := "appoint"
const POACH := "poach"
const PROMOTE := "promote"
const RETIRE := "retire"
const EXPIRE := "expire"
const BLOCK := "block"
const UNBLOCK := "unblock"
const RESIGN := "resign"
const MUTUAL := "mutual"
const REVIEW := "review"
const TROPHY := "trophy"

const CAP := 240


static func available() -> bool:
	return PLDatabase.table_exists("job_news")


static func write(kind: String, date: String, club_id: String, manager_id: String,
		from_club_id: String = "", detail: String = "", dedupe: String = "") -> bool:
	if not available() or kind == "":
		return false
	var season := 0
	if LeagueSave.current != null:
		season = LeagueSave.current.season_index()
	var key := dedupe if dedupe != "" else "%s|%s|%s|%s|%s" % [
		kind, date, club_id, manager_id, from_club_id]
	if not PLDatabase.row("SELECT id FROM job_news WHERE dedupe_key = ?;", [key]).is_empty():
		return false
	var ok := PLDatabase.execute(
		"INSERT OR IGNORE INTO job_news (season_index, date, kind, club_id, manager_id, "
		+ "from_club_id, detail, dedupe_key) VALUES (?, ?, ?, ?, ?, ?, ?, ?);",
		[season, date, kind, club_id, manager_id, from_club_id, detail, key])
	if ok:
		_capture(kind, date, club_id, manager_id, from_club_id, detail, key)
		NewsIngest.from_job(kind, date, club_id, manager_id, from_club_id, detail, key)
		prune(season)
	return ok


static func _capture(kind: String, date: String, club_id: String, manager_id: String,
		from_club_id: String, detail: String, key: String) -> void:
	var save := LeagueSave.current
	if save == null or not LeagueInterestEvent.JOB_KINDS.has(kind):
		return
	var row := PLDatabase.row("SELECT id FROM job_news WHERE dedupe_key = ?;", [key])
	var news_id := int(row.get("id", 0))
	LeagueInterestEvent.capture_job(save, date, kind, club_id, manager_id, from_club_id,
		detail, news_id)
	if from_club_id != "" and from_club_id != club_id:
		LeagueInterestEvent.capture_job(save, date, kind, from_club_id, manager_id,
			club_id, detail, news_id)


static func feed(season_index: int = -1, limit: int = 100) -> Array:
	if not available():
		return []
	var season := season_index
	if season < 0:
		season = LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var rows := PLDatabase.rows(
		"SELECT n.*, c.name AS club_name, f.name AS from_name, m.name AS manager_name "
		+ "FROM job_news n LEFT JOIN club c ON c.id = n.club_id "
		+ "LEFT JOIN club f ON f.id = n.from_club_id "
		+ "LEFT JOIN manager m ON m.manager_id = n.manager_id "
		+ "WHERE n.season_index = ? ORDER BY n.id DESC LIMIT ?;",
		[season, maxi(limit, 1)])
	for row in rows:
		row["headline"] = headline(row)
	return rows


static func recent(kinds: Array, limit: int = 8) -> Array:
	if not available() or kinds.is_empty():
		return []
	var marks := PackedStringArray()
	for i in range(kinds.size()):
		marks.append("?")
	var season := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var binds: Array = [season]
	binds.append_array(kinds)
	binds.append(maxi(limit, 1))
	var rows := PLDatabase.rows(
		"SELECT n.*, c.name AS club_name, f.name AS from_name, m.name AS manager_name "
		+ "FROM job_news n LEFT JOIN club c ON c.id = n.club_id "
		+ "LEFT JOIN club f ON f.id = n.from_club_id "
		+ "LEFT JOIN manager m ON m.manager_id = n.manager_id "
		+ "WHERE n.season_index = ? AND n.kind IN (" + ", ".join(marks) + ") "
		+ "ORDER BY n.id DESC LIMIT ?;", binds)
	for row in rows:
		row["headline"] = headline(row)
	return rows


static func count(season_index: int = -1) -> int:
	if not available():
		return 0
	var season := season_index
	if season < 0:
		season = LeagueSave.current.season_index() if LeagueSave.current != null else 0
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM job_news WHERE season_index = ?;", [season]).get("n", 0))


static func headline(row: Dictionary) -> String:
	var club := str(row.get("club_name", row.get("club_id", ""))).to_upper()
	var manager := str(row.get("manager_name", row.get("manager_id", ""))).to_upper()
	var from := str(row.get("from_name", row.get("from_club_id", ""))).to_upper()
	var kind := str(row.get("kind", ""))
	match kind:
		SACK:
			return "%s SACK %s" % [club, manager]
		APPOINT:
			return "%s APPOINT %s" % [club, manager]
		POACH:
			return "%s TAKE %s FROM %s" % [club, manager, from]
		PROMOTE:
			return "%s PROMOTE %s" % [club, manager]
		RETIRE:
			return "%s RETIRES" % manager
		EXPIRE:
			return "%s LEAVE %s AT CONTRACT END" % [manager, club]
		BLOCK:
			return "BLOCKED · %s CANNOT APPOINT %s" % [club, manager]
		UNBLOCK:
			return "CLEARED · %s MAY APPOINT %s" % [club, manager]
		RESIGN:
			return "%s RESIGN FROM %s" % [manager, club]
		MUTUAL:
			return "%s AND %s PART BY CONSENT" % [club, manager]
		REVIEW:
			return "%s PART WITH %s AFTER REVIEW" % [club, manager]
		TROPHY:
			return "%s WIN %s" % [manager, str(row.get("detail", "")).to_upper()]
	return "%s · %s" % [club, manager]


static func prune(season_index: int) -> int:
	var extra := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM job_news WHERE season_index = ?;", [season_index]).get("n", 0)) - CAP
	if extra <= 0:
		return 0
	PLDatabase.execute(
		"DELETE FROM job_news WHERE season_index = ? AND id NOT IN "
		+ "(SELECT id FROM job_news WHERE season_index = ? ORDER BY id DESC LIMIT ?);",
		[season_index, season_index, CAP])
	return extra
