class_name MarketBoard
extends Control

enum Flavour { TRANSFERS, DEAL, WAR, NEWS }

var flavour := Flavour.TRANSFERS

var _rows: Array = []


func _init() -> void:
	name = "MarketBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := 0
	for item in items:
		var row := _borrow(used)
		used += 1
		_show(row, item["rect"] as Rect2, item)
	WikiNodePool.hide_tail(_rows, used)


func _show(row: SheetRow, rect: Rect2, item: Dictionary) -> void:
	match str(item.get("kind", "")):
		"title":
			row.single(rect, str(item.get("label", "")), 16, true, &"gold", 16.0)
		"caption":
			row.single(rect, str(item.get("label", "")), 10, true, &"dim", 14.0)
		"note":
			row.single(rect, str(item.get("label", "")), 10, false, &"soft", 14.0)
		"button":
			row.pill(rect, str(item.get("label", "")), 12, bool(item.get("primary", false)),
				not bool(item.get("disabled", false)))
		"window":
			_window(row, rect, item["window"] as Dictionary)
		"market_row":
			_news(row, rect, item["row"] as Dictionary)
		"war":
			_war_row(row, rect, item["row"] as Dictionary, true)
		"war_closed":
			_war_row(row, rect, item["row"] as Dictionary, false)
		"free_agent":
			_agent(row, rect, item["row"] as Dictionary)
		"loan":
			_loan(row, rect, item["row"] as Dictionary)
		"mover":
			_mover(row, rect, item["row"] as Dictionary)
		"term":
			row.plain_pair(rect, str(item.get("label", "")), str(item.get("value", "")),
				&"dim", &"text", 10, 11)
		"check":
			_check(row, rect, item["row"] as Dictionary)
		"step":
			_step(row, rect, item["row"] as Dictionary)
		"bid":
			_bid(row, rect, item["row"] as Dictionary)


func _window(row: SheetRow, rect: Rect2, window: Dictionary) -> void:
	var open := bool(window.get("open", false))
	var label := str(window.get("name", MarketWindows.name(str(window.get("country", "")))))
	var tail := "OPEN · CLOSES %s" % str(window.get("closes_on", "")) if open \
		else "CLOSED · OPENS %s" % str(window.get("opens_on", ""))
	row.panel_pair(rect, label.to_upper(), tail, &"text", &"gold" if open else &"dim",
		&"panel", &"gold" if open else &"border", 6, 12, 9)


func _news(row: SheetRow, rect: Rect2, news: Dictionary) -> void:
	var tail := ""
	if flavour == Flavour.NEWS:
		tail = str(news.get("kind", "")).to_upper()
	row.panel_pair(rect, str(news.get("headline", "")), tail, &"text", &"gold",
		&"panel", &"border", 6, 11, 9)


func _war_row(row: SheetRow, rect: Rect2, war: Dictionary, live: bool) -> void:
	var tail := "%d BIDDERS · %s" % [int(war.get("bidders", 0)),
		MarketCurrency.format(int(war.get("lead", 0)))] if live \
		else str(war.get("state", "")).to_upper()
	row.panel_pair(rect, "%s → %s" % [str(war.get("player_name", "")),
		str(war.get("seller_name", ""))], tail, &"text", &"gold" if live else &"dim",
		&"panel", &"border", 6, 11, 9)


func _agent(row: SheetRow, rect: Rect2, agent: Dictionary) -> void:
	row.panel_pair(rect, str(agent.get("name", "")),
		"%s · %s · %s" % [str(agent.get("pos", "")), str(agent.get("ovr", "")),
			str(agent.get("last_club", ""))], &"text", &"dim", &"panel", &"border", 6, 12, 9)


func _loan(row: SheetRow, rect: Rect2, loan: Dictionary) -> void:
	row.panel_pair(rect, "%s → %s" % [str(loan.get("player_name", "")),
		str(loan.get("loanee_name", ""))], "ENDS %s" % str(loan.get("end_date", "")),
		&"text", &"dim", &"panel", &"border", 6, 11, 9)


func _mover(row: SheetRow, rect: Rect2, mover: Dictionary) -> void:
	row.panel_pair(rect, "%s → %s" % [str(mover.get("from_name", "")),
		str(mover.get("to_name", ""))], "%s · %s" % [str(mover.get("player_name", "")),
			MarketCurrency.format(int(mover.get("fee", 0)))], &"text", &"gold",
		&"panel", &"border", 6, 11, 9)


func _check(row: SheetRow, rect: Rect2, check: Dictionary) -> void:
	var ok := bool(check.get("ok", false))
	var right := "OK"
	if not ok:
		right = str(check.get("code", ""))
	elif str(check.get("name", "")) == "permit":
		right = str(check.get("detail", ""))
	var ink: StringName = &"gold" if ok else &"danger"
	row.plain_pair(rect, str(check.get("name", "")).to_upper(), right, ink, ink, 10, 10)


func _step(row: SheetRow, rect: Rect2, step: Dictionary) -> void:
	var lead := "%s  %s" % [str(step.get("date", "")),
		MarketDealCopy.state(str(step.get("state", "")))]
	var tail := str(step.get("reason", ""))
	if flavour == Flavour.WAR:
		lead = "%s  %s" % [str(step.get("date", "")), str(step.get("kind", "")).to_upper()]
		tail = str(step.get("detail", ""))
	row.plain_pair(rect, lead, tail, &"soft", &"dim", 10, 9)


func _bid(row: SheetRow, rect: Rect2, bid: Dictionary) -> void:
	var active := str(bid.get("state", "")) == MarketWars.ACTIVE
	row.panel_pair(rect, str(bid.get("buyer_name", "")),
		"%s · %s" % [MarketCurrency.format(int(bid.get("fee", 0))),
			str(bid.get("state", "")).to_upper()], &"text",
		&"gold" if active else &"dim", &"panel", &"border", 6, 11, 9)


func _borrow(index: int) -> SheetRow:
	return WikiNodePool.borrow(_rows, self, "Row", index, _make) as SheetRow


static func _make() -> Control:
	return SheetRow.new()
