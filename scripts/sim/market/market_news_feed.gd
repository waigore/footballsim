class_name MarketNewsFeed
extends RefCounted


static func count(season_index: int = -1) -> int:
	if not MarketNews.available():
		return 0
	if season_index < 0:
		return int(PLDatabase.row("SELECT COUNT(*) AS n FROM market_news;").get("n", 0))
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE season_index = ?;",
		[season_index]).get("n", 0))


static func digest(date: String, starred: Dictionary = {}) -> Array:
	if date == "" or not MarketNews.available():
		return []
	var wide := starred.is_empty()
	var fetch: int = MarketNews.DIGEST_ROWS if wide else maxi(MarketNews.DIGEST_ROWS, 200)
	var out := feed(-1, fetch, date)
	var seen := {}
	for item in out:
		var war_id := str((item as Dictionary).get("war_id", ""))
		if war_id != "":
			seen[war_id] = true
	out.append_array(live(date, seen))
	out.sort_custom(newest_first)
	if not starred.is_empty():
		var pinned := 0
		for item in out:
			if starred.has(str((item as Dictionary).get("player_id", ""))):
				pinned += 1
		out = MarketPin.partition(out, starred, "player_id")
		var keep: int = maxi(MarketNews.DIGEST_ROWS, pinned)
		if out.size() > keep:
			out.resize(keep)
		return out
	if out.size() > MarketNews.DIGEST_ROWS:
		out.resize(MarketNews.DIGEST_ROWS)
	return out


static func newest_first(a: Dictionary, b: Dictionary) -> bool:
	var left := str(a.get("date", ""))
	var right := str(b.get("date", ""))
	if left != right:
		return left > right
	return int(a.get("id", 0)) > int(b.get("id", 0))


static func live(date: String, seen: Dictionary) -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("market_war"):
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
			"date": str(war.get("last_on", "")), "kind": MarketNews.WAR_LIVE, "deal_id": "",
			"player_id": str(war.get("player_id", "")),
			"from_club_id": str(war.get("from_club_id", "")), "to_club_id": "", "club_id": "",
			"war_id": war_id,
		}
		out.append(_enrich(item))
	return out


static func feed(season_index: int = -1, limit: int = 50, date: String = "") -> Array:
	if not MarketNews.available():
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
	var rows := PLDatabase.rows(sql, bindings)
	var players: Array = []
	var clubs: Array = []
	for row in rows:
		var item: Dictionary = row
		players.append(str(item.get("player_id", "")))
		clubs.append(str(item.get("from_club_id", "")))
		clubs.append(str(item.get("to_club_id", "")))
		clubs.append(str(item.get("club_id", "")))
	PLRepository.shared().player_names_by_ids(players)
	PLRepository.shared().club_names_by_ids(clubs)
	var out: Array = []
	for row in rows:
		out.append(_enrich(row as Dictionary))
	return out


static func headline(item: Dictionary) -> String:
	var who := str(item.get("player_name", ""))
	if who == "":
		who = "A PLAYER"
	var to := str(item.get("to_name", ""))
	var from := str(item.get("from_name", ""))
	match str(item.get("kind", "")):
		MarketNews.RUMOUR:
			return "%s LINKED WITH %s" % [who.to_upper(), to.to_upper()]
		MarketNews.SIGNED:
			return "%s JOINS %s" % [who.to_upper(), to.to_upper()]
		MarketNews.FORCED:
			return "%s FORCED TO %s" % [who.to_upper(), to.to_upper()]
		MarketNews.BLOCKED:
			return "GOD BLOCKS %s TO %s" % [who.to_upper(), to.to_upper()]
		MarketNews.FAILED:
			return "%s MOVE FALLS THROUGH" % who.to_upper()
		MarketNews.INTEREST_OPEN:
			return "%s IN DEMAND AS BIDDING OPENS" % who.to_upper()
		MarketNews.BID_RAISED:
			return "%s BID RISES FOR %s" % [to.to_upper(), who.to_upper()]
		MarketNews.BID_WITHDRAWN:
			return "%s WITHDRAWS FROM THE RACE FOR %s" % [to.to_upper(), who.to_upper()]
		MarketNews.WAR_RESOLVED:
			return "%s JOINS %s" % [who.to_upper(), to.to_upper()]
		MarketNews.WAR_COLLAPSED:
			return "%s MOVE COLLAPSES" % who.to_upper()
		MarketNews.WAR_BLOCKED:
			return "GOD BLOCKS THE MOVE FOR %s" % who.to_upper()
		MarketNews.WAR_LIVE:
			return "%s STILL IN DEMAND" % who.to_upper()
		MarketNews.UNREGISTERED:
			return "%s JOINS %s BUT IS NOT REGISTERED" % [who.to_upper(), to.to_upper()]
		MarketNews.SHED:
			return "%s LEFT OFF %s'S LIST" % [who.to_upper(), from.to_upper()]
		MarketNews.RELISTED:
			return "%s ADDED BACK TO %s'S LIST" % [who.to_upper(), to.to_upper()]
		MarketNews.RELEASED:
			return "%s RELEASED BY %s" % [who.to_upper(), from.to_upper()]
		MarketNews.FFP_EMBARGO:
			return "%s UNDER FFP EMBARGO" % _club_upper(item)
		MarketNews.FFP_LIFT:
			return "%s CLEARS FFP EMBARGO" % _club_upper(item)
		MarketNews.FFP_BOOK:
			return "%s BOOKED −%d FOR NEXT SEASON" % [_club_upper(item),
				int(item.get("points", 0))]
		MarketNews.FFP_CLEAR:
			return "GOD CLEARS %s'S −%d" % [_club_upper(item), int(item.get("points", 0))]
		MarketNews.LINK_AFFILIATION_FORMED:
			return "%s AND %s FORM A STRATEGIC AFFILIATION" % [from.to_upper(), to.to_upper()]
		MarketNews.LINK_AFFILIATION_ENDED:
			return "%s AND %s END THEIR STRATEGIC AFFILIATION" % [from.to_upper(), to.to_upper()]
		MarketNews.LINK_PACT_FORMED:
			return "%s AND %s SIGN A SCOUTING PACT" % [from.to_upper(), to.to_upper()]
		MarketNews.LINK_PACT_ENDED:
			return "%s AND %s END THEIR SCOUTING PACT" % [from.to_upper(), to.to_upper()]
	return "%s %s %s" % [who.to_upper(), str(item.get("kind", "")).to_upper(), from.to_upper()]


static func kind_label(kind: String) -> String:
	match kind:
		MarketNews.LINK_AFFILIATION_FORMED, MarketNews.LINK_AFFILIATION_ENDED:
			return "AFFILIATION"
		MarketNews.LINK_PACT_FORMED, MarketNews.LINK_PACT_ENDED:
			return "PACT"
	return kind.to_upper()


static func _club_upper(item: Dictionary) -> String:
	var name := str(item.get("club_name", ""))
	if name == "":
		name = club_name(str(item.get("club_id", "")))
	return name.to_upper()


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id


static func _enrich(item: Dictionary) -> Dictionary:
	item["player_name"] = PLRepository.shared().player_name(str(item.get("player_id", "")))
	item["from_name"] = club_name(str(item.get("from_club_id", "")))
	item["to_name"] = club_name(str(item.get("to_club_id", "")))
	item["club_name"] = club_name(str(item.get("club_id", ""))) \
		if str(item.get("club_id", "")) != "" else ""
	item["headline"] = headline(item)
	return item
