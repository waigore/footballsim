class_name MarketNewsWrite
extends RefCounted


static func on_state(deal_id: String, state: String, date: String) -> void:
	if not MarketNews.available() or deal_id == "":
		return
	var deal := MarketDealRecords.load(deal_id)
	if deal.is_empty():
		return
	if str(deal.get("war_id", "")) != "":
		return
	if state == MarketDealRecords.NEGOTIATING:
		if worthy(deal):
			create(MarketNews.RUMOUR, deal, date)
		return
	if state == MarketDealRecords.SIGNED:
		var kind := MarketNews.FORCED if str(deal.get("god", "")) == "force" else MarketNews.SIGNED
		create(kind, deal, date)
		return
	if state == MarketDealRecords.BLOCKED:
		create(MarketNews.BLOCKED, deal, date)
		return
	if state == MarketDealRecords.FAILED:
		create(MarketNews.FAILED, deal, date)


static func worthy(deal: Dictionary) -> bool:
	if int(deal.get("fee", 0)) >= MarketNews.RUMOUR_FEE:
		return true
	var top := top_six()
	return top.has(str(deal.get("from_club_id", ""))) or top.has(str(deal.get("to_club_id", "")))


static func top_six() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_finance ORDER BY reputation DESC, club_id LIMIT ?;",
			[MarketNews.RUMOUR_TOP]):
		out.append(str(row["club_id"]))
	return out


static func create(kind: String, deal: Dictionary, date: String) -> bool:
	if not MarketNews.available() or kind == "":
		return false
	var deal_id := str(deal.get("id", ""))
	var key := "%s|%s" % [deal_id, kind]
	if _seen(key):
		return false
	var season := int(deal.get("season_index", 0))
	if not _insert(season, date, kind, deal_id, str(deal.get("player_id", "")),
			str(deal.get("from_club_id", "")), str(deal.get("to_club_id", "")),
			str(deal.get("to_club_id", "")), str(deal.get("war_id", "")), key):
		return false
	_capture_deal(date, kind, deal, deal_id)
	NewsIngest.from_market(season, kind, key)
	prune(season)
	return true


static func _capture_deal(date: String, kind: String, deal: Dictionary, deal_id: String) -> void:
	var save := LeagueSave.current
	if save == null:
		return
	var from := str(deal.get("from_club_id", ""))
	var to := str(deal.get("to_club_id", ""))
	var player := str(deal.get("player_id", ""))
	var war_id := str(deal.get("war_id", ""))
	var ref_kind := "war" if war_id != "" else "deal"
	var ref_id := war_id if war_id != "" else deal_id
	var detail := ""
	if kind == MarketNews.FAILED or kind == MarketNews.BLOCKED:
		detail = str(deal.get("reason", ""))
	var extra := {"deal_id": deal_id, "deal_state": str(deal.get("state", ""))}
	LeagueInterestEvent.capture_transfer(save, date, kind, from, to, player, ref_kind, ref_id,
		detail, extra)
	LeagueInterestEvent.capture_transfer(save, date, kind, to, from, player, ref_kind, ref_id,
		detail, extra)


static func war(kind: String, war: Dictionary, date: String, bidder_id: String = "",
		detail: String = "") -> bool:
	if not MarketNews.available() or kind == "" or str(war.get("id", "")) == "":
		return false
	var war_id := str(war.get("id", ""))
	var key := "%s|%s|%s" % [war_id, kind, bidder_id]
	if _seen(key):
		return false
	var payload_detail := detail
	var extra := {}
	if kind == MarketNews.WAR_RESOLVED:
		payload_detail = ""
		if detail != "":
			var deal := MarketDealRecords.load(detail)
			if not deal.is_empty():
				extra["deal_id"] = detail
				extra["deal_state"] = str(deal.get("state", ""))
	elif detail == "cleared":
		extra["cleared"] = true
	var season := int(war.get("season_index", 0))
	if not _insert(season, date, kind, "", str(war.get("player_id", "")),
			str(war.get("from_club_id", "")), bidder_id, bidder_id, war_id, key):
		return false
	var save := LeagueSave.current
	if save != null:
		var seller := str(war.get("from_club_id", ""))
		var player := str(war.get("player_id", ""))
		LeagueInterestEvent.capture_transfer(save, date, kind, seller, bidder_id, player, "war",
			war_id, payload_detail, extra)
		LeagueInterestEvent.capture_transfer(save, date, kind, bidder_id, seller, player, "war",
			war_id, payload_detail, extra)
	NewsIngest.from_market(season, kind, key, {"detail": payload_detail})
	prune(season)
	return true


static func cleared(deal: Dictionary, date: String) -> bool:
	var war_id := str(deal.get("war_id", ""))
	if war_id == "":
		return false
	var war := {"id": war_id, "season_index": int(deal.get("season_index", 0)),
		"player_id": str(deal.get("player_id", "")),
		"from_club_id": str(deal.get("from_club_id", ""))}
	return war(MarketNews.SIGNED, war, date, str(deal.get("to_club_id", "")), "cleared")


