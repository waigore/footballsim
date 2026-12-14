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
	var left := ""
	var right := ""
	var style := {"body": true}
	var icon: Texture2D = item.get("flag", null) as Texture2D
	if bool(item.get("pinned", false)):
		style["edge"] = UiTheme.color(&"gold")
		style["edge_width"] = 2
		style["left_ink"] = UiTheme.color(&"gold")
	match kind:
		"window":
			var window: Dictionary = item.get("window", {})
			var open := bool(window.get("open", false))
			left = str(window.get("name", MarketWindows.name(str(window.get("country", ""))))).to_upper()
			right = "OPEN · CLOSES %s" % str(window.get("closes_on", "")) if open \
				else "CLOSED · OPENS %s" % str(window.get("opens_on", ""))
			style = {"body": true, "left_size": 12, "left_bold": true,
				"edge": UiTheme.color(&"gold") if open else UiTheme.color(&"border"),
				"right_ink": UiTheme.color(&"gold") if open else UiTheme.color(&"dim"),
				"right_bold": true}
		"market_row":
			var news: Dictionary = item.get("row", {})
			left = str(news.get("headline", ""))
			right = str(item.get("right", ""))
			style = {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
			if item.has("right_inset"):
				style["right_inset"] = float(item.get("right_inset", 0.0))
		"war", "war_closed":
			var war: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(war.get("player_name", "")), str(war.get("seller_name", ""))]
			if kind == "war":
				right = "%d BIDDERS · %s" % [int(war.get("bidders", 0)),
					MarketCurrency.format(int(war.get("lead", 0)))]
			else:
				right = str(war.get("state", "")).to_upper()
			style = {"body": true, "right_ink": UiTheme.color(&"gold") if kind == "war" \
				else UiTheme.color(&"dim"), "right_bold": true}
		"free_agent":
			var agent: Dictionary = item.get("row", {})
			left = str(agent.get("name", ""))
			right = "%s · %s · %s" % [str(agent.get("pos", "")), str(agent.get("ovr", "")),
				str(agent.get("last_club", ""))]
			style = {"body": true, "left_size": 12}
		"loan":
			var loan: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(loan.get("player_name", "")), str(loan.get("loanee_name", ""))]
			right = "ENDS %s" % str(loan.get("end_date", ""))
			style = {"body": true, "right_inset": 132.0}
		"mover":
			var mover: Dictionary = item.get("row", {})
			left = "%s → %s" % [str(mover.get("from_name", "")), str(mover.get("to_name", ""))]
			right = "%s · %s" % [str(mover.get("player_name", "")),
				MarketCurrency.format(int(mover.get("fee", 0)))]
			style = {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
		"bid":
			var bid: Dictionary = item.get("row", {})
			var live := str(bid.get("state", "")) == MarketWars.ACTIVE
			var lead := bool(item.get("lead", false))
			left = str(bid.get("buyer_name", ""))
			right = MarketCurrency.format(int(bid.get("fee", 0)))
			if lead:
				right = "%s · HIGHEST" % right
			style = {"body": true, "right_ink": UiTheme.color(&"gold") if live \
				else UiTheme.color(&"dim"), "right_bold": true}
			if bool(item.get("selected", false)):
				style["edge"] = UiTheme.color(&"gold")
				style["edge_width"] = 1
		"term":
			left = str(item.get("label", ""))
			right = str(item.get("value", ""))
			style = {"body": false, "left_size": 10, "left_bold": false,
				"left_ink": UiTheme.color(&"dim"), "right_size": 11, "right_bold": true,
				"right_ink": UiTheme.color(&"text")}
		"check":
			var check: Dictionary = item.get("row", {})
			var ok := bool(check.get("ok", false))
			var ink: Color = UiTheme.color(&"gold") if ok else UiTheme.color(&"danger")
			left = str(check.get("name", "")).to_upper()
			right = "OK"
			if not ok:
				right = str(check.get("code", ""))
			elif str(check.get("name", "")) == "permit":
				right = str(check.get("detail", ""))
			style = {"body": false, "left_size": 10, "left_ink": ink, "right_size": 10,
				"right_ink": ink}
		"step":
			var step: Dictionary = item.get("row", {})
			left = "%s  %s" % [str(step.get("date", "")), step_label(step)]
			right = str(step.get("right", step.get("reason", step.get("detail", ""))))
			style = {"body": false, "left_size": 10, "left_bold": false,
				"left_ink": UiTheme.color(&"soft")}
	if bool(item.get("pinned", false)):
		style["edge"] = UiTheme.color(&"gold")
		style["edge_width"] = 2
		style["left_ink"] = UiTheme.color(&"gold")
	if icon != null:
		style["icon"] = icon
	row.show_row(rect, left, right, style)
