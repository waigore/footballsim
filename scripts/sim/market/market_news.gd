class_name MarketNews
extends RefCounted


const RUMOUR := "rumour"
const SIGNED := "signed"
const BLOCKED := "blocked"
const FAILED := "failed"
const FORCED := "forced"
const INTEREST_OPEN := "interest_open"
const BID_RAISED := "bid_raised"
const BID_WITHDRAWN := "bid_withdrawn"
const WAR_RESOLVED := "war_resolved"
const WAR_COLLAPSED := "war_collapsed"
const WAR_BLOCKED := "war_blocked"
const UNREGISTERED := "unregistered"
const SHED := "shed"
const RELISTED := "relisted"
const RELEASED := "released"
const LISTING_KINDS := [SHED, RELISTED, RELEASED]
const WAR_KINDS := [INTEREST_OPEN, BID_RAISED, BID_WITHDRAWN, WAR_RESOLVED, WAR_COLLAPSED,
	WAR_BLOCKED]
const WAR_LIVE := "war_live"

const CAP := 500
const DIGEST_ROWS := 12
const RUMOUR_FEE := 5_000_000
const RUMOUR_TOP := 6

static var _ready_path := ""
static var _ready := false


static func available() -> bool:
	var path := PLDatabase.current_path()
	if path == _ready_path and path != "":
		return _ready
	_ready_path = path
	_ready = path != "" and not PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'market_news';").is_empty()
	return _ready


static func on_state(deal_id: String, state: String, date: String) -> void:
	if not available() or deal_id == "":
		return
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return
	if str(deal.get("war_id", "")) != "":
		return
	if state == MarketDealRecords.NEGOTIATING:
		if worthy(deal):
			create(RUMOUR, deal, date)
		return
	if state == MarketDealRecords.SIGNED:
		var kind := FORCED if str(deal.get("god", "")) == "force" else SIGNED
		create(kind, deal, date)
		return
	if state == MarketDealRecords.BLOCKED:
		create(BLOCKED, deal, date)
		return
	if state == MarketDealRecords.FAILED:
		create(FAILED, deal, date)


static func worthy(deal: Dictionary) -> bool:
	if int(deal.get("fee", 0)) >= RUMOUR_FEE:
		return true
	var top := top_six()
	return top.has(str(deal.get("from_club_id", ""))) or top.has(str(deal.get("to_club_id", "")))


static func top_six() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_finance ORDER BY reputation DESC, club_id LIMIT ?;",
			[RUMOUR_TOP]):
		out.append(str(row["club_id"]))
	return out


static func create(kind: String, deal: Dictionary, date: String) -> bool:
	if not available() or kind == "":
		return false
	var deal_id := str(deal.get("id", ""))
	var key := "%s|%s" % [deal_id, kind]
	if not PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;", [key]).is_empty():
		return false
	var season := int(deal.get("season_index", 0))
	var ok := PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, dedupe_key) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[season, date, kind, deal_id, str(deal.get("player_id", "")),
		 str(deal.get("from_club_id", "")), str(deal.get("to_club_id", "")),
		 str(deal.get("to_club_id", "")), str(deal.get("war_id", "")), key])
	if not ok:
		return false
	prune(season)
	return true


static func war(kind: String, war: Dictionary, date: String, bidder_id: String = "",
		_detail: String = "") -> bool:
	if not available() or kind == "" or str(war.get("id", "")) == "":
		return false
	var war_id := str(war.get("id", ""))
	var key := "%s|%s|%s" % [war_id, kind, bidder_id]
	if not PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;", [key]).is_empty():
		return false
	var season := int(war.get("season_index", 0))
	var ok := PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, dedupe_key) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[season, date, kind, "", str(war.get("player_id", "")),
		 str(war.get("from_club_id", "")), bidder_id, bidder_id, war_id, key])
	if not ok:
		return false
	prune(season)
	return true


