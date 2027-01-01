class_name LeagueNavStack
extends RefCounted


const CAPACITY := 30

var entries: Array = []

func depth() -> int:
	return entries.size()

func is_empty() -> bool:
	return entries.is_empty()


func push(entry: Dictionary) -> void:
	entries.append(entry)
	while entries.size() > CAPACITY:
		entries.pop_front()


func pop() -> Dictionary:
	if entries.is_empty():
		return {}
	return entries.pop_back()

func clear() -> void:
	entries.clear()


static func snapshot(screen) -> Dictionary:
	var body = screen.body
	return {
		"mode": str(screen.mode),
		"month": str(screen.state.month),
		"day": str(screen.state.day),
		"days": (screen.state.days_cache as Dictionary).duplicate(true),
		"day_fixtures": (screen.state.day_fixtures as Array).duplicate(true),
		"report": (screen.state.report as Dictionary).duplicate(true),
		"roundup": (screen.state.roundup as Array).duplicate(true),
		"report_back": str(screen.state.report_back),
		"hub_filter": (screen.state.hub_filter as Dictionary).duplicate(true),
		"hub_filter_date": str(screen.state.hub_filter_date),
		"hub_scroll": float(screen.state.hub_scroll),
		"query": str(screen.state.interest_query),
		"news_filter": (screen.state.news_filter as Dictionary).duplicate(true),
		"news_article_id": int(screen.state.news_article_id),
		"news_return": (screen.state.news_return as Dictionary).duplicate(true),
		"sys": (screen.state.sys as Dictionary).duplicate(true),
		"cup": str(screen.state.cup_focus),
		"cup_round": str(screen.state.cups_round),
		"draw": (screen.state.draw_state as Dictionary).duplicate(true),
		"deal": str(screen.deal_id),
		"job": str(screen.get("job_id")) if screen.get("job_id") != null else "",
		"job_pick": str(screen.get("job_pick_club"))
			if screen.get("job_pick_club") != null else "",
		"job_query": str(screen.state.job_query),
		"war": str(screen.get("war_id")) if screen.get("war_id") != null else "",
		"scroll": float(body.scroll) if body != null else 0.0,
		"hscroll": float(body.hscroll) if body != null else 0.0,
	}


static func restore(screen, entry: Dictionary) -> void:
	if entry.is_empty():
		return
	var previous := str(screen.mode)
	screen.mode = str(entry.get("mode", screen.mode))
	if str(screen.mode) != previous:
		LeagueMarketNotice.clear(screen)
	screen.state.month = str(entry.get("month", screen.state.month))
	screen.state.day = str(entry.get("day", screen.state.day))
	screen.state.days_cache = (entry.get("days", {}) as Dictionary).duplicate(true)
	screen.state.day_fixtures = (entry.get("day_fixtures", []) as Array).duplicate(true)
	screen.state.report = (entry.get("report", {}) as Dictionary).duplicate(true)
	screen.state.roundup = (entry.get("roundup", []) as Array).duplicate(true)
	screen.state.report_back = str(entry.get("report_back", screen.MODE_HUB))
	screen.state.hub_filter = (entry.get("hub_filter", screen.state.hub_filter) as Dictionary).duplicate(true)
	screen.state.hub_filter_date = str(entry.get("hub_filter_date", screen.state.hub_filter_date))
	screen.state.hub_scroll = float(entry.get("hub_scroll", screen.state.hub_scroll))
	screen.state.interest_query = str(entry.get("query", ""))
	screen.state.news_filter = (entry.get("news_filter",
		screen.state.news_filter) as Dictionary).duplicate(true)
	screen.state.news_article_id = int(entry.get("news_article_id",
		screen.state.news_article_id))
	screen.state.news_return = (entry.get("news_return",
		screen.state.news_return) as Dictionary).duplicate(true)
	screen.state.job_query = str(entry.get("job_query", screen.state.job_query))
	screen.state.sys = (entry.get("sys", {}) as Dictionary).duplicate(true)
	screen.state.cup_focus = str(entry.get("cup", screen.state.cup_focus))
	screen.state.cups_round = str(entry.get("cup_round", screen.state.cups_round))
	screen.state.draw_state = (entry.get("draw", screen.state.draw_state) as Dictionary).duplicate(true)
	screen.deal_id = str(entry.get("deal", screen.deal_id))
	if screen.get("job_id") != null:
		screen.job_id = str(entry.get("job", screen.job_id))
	if screen.get("job_pick_club") != null:
		screen.job_pick_club = str(entry.get("job_pick", screen.job_pick_club))
	if screen.get("war_id") != null:
		screen.war_id = str(entry.get("war", screen.war_id))
	screen.refresh()
	if screen.body != null:
		screen.body.scroll_to(float(entry.get("scroll", 0.0)))
		screen.body.hscroll_to(float(entry.get("hscroll", 0.0)))
