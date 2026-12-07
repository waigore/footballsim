class_name LeagueTransferSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "TRANSFERS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var y := start
	items.append({"id": "", "kind": "caption", "label": "WINDOWS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var windows: Array = view.get("windows", [])
	for window in windows:
		var row: Dictionary = window
		items.append({"id": "transfer:window:" + str(row.get("country", "")), "kind": "window",
			"window": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	if not bool(view.get("any_open", false)) and not windows.is_empty():
		items.append({"id": "", "kind": "note", "label": _closed_line(windows),
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	y += 6.0
	var live_wars: Array = view.get("wars", [])
	if not live_wars.is_empty() or not (view.get("recent_wars", []) as Array).is_empty():
		items.append({"id": "", "kind": "caption", "label": "LIVE INTEREST",
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 24.0
		for item in live_wars:
			var row: Dictionary = item
			items.append({"id": "war:" + str(row.get("id", "")), "kind": "war",
				"row": row, "flag": EntityLabel.flag(str(row.get("seller_country", ""))),
				"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + GAP
		for item in view.get("recent_wars", []):
			var row: Dictionary = item
			items.append({"id": "war:" + str(row.get("id", "")), "kind": "war_closed",
				"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + GAP
		y += 6.0
	var loans: Array = view.get("loans", [])
	if not loans.is_empty():
		items.append({"id": "", "kind": "caption", "label": "ON LOAN",
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 24.0
		var picked := str(view.get("loan_pick", ""))
		for item in loans:
			var loan: Dictionary = item
			var live := str(loan.get("exercise_deal", "")) != ""
			var row := {"id": "loan:pick:" + str(loan.get("id", "")), "kind": "loan",
				"row": loan, "flag": EntityLabel.flag(str(loan.get("loanee_country", ""))),
				"selected": str(loan.get("id", "")) == picked,
				"rect": Rect2(24.0, y, vp.x - 48.0, row_h)}
			items.append(row)
			var club := str(loan.get("loanee_club_id", ""))
			if club != "":
				items.append({"id": "club:" + club, "kind": "",
					"rect": Rect2(24.0, y, (vp.x - 48.0) * 0.4, row_h)})
			if live:
				var deal := "deal:" + str(loan.get("exercise_deal", ""))
				items.append({"id": deal, "kind": "",
					"rect": Rect2(24.0 + (vp.x - 48.0) * 0.4, y, (vp.x - 48.0) * 0.6, row_h)})
			y += row_h + GAP
		y += 6.0
	var news_h := UiChrome.tap_h(28.0, touch)
	items.append({"id": "", "kind": "caption", "label": "NEWS",
		"rect": Rect2(24.0, y, maxf(vp.x - 48.0 - 148.0, 80.0), news_h)})
	items.append({"id": "transfer:news", "kind": "button", "label": "OPEN FEED",
		"primary": false, "rect": Rect2(vp.x - 24.0 - 140.0, y, 140.0, news_h)})
	y += news_h + 6.0
	var news: Array = view.get("news", [])
	if news.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "The window has not moved yet.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in news:
		var row: Dictionary = item
		var door := LeagueMarketView.news_door(row)
		items.append({"id": door, "kind": "market_row",
			"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	y += 6.0
	var free_agents: Array = view.get("free_agents", [])
	if not free_agents.is_empty():
		items.append({"id": "", "kind": "caption", "label": "FREE AGENTS",
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 24.0
		for item in free_agents:
			var row: Dictionary = item
			items.append({"id": "player:" + str(row.get("id", "")), "kind": "free_agent",
				"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + GAP
		y += 6.0
	var movers: Array = view.get("movers", [])
	if not movers.is_empty():
		items.append({"id": "", "kind": "caption", "label": "TOP MOVERS",
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 24.0
		for item in movers:
			var row: Dictionary = item
			items.append({"id": "deal:" + str(row.get("id", "")), "kind": "mover",
				"row": row, "flag": EntityLabel.flag(str(row.get("to_country", ""))),
				"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + GAP
	items.append_array(_menu(view, vp, touch, loans))


func _menu(view: Dictionary, vp: Vector2, touch: bool, loans: Array) -> Array:
	if loans.is_empty():
		return []
	return MarketMenu.items(vp, touch, _verbs(view), _menu_open(view))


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


func _menu_open(view: Dictionary) -> bool:
	return str(view.get("menu", "")) == "recall"


static func _closed_line(windows: Array) -> String:
	var opens := ""
	for window in windows:
		var when := str((window as Dictionary).get("opens_on", ""))
		if when != "" and (opens == "" or when < opens):
			opens = when
	if opens == "":
		return "THE WINDOW IS CLOSED"
	return "THE WINDOW IS CLOSED · OPENS %s" % opens