static func registration(club_id: String, player_id: String, competition_id: String,
		code: String, date: String, deal_id: String = "", war_id: String = "") -> bool:
	if not MarketNews.available() or club_id == "" or player_id == "":
		return false
	var resolved_war := war_id
	var deal := {}
	if deal_id != "":
		deal = MarketDealRecords.load(deal_id)
		if resolved_war == "":
			resolved_war = str(deal.get("war_id", ""))
	var ref_kind := "club"
	var ref_id := club_id
	if resolved_war != "":
		ref_kind = "war"
		ref_id = resolved_war
	elif deal_id != "":
		ref_kind = "deal"
		ref_id = deal_id
	var saga_ref := "%s|%s" % [ref_kind, ref_id]
	var season := _season()
	var key := "%s|%s|%s|%s|%s" % [MarketNews.UNREGISTERED, saga_ref, club_id, player_id,
		competition_id]
	if _seen(key):
		return false
	var seller := str(deal.get("from_club_id", ""))
	if seller == "" and ref_kind == "war" and MarketWarRecords.available():
		seller = str(MarketWarRecords.load(ref_id).get("from_club_id", ""))
	if not _insert(season, date, MarketNews.UNREGISTERED, deal_id, player_id, seller, club_id,
			club_id, resolved_war, key):
		return false
	_event(date, MarketNews.UNREGISTERED, club_id, player_id, code)
	if LeagueSave.current != null:
		var extra := {"deal_id": deal_id, "war_id": resolved_war}
		LeagueInterestEvent.capture_transfer(LeagueSave.current, date,
			MarketNews.UNREGISTERED, club_id, seller, player_id, ref_kind, ref_id, code, extra)
	NewsIngest.from_market(season, MarketNews.UNREGISTERED, key, {"reason_code": code})
	prune(season)
	return true


static func listing(kind: String, club_id: String, player_id: String, competition_id: String,
		date: String, detail: String = "") -> bool:
	if not MarketNews.available() or club_id == "" or player_id == "":
		return false
	var season := _season()
	var key := "%s|%s|%s|%s|%s" % [kind, club_id, player_id, competition_id, date]
	if _seen(key):
		return false
	var from_id := club_id if kind == MarketNews.SHED or kind == MarketNews.RELEASED else ""
	var to_id := club_id if kind == MarketNews.RELISTED else ""
	if not _insert(season, date, kind, "", player_id, from_id, to_id, club_id, "", key):
		return false
	_event(date, kind, club_id, player_id, detail)
	if LeagueSave.current != null:
		LeagueInterestEvent.capture_transfer(LeagueSave.current, date, kind, club_id,
			from_id if to_id != "" else to_id, player_id, "club", club_id, detail)
	NewsIngest.from_market(season, kind, key, {"detail": detail})
	prune(season)
	return true


static func ffp(kind: String, club_id: String, points: int, date: String,
		season_index: int = -1) -> bool:
	if not MarketNews.available() or club_id == "" or not MarketNews.FFP_KINDS.has(kind):
		return false
	var season := season_index
	if season < 0:
		season = _season()
	var key := "ffp|%s|%s|%s" % [club_id, str(season), kind]
	if _seen(key):
		return false
	if not PLDatabase.execute(
			"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
			+ "from_club_id, to_club_id, club_id, war_id, points, dedupe_key) "
			+ "VALUES (?, ?, ?, '', '', '', '', ?, '', ?, ?);",
			[season, date, kind, club_id, points, key]):
		return false
	_event(date, kind, club_id, "", str(points))
	if LeagueSave.current != null:
		LeagueInterestEvent.capture_transfer(LeagueSave.current, date, kind, club_id, "",
			"", "club", club_id, str(points))
	NewsIngest.from_market(season, kind, key, {"points": points})
	prune(season)
	return true


static func club_link(kind: String, parent_id: String, feeder_id: String,
		date: String) -> bool:
	if not MarketNews.available() or kind == "" or parent_id == "" or feeder_id == "" \
			or date == "":
		return false
	var key := "link|%s|%s|%s|%s" % [kind, parent_id, feeder_id, date]
	if _seen(key):
		return false
	var season := _season()
	if not _insert(season, date, kind, "", "", parent_id, feeder_id, parent_id, "", key):
		return false
	NewsIngest.from_market(season, kind, key)
	prune(season)
	return true


static func prune(season_index: int) -> int:
	if not MarketNews.available():
		return 0
	var extra := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM market_news WHERE season_index = ?;",
		[season_index]).get("n", 0)) - MarketNews.CAP
	if extra <= 0:
		return 0
	PLDatabase.execute(
		"DELETE FROM market_news WHERE season_index = ? AND id NOT IN "
		+ "(SELECT id FROM market_news WHERE season_index = ? ORDER BY id DESC LIMIT ?);",
		[season_index, season_index, MarketNews.CAP])
	return extra


static func _season() -> int:
	return LeagueSave.current.season_index() if LeagueSave.current != null else 0


static func _seen(key: String) -> bool:
	return not PLDatabase.row("SELECT id FROM market_news WHERE dedupe_key = ?;", [key]).is_empty()


static func _event(date: String, kind: String, club_id: String, player_id: String,
		detail: String) -> void:
	PLDatabase.execute(
		"INSERT INTO market_event (date, kind, club_id, player_id, detail) "
		+ "VALUES (?, ?, ?, ?, ?);", [date, kind, club_id, player_id, detail])


static func _insert(season: int, date: String, kind: String, deal_id: String, player_id: String,
		from_club_id: String, to_club_id: String, club_id: String, war_id: String,
		key: String) -> bool:
	return PLDatabase.execute(
		"INSERT OR IGNORE INTO market_news (season_index, date, kind, deal_id, player_id, "
		+ "from_club_id, to_club_id, club_id, war_id, dedupe_key) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[season, date, kind, deal_id, player_id, from_club_id, to_club_id, club_id, war_id, key])
