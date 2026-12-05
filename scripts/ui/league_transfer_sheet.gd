class_name LeagueTransferSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var hints := DateHints.new()

var board := MarketBoard.new()


func settle(items: Array, vp: Vector2) -> void:
	board.settle(items, vp)


func body_board() -> Control:
	return board


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var y := HEADER + 12.0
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
				"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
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
		for item in loans:
			var loan: Dictionary = item
			var door := "deal:" + str(loan.get("exercise_deal", "")) \
				if str(loan.get("exercise_deal", "")) != "" else ""
			items.append({"id": door, "kind": "loan", "row": loan,
				"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			if str(loan.get("exercise_deal", "")) == "" and bool(loan.get("can_exercise", false)):
				items.append({"id": "god:exercise:" + str(loan.get("id", "")), "kind": "button",
					"label": "EXERCISE", "primary": false,
					"rect": Rect2(vp.x - 24.0 - 120.0, y + 4.0, 120.0,
						UiChrome.tap_h(28.0, touch))})
			elif bool(loan.get("can_recall", true)):
				items.append({"id": "god:recall:" + str(loan.get("id", "")), "kind": "button",
					"label": "RECALL", "primary": false,
					"rect": Rect2(vp.x - 24.0 - 120.0, y + 4.0, 120.0,
						UiChrome.tap_h(28.0, touch))})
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
				"row": row, "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + GAP
	return items


static func _closed_line(windows: Array) -> String:
	var opens := ""
	for window in windows:
		var when := str((window as Dictionary).get("opens_on", ""))
		if when != "" and (opens == "" or when < opens):
			opens = when
	if opens == "":
		return "THE WINDOW IS CLOSED"
	return "THE WINDOW IS CLOSED · OPENS %s" % opens

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "TRANSFERS", str(view.get("date", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
