class_name LeagueTransferSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "TRANSFERS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	_windows(items, lane, view)
	_interest(items, lane, view)
	_loans(items, lane, view)
	_news(items, lane, view, touch)
	lane.skip(6.0)
	_free_agents(items, lane, view)
	_movers(items, lane, view)
	_pipelines(items, lane, view)


func _windows(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "WINDOWS")
	var windows: Array = view.get("windows", [])
	for window in windows:
		var row: Dictionary = window
		lane.row(items, {"id": "transfer:window:" + str(row.get("country", "")),
			"kind": "window", "window": row})
	if not bool(view.get("any_open", false)) and not windows.is_empty():
		lane.note(items, _closed_line(windows))
	var window_note := str(view.get("windows_note", ""))
	if window_note != "":
		lane.note(items, window_note)
	lane.skip(6.0)


func _interest(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var live_wars: Array = view.get("wars", [])
	var recent: Array = view.get("recent_wars", [])
	if live_wars.is_empty() and recent.is_empty():
		return
	var starred: Dictionary = (view.get("wars_page", {}) as Dictionary).get("starred", {})
	lane.caption(items, "LIVE INTEREST")
	for item in live_wars:
		var row: Dictionary = item
		var live_box := lane.row(items, {"id": "war:" + str(row.get("id", "")), "kind": "war",
			"row": row, "flag": EntityLabel.flag(str(row.get("seller_country", ""))),
			"pinned": starred.has(str(row.get("player_id", "")))})
		name_lead(live_box, str(row.get("player_name", "")), str(row.get("player_id", "")))
	LeagueMarketPager.band(items, lane, view.get("wars_page", {}), "tpage:wars",
		bool(view.get("touch", false)))
	for item in recent:
		var row: Dictionary = item
		var closed_box := lane.row(items, {"id": "war:" + str(row.get("id", "")),
			"kind": "war_closed", "row": row,
			"pinned": starred.has(str(row.get("player_id", "")))})
		name_lead(closed_box, str(row.get("player_name", "")), str(row.get("player_id", "")))
	LeagueMarketPager.band(items, lane, view.get("recent_page", {}), "tpage:recent",
		bool(view.get("touch", false)))
	lane.skip(6.0)


func _loans(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var loans: Array = view.get("loans", [])
	if loans.is_empty():
		return
	lane.caption(items, "ON LOAN")
	var picked := str(view.get("loan_pick", ""))
	for item in loans:
		var loan: Dictionary = item
		var deal := str(loan.get("exercise_deal", ""))
		var row_id := "loan:pick:" + str(loan.get("id", ""))
		if deal != "":
			row_id = "deal:" + deal
		var club := str(loan.get("loanee_club_id", ""))
		var pair := MarketCardSplit.card_club(SheetLane.MARGIN, lane.vp.x - SheetLane.MARGIN,
			lane.y, lane.row_h, club)
		var box: Rect2 = pair["card"]
		items.append({"id": row_id, "kind": "loan", "row": loan,
			"flag": EntityLabel.flag(str(loan.get("loanee_country", ""))),
			"selected": deal == "" and str(loan.get("id", "")) == picked, "rect": box})
		if bool(pair["button"]):
			items.append(MarketCardSplit.club_item(club, pair["club"]))
		name_lead(box, str(loan.get("player_name", "")), str(loan.get("player_id", "")))
		lane.y += box.size.y + lane.gap
	LeagueMarketPager.band(items, lane, view.get("loans_page", {}), "tpage:loans",
		bool(view.get("touch", false)))
	lane.skip(ChromeRhythm.CLEAR)
	var touch := bool(view.get("touch", false))
	var bottom: float = MarketMenu.place(items, SheetLane.MARGIN, lane.y, lane.width(),
		touch, _verbs(view), 2)
	lane.y = bottom + ChromeRhythm.CLEAR
	var hint := _hint(view, loans)
	if hint != "":
		lane.note(items, hint, 18.0, 6.0)
	lane.skip(6.0)


func _news(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	var news_h := UiChrome.tap_h(28.0, touch)
	var box := lane.rect(news_h)
	items.append({"id": "", "kind": "caption", "label": "NEWS",
		"rect": Rect2(box.position.x, box.position.y,
			maxf(box.size.x - 148.0, 80.0), news_h)})
	items.append({"id": "transfer:news", "kind": "button", "label": "OPEN FEED",
		"primary": false,
		"rect": Rect2(box.position.x + box.size.x - 140.0, box.position.y, 140.0, news_h)})
	lane.skip(news_h + 6.0)
	var news: Array = view.get("news", [])
	if news.is_empty():
		lane.note(items, "The window has not moved yet.")
	var starred: Dictionary = (view.get("news_page", {}) as Dictionary).get("starred", {})
	for item in news:
		var row: Dictionary = item
		var news_box := lane.row(items, {"id": LeagueMarketView.news_door(row),
			"kind": "market_row", "row": row,
			"pinned": starred.has(str(row.get("player_id", "")))})
		name_lead(news_box, str(row.get("player_name", "")), str(row.get("player_id", "")))
	LeagueMarketPager.band(items, lane, view.get("news_page", {}), "tpage:news", touch)


func _free_agents(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var rows: Array = view.get("free_agents", [])
	if rows.is_empty():
		return
	lane.caption(items, "FREE AGENTS")
	var starred: Dictionary = (view.get("free_page", {}) as Dictionary).get("starred", {})
	for item in rows:
		var row: Dictionary = item
		var box := lane.row(items, {"id": "player:" + str(row.get("id", "")),
			"kind": "free_agent", "row": row,
			"pinned": starred.has(str(row.get("id", "")))})
		name_lead(box, str(row.get("name", "")), str(row.get("id", "")), 12)
	LeagueMarketPager.band(items, lane, view.get("free_page", {}), "tpage:free",
		bool(view.get("touch", false)))
	lane.skip(6.0)


func _movers(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var rows: Array = view.get("movers", [])
	if rows.is_empty():
		return
	lane.caption(items, "TOP MOVERS")
	var starred: Dictionary = (view.get("movers_page", {}) as Dictionary).get("starred", {})
	for item in rows:
		var row: Dictionary = item
		var box := lane.row(items, {"id": "deal:" + str(row.get("id", "")), "kind": "mover",
			"row": row, "flag": EntityLabel.flag(str(row.get("to_country", ""))),
			"pinned": starred.has(str(row.get("player_id", "")))})
		var tail := "%s · %s" % [str(row.get("player_name", "")),
			MarketCurrency.format(int(row.get("fee", 0)))]
		name_trail(box, tail, str(row.get("player_id", "")))
	LeagueMarketPager.band(items, lane, view.get("movers_page", {}), "tpage:movers",
		bool(view.get("touch", false)))


func _pipelines(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var networks: Array = view.get("pipelines", [])
	var corridors: Array = view.get("corridors", [])
	if networks.is_empty() and corridors.is_empty():
		return
	lane.skip(6.0)
	lane.caption(items, "PIPELINES  ·  NETWORKS & CORRIDORS")
	for item in networks:
		var row: Dictionary = item
		lane.row(items, {"id": "club:" + str(row.get("hub_id", "")), "kind": "market_row",
			"row": {"headline": "%s · %d CLUBS" % [str(row.get("label", "")),
				int(row.get("clubs", 0))]},
			"right": "%s ↔ %s" % [str(row.get("hub_abbr", "")), str(row.get("partners", ""))]})
	LeagueMarketPager.band(items, lane, view.get("pipelines_page", {}), "tpage:links",
		bool(view.get("touch", false)))
	for item in corridors:
		var row: Dictionary = item
		lane.row(items, {"id": "", "kind": "market_row",
			"row": {"headline": "%s → %s" % [str(row.get("from_country", "")),
				str(row.get("to_country", ""))]},
			"right": "%d DEALS · %s" % [int(row.get("deals", 0)),
				MarketCurrency.format(int(row.get("fee", 0)))]})


func _verbs(view: Dictionary) -> Array:
	var picked := str(view.get("loan_pick", ""))
	var loan := {}
	for row in view.get("loans", []):
		if str((row as Dictionary).get("id", "")) == picked:
			loan = row
	var idle := loan.is_empty()
	return [
		{"verb": "recall", "label": "RECALL LOAN",
			"disabled": idle or not bool((loan as Dictionary).get("can_recall", true))},
		{"verb": "exercise", "label": "EXERCISE OPTION",
			"disabled": idle or not bool((loan as Dictionary).get("can_exercise", false))},
	]


func _hint(view: Dictionary, loans: Array) -> String:
	var picked := str(view.get("loan_pick", ""))
	var loan := {}
	for row in loans:
		if str((row as Dictionary).get("id", "")) == picked:
			loan = row
			break
	if loan.is_empty():
		return "SELECT A LOAN TO RECALL OR EXERCISE"
	if not bool((loan as Dictionary).get("can_recall", true)):
		return "THIS LOAN HAS A COMPULSORY BUY"
	if not bool((loan as Dictionary).get("can_exercise", false)):
		return "NO OPTION ON THIS LOAN"
	return ""


static func _closed_line(windows: Array) -> String:
	var opens := ""
	for window in windows:
		var when := str((window as Dictionary).get("opens_on", ""))
		if when != "" and (opens == "" or when < opens):
			opens = when
	if opens == "":
		return "THE WINDOW IS CLOSED"
	return "THE WINDOW IS CLOSED · OPENS %s" % opens