static func registration(club_id: String, player_id: String, competition_id: String,
		code: String, date: String) -> bool:
	if not available() or club_id == "" or player_id == "":
		return false
	var season := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var key := "%s|%s|%s|%s" % [UNREGISTERED, club_id, player_id, competition_id]
	if not PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;", [key]).is_empty():
		return false
	var ok := PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, dedupe_key) "
		+ "VALUES (?, ?, ?, '', ?, '', ?, ?, '', ?);",
		[season, date, UNREGISTERED, player_id, club_id, club_id, key])
	if not ok:
		return false
	PLDatabase.execute(
		"INSERT INTO market_event (date, kind, club_id, player_id, detail) "
		+ "VALUES (?, ?, ?, ?, ?);", [date, UNREGISTERED, club_id, player_id, code])
	prune(season)
	return true


static func listing(kind: String, club_id: String, player_id: String, competition_id: String,
		date: String, detail: String = "") -> bool:
	if not available() or club_id == "" or player_id == "":
		return false
	var season := LeagueSave.current.season_index() if LeagueSave.current != null else 0
	var key := "%s|%s|%s|%s|%s" % [kind, club_id, player_id, competition_id, date]
	if not PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;", [key]).is_empty():
		return false
	var from_id := club_id if kind == SHED or kind == RELEASED else ""
	var to_id := club_id if kind == RELISTED else ""
	var ok := PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, dedupe_key) "
		+ "VALUES (?, ?, ?, '', ?, ?, ?, ?, '', ?);",
		[season, date, kind, player_id, from_id, to_id, club_id, key])
	if not ok:
		return false
	PLDatabase.execute(
		"INSERT INTO market_event (date, kind, club_id, player_id, detail) "
		+ "VALUES (?, ?, ?, ?, ?);", [date, kind, club_id, player_id, detail])
	prune(season)
	return true


static func prune(season_index: int) -> int:
	if not available():
		return 0
	var extra := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE season_index = ?;",
		[season_index]).get("n", 0)) - CAP
	if extra <= 0:
		return 0
	PLDatabase.execute(
		"DELETE FROM market_news WHERE season_index = ? AND id NOT IN "
		+ "(SELECT id FROM market_news WHERE season_index = ? ORDER BY id DESC LIMIT ?);",
		[season_index, season_index, CAP])
	return extra


static func count(season_index: int = -1) -> int:
	if not available():
		return 0
	if season_index < 0:
		return int(PLDatabase.row("SELECT COUNT(*) AS n FROM market_news;").get("n", 0))
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE season_index = ?;",
		[season_index]).get("n", 0))


static func digest(date: String) -> Array:
	if date == "" or not available():
		return []
	var out := feed(-1, DIGEST_ROWS, date)
	var seen := {}
	for item in out:
		var war_id := str((item as Dictionary).get("war_id", ""))
		if war_id != "":
			seen[war_id] = true
	out.append_array(_live(date, seen))
	out.sort_custom(_newest_first)
	if out.size() > DIGEST_ROWS:
		out.resize(DIGEST_ROWS)
	return out


static func _newest_first(a: Dictionary, b: Dictionary) -> bool:
	var left := str(a.get("date", ""))
	var right := str(b.get("date", ""))
	if left != right:
		return left > right
	return int(a.get("id", 0)) > int(b.get("id", 0))


static func _live(date: String, seen: Dictionary) -> Array:
	var out: Array = []
	if PLDatabase.row(
			"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'market_war';").is_empty():
		return out
	for row in PLDatabase.rows(
			"SELECT w.id, w.season_index, w.player_id, w.from_club_id, "
			+ "COALESCE((SELECT MAX(e.date) FROM market_war_event e WHERE e.war_id = w.id), "
			+ "w.opens_on) AS last_on, "
			+ "COALESCE((SELECT MAX(e.id) FROM market_war_event e WHERE e.war_id = w.id), 0) "
			+ "AS last_event FROM market_war w WHERE w.state = 'open' AND w.closes_on >= ? "
			+ "ORDER BY last_on DESC, w.id DESC;", [date]):
		var war: Dictionary = row
		var war_id := str(war.get("id", ""))
		if war_id == "" or seen.has(war_id):
			continue
		var item := {
			"id": int(war.get("last_event", 0)), "season_index": int(war.get("season_index", 0)),
			"date": str(war.get("last_on", "")), "kind": WAR_LIVE, "deal_id": "",
			"player_id": str(war.get("player_id", "")),
			"from_club_id": str(war.get("from_club_id", "")), "to_club_id": "", "club_id": "",
			"war_id": war_id,
		}
		item["player_name"] = str(PLDatabase.row("SELECT name FROM player WHERE id = ?;",
			[str(war.get("player_id", ""))]).get("name", ""))
		item["from_name"] = _club_name(str(war.get("from_club_id", "")))
		item["to_name"] = ""
		item["headline"] = headline(item)
		out.append(item)
	return out


