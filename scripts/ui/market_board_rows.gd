class_name MarketBoardRows
extends RefCounted


static func step_label(step: Dictionary) -> String:
	var label := str(step.get("label", ""))
	if label != "":
		return label
	if step.has("kind"):
		return str(step.get("kind", "")).to_upper()
	return MarketDealCopy.state(str(step.get("state", "")))


static func paint(row: SheetRow, rect: Rect2, kind: String, item: Dictionary) -> void:
	var painted := _paint_kind(kind, item)
	var style: Dictionary = painted["style"]
	var icon: Texture2D = item.get("flag", null) as Texture2D
	if bool(item.get("pinned", false)):
		style["edge"] = UiTheme.color(&"gold")
		style["edge_width"] = 2
		style["left_ink"] = UiTheme.color(&"gold")
	if icon != null:
		style["icon"] = icon
	row.show_row(rect, str(painted["left"]), str(painted["right"]), style)


static func _paint_kind(kind: String, item: Dictionary) -> Dictionary:
	match kind:
		"window":
			return _paint_window(item)
		"market_row":
			return _paint_market_row(item)
		"war", "war_closed":
			return _paint_war(item, kind)
		"free_agent":
			return _paint_free_agent(item)
		"loan":
			return _paint_loan(item)
		"mover":
			return _paint_mover(item)
		"bid":
			return _paint_bid(item)
		"term":
			return _paint_term(item)
		"check":
			return _paint_check(item)
		"step":
			return _paint_step(item)
	return {"left": "", "right": "", "style": {"body": true}}


static func _paint_window(item: Dictionary) -> Dictionary:
	var window: Dictionary = item.get("window", {})
	var open := bool(window.get("open", false))
	var left := str(window.get("name", MarketWindows.name(str(window.get("country", ""))))).to_upper()
	var right := "OPEN · CLOSES %s" % str(window.get("closes_on", "")) if open \
		else "CLOSED · OPENS %s" % str(window.get("opens_on", ""))
	var style := {"body": true, "left_size": 12, "left_bold": true,
		"edge": UiTheme.color(&"gold") if open else UiTheme.color(&"border"),
		"right_ink": UiTheme.color(&"gold") if open else UiTheme.color(&"dim"),
		"right_bold": true}
	return {"left": left, "right": right, "style": style}


static func _paint_market_row(item: Dictionary) -> Dictionary:
	var news: Dictionary = item.get("row", {})
	var style := {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
	if item.has("right_inset"):
		style["right_inset"] = float(item.get("right_inset", 0.0))
	return {"left": str(news.get("headline", "")), "right": str(item.get("right", "")),
		"style": style}


static func _paint_war(item: Dictionary, kind: String) -> Dictionary:
	var war: Dictionary = item.get("row", {})
	var right := ""
	if kind == "war":
		right = "%d BIDDERS · %s" % [int(war.get("bidders", 0)),
			MarketCurrency.format(int(war.get("lead", 0)))]
	else:
		right = str(war.get("state", "")).to_upper()
	var style := {"body": true, "right_ink": UiTheme.color(&"gold") if kind == "war" \
		else UiTheme.color(&"dim"), "right_bold": true}
	return {"left": "%s → %s" % [str(war.get("player_name", "")),
		str(war.get("seller_name", ""))], "right": right, "style": style}


static func _paint_free_agent(item: Dictionary) -> Dictionary:
	var agent: Dictionary = item.get("row", {})
	return {"left": str(agent.get("name", "")),
		"right": "%s · %s · %s" % [str(agent.get("pos", "")), str(agent.get("ovr", "")),
			str(agent.get("last_club", ""))],
		"style": {"body": true, "left_size": 12}}


static func _paint_loan(item: Dictionary) -> Dictionary:
	var loan: Dictionary = item.get("row", {})
	return {"left": "%s → %s" % [str(loan.get("player_name", "")),
			str(loan.get("loanee_name", ""))],
		"right": "ENDS %s" % str(loan.get("end_date", "")),
		"style": {"body": true, "right_inset": 132.0}}


static func _paint_mover(item: Dictionary) -> Dictionary:
	var mover: Dictionary = item.get("row", {})
	return {"left": "%s → %s" % [str(mover.get("from_name", "")), str(mover.get("to_name", ""))],
		"right": "%s · %s" % [str(mover.get("player_name", "")),
			MarketCurrency.format(int(mover.get("fee", 0)))],
		"style": {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}}


static func _paint_bid(item: Dictionary) -> Dictionary:
	var bid: Dictionary = item.get("row", {})
	var live := str(bid.get("state", "")) == MarketWars.ACTIVE
	var right := MarketCurrency.format(int(bid.get("fee", 0)))
	if bool(item.get("lead", false)):
		right = "%s · HIGHEST" % right
	var style := {"body": true, "right_ink": UiTheme.color(&"gold") if live \
		else UiTheme.color(&"dim"), "right_bold": true}
	if bool(item.get("selected", false)):
		style["edge"] = UiTheme.color(&"gold")
		style["edge_width"] = 1
	return {"left": str(bid.get("buyer_name", "")), "right": right, "style": style}


static func _paint_term(item: Dictionary) -> Dictionary:
	return {"left": str(item.get("label", "")), "right": str(item.get("value", "")),
		"style": {"body": false, "left_size": 10, "left_bold": false,
			"left_ink": UiTheme.color(&"dim"), "right_size": 11, "right_bold": true,
			"right_ink": UiTheme.color(&"text")}}


static func _paint_check(item: Dictionary) -> Dictionary:
	var check: Dictionary = item.get("row", {})
	var ok := bool(check.get("ok", false))
	var ink: Color = UiTheme.color(&"gold") if ok else UiTheme.color(&"danger")
	var right := "OK"
	if not ok:
		right = str(check.get("code", ""))
	elif str(check.get("name", "")) == "permit":
		right = str(check.get("detail", ""))
	return {"left": str(check.get("name", "")).to_upper(), "right": right,
		"style": {"body": false, "left_size": 10, "left_ink": ink, "right_size": 10,
			"right_ink": ink}}


static func _paint_step(item: Dictionary) -> Dictionary:
	var step: Dictionary = item.get("row", {})
	return {"left": "%s  %s" % [str(step.get("date", "")), step_label(step)],
		"right": str(step.get("right", step.get("reason", step.get("detail", "")))),
		"style": {"body": false, "left_size": 10, "left_bold": false,
			"left_ink": UiTheme.color(&"soft")}}
