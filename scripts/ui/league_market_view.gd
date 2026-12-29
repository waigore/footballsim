class_name LeagueMarketView
extends RefCounted


const NEWS_HUB_PAGE := 8
const LOAN_PAGE := 12
const FREE_PAGE := 8
const MOVER_PAGE := 6
const WAR_PAGE := 8
const LINK_PAGE := 6
const WIDE := 500


static func starred(screen: Object) -> Dictionary:
	if screen == null or screen.season == null or screen.season.record == null:
		return {}
	return MarketPin.starred_set(screen.season.record.player_interest.list())


static func band(screen: Object, key: String, rows: Array, page_size: int,
		id_key: String = "player_id", marks: Variant = null) -> Dictionary:
	var pinned_marks: Dictionary = starred(screen) if marks == null else marks
	var pinned: Array = MarketPin.partition(rows, pinned_marks, id_key)
	var page_map: Dictionary = screen.state.market_pages
	var index := int(page_map.get(key, 0))
	var out := MarketPin.page(pinned, index, page_size)
	out["key"] = key
	out["starred"] = pinned_marks
	out["page_size"] = page_size
	return out

static func date(screen: Object) -> String:
	if screen == null or screen.season == null or screen.season.save == null:
		return ""
	return screen.season.save.current_date()


static func season_index(screen: Object) -> int:
	if screen == null or screen.season == null or screen.season.save == null:
		return 0
	return screen.season.save.season_index()


static func news_door(row: Dictionary) -> String:
	var war_id := str(row.get("war_id", ""))
	if war_id != "":
		return "war:" + war_id
	var deal_id := str(row.get("deal_id", ""))
	if deal_id != "":
		return "deal:" + deal_id
	var club_id := str(row.get("club_id", ""))
	if club_id != "":
		return "club:" + club_id
	return ""


static func hub(screen: Object) -> Dictionary:
	var day := date(screen)
	var index := season_index(screen)
	var windows := MarketWindows.board(day)
	var open_one := false
	for window in windows:
		if bool((window as Dictionary).get("open", false)):
			open_one = true
	var marks := starred(screen)
	var news := band(screen, "news", MarketNews.feed(index, WIDE), NEWS_HUB_PAGE,
		"player_id", marks)
	var loans := band(screen, "loans", all_loans(), LOAN_PAGE, "player_id", marks)
	var agents := band(screen, "free", free_agents(WIDE), FREE_PAGE, "id", marks)
	var movers_page := band(screen, "movers", movers(index, WIDE), MOVER_PAGE, "player_id", marks)
	var war_page := band(screen, "wars", wars(index, WIDE), WAR_PAGE, "player_id", marks)
	var recent_page := band(screen, "recent_wars", recent_wars(index, day, 7), WAR_PAGE,
		"player_id", marks)
	var links_page := band(screen, "links", ClubLinkFlows.networks(), LINK_PAGE, "hub_id", marks)
	return {
		"date": day, "season_index": index, "windows": windows, "any_open": open_one,
		"windows_note": SwissCrossBorder.market_note(screen.season),
		"news": news["rows"], "news_page": news,
		"free_agents": agents["rows"], "free_page": agents,
		"movers": movers_page["rows"], "movers_page": movers_page,
		"wars": war_page["rows"], "wars_page": war_page,
		"recent_wars": recent_page["rows"], "recent_page": recent_page,
		"loans": loans["rows"], "loans_page": loans,
		"pipelines": links_page["rows"], "pipelines_page": links_page,
		"corridors": ClubLinkFlows.corridors(index, 4),
		"touch": bool(screen.touch), "deal": "",
		"loan_pick": str(screen.state.loan_pick),
		"notice": LeagueMarketNotice.current(screen, day),
	}


static func all_loans() -> Array:
	if not MarketLoans.available():
		return []
	var records := MarketLoanRecords.all_active()
	var players: Array = []
	var clubs: Array = []
	for row in records:
		players.append(str(row.get("player_id", "")))
		clubs.append(str(row.get("parent_club_id", "")))
		clubs.append(str(row.get("loanee_club_id", "")))
	PLRepository.shared().player_names_by_ids(players)
	PLRepository.shared().club_names_by_ids(clubs)
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["player_name"] = player_name(str(row.get("player_id", "")))
		item["parent_name"] = club_name(str(row.get("parent_club_id", "")))
		item["loanee_name"] = club_name(str(row.get("loanee_club_id", "")))
		item["loanee_country"] = EntityLabel.club_country(str(row.get("loanee_club_id", "")))
		item["parent_country"] = EntityLabel.club_country(str(row.get("parent_club_id", "")))
		item["can_recall"] = str(row.get("option_kind", "none")) != "obligation"
		item["can_exercise"] = str(row.get("option_kind", "none")) == "option"
		item["exercise_deal"] = str(row.get("deal_id", "")) if str(
			row.get("status", "")) == MarketLoanRecords.CONVERTED else ""
		out.append(item)
	return out


static func wars(index: int, limit: int) -> Array:
	if not MarketWars.available():
		return []
	var records := MarketWarRecords.open_board(index, limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("from_club_id", "")))
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["lead"] = int(row.get("lead", 0))
		item["bidders"] = int(row.get("bidders", 0))
		item["seller_country"] = EntityLabel.club_country(str(row.get("from_club_id", "")))
		out.append(item)
	return out


static func recent_wars(index: int, day: String, days: int) -> Array:
	if not MarketWars.available() or day == "":
		return []
	var since := FixtureCalendar.add_days(day, -maxi(days, 1))
	return MarketWarRecords.recent_board(index, since, 8)


static func news(screen: Object) -> Dictionary:
	var index := season_index(screen)
	var page := band(screen, "feed", MarketNews.feed(index, WIDE), 25)
	return {"date": date(screen), "feed": page["rows"], "page": page,
		"count": MarketNews.count(index), "touch": bool(screen.touch)}


static func free_agents(limit: int) -> Array:
	var records := MarketDealRecords.free_agents(limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("last_club", "")))
	PLRepository.shared().club_names_by_ids(clubs)
	var out: Array = []
	for row in records:
		out.append({"id": str(row["id"]), "name": str(row.get("name", "")),
			"pos": str(row.get("pos", "")), "ovr": int(row.get("ovr", 0)),
			"last_club": club_name(str(row.get("last_club", "")))})
	return out


static func movers(index: int, limit: int) -> Array:
	var records := MarketDealRecords.signed_movers(index, limit)
	var clubs: Array = []
	for row in records:
		clubs.append(str(row.get("to_club_id", "")))
	PLRepository.shared().club_countries_by_ids(clubs)
	var out: Array = []
	for row in records:
		var item: Dictionary = row
		item["to_country"] = EntityLabel.club_country(str(row.get("to_club_id", "")))
		out.append(item)
	return out


static func player_name(player_id: String) -> String:
	if player_id == "":
		return "A PLAYER"
	var found := PLRepository.shared().player_name(player_id)
	return found if found != "" else player_id


static func club_name(club_id: String) -> String:
	if club_id == "":
		return "FREE AGENT"
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id