static func feed(season_index: int = -1, limit: int = 50, date: String = "") -> Array:
	if not available():
		return []
	var sql := ("SELECT * FROM market_news WHERE 1 = 1")
	var bindings: Array = []
	if season_index >= 0:
		sql += " AND season_index = ?"
		bindings.append(season_index)
	if date != "":
		sql += " AND date = ?"
		bindings.append(date)
	bindings.append(maxi(limit, 1))
	sql += " ORDER BY id DESC LIMIT ?;"
	var out: Array = []
	for row in PLDatabase.rows(sql, bindings):
		var item: Dictionary = row
		item["player_name"] = str(PLDatabase.row("SELECT name FROM player WHERE id = ?;",
			[str(row.get("player_id", ""))]).get("name", ""))
		item["from_name"] = _club_name(str(row.get("from_club_id", "")))
		item["to_name"] = _club_name(str(row.get("to_club_id", "")))
		item["headline"] = headline(item)
		out.append(item)
	return out


static func headline(item: Dictionary) -> String:
	var who := str(item.get("player_name", ""))
	if who == "":
		who = "A PLAYER"
	var to := str(item.get("to_name", ""))
	var from := str(item.get("from_name", ""))
	match str(item.get("kind", "")):
		RUMOUR:
			return "%s LINKED WITH %s" % [who.to_upper(), to.to_upper()]
		SIGNED:
			return "%s JOINS %s" % [who.to_upper(), to.to_upper()]
		FORCED:
			return "%s FORCED TO %s" % [who.to_upper(), to.to_upper()]
		BLOCKED:
			return "GOD BLOCKS %s TO %s" % [who.to_upper(), to.to_upper()]
		FAILED:
			return "%s MOVE FALLS THROUGH" % who.to_upper()
		INTEREST_OPEN:
			return "%s IN DEMAND AS BIDDING OPENS" % who.to_upper()
		BID_RAISED:
			return "%s BID RISES FOR %s" % [to.to_upper(), who.to_upper()]
		BID_WITHDRAWN:
			return "%s WITHDRAWS FROM THE RACE FOR %s" % [to.to_upper(), who.to_upper()]
		WAR_RESOLVED:
			return "%s JOINS %s" % [who.to_upper(), to.to_upper()]
		WAR_COLLAPSED:
			return "%s MOVE COLLAPSES" % who.to_upper()
		WAR_BLOCKED:
			return "GOD BLOCKS THE MOVE FOR %s" % who.to_upper()
		WAR_LIVE:
			return "%s STILL IN DEMAND" % who.to_upper()
		UNREGISTERED:
			return "%s JOINS %s BUT IS NOT REGISTERED" % [who.to_upper(), to.to_upper()]
		SHED:
			return "%s LEFT OFF %s'S LIST" % [who.to_upper(), from.to_upper()]
		RELISTED:
			return "%s ADDED BACK TO %s'S LIST" % [who.to_upper(), to.to_upper()]
		RELEASED:
			return "%s RELEASED BY %s" % [who.to_upper(), from.to_upper()]
	return "%s %s %s" % [who.to_upper(), str(item.get("kind", "")).to_upper(), from.to_upper()]


static func _club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	return str(PLDatabase.row("SELECT name FROM club WHERE id = ?;", [club_id]).get(
		"name", club_id))


static func invalidate() -> void:
	_ready_path = ""
	_ready = false
