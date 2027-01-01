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
	var spec := _row_spec(kind, item)
	var style: Dictionary = spec["style"]
	_apply_pin(style, item)
	var icon: Texture2D = item.get("flag", null) as Texture2D
	if icon != null:
		style["icon"] = icon
	row.show_row(rect, str(spec["left"]), str(spec["right"]), style)


static func _row_spec(kind: String, item: Dictionary) -> Dictionary:
	match kind:
		"window":
			return _window_spec(item)
		"market_row":
			return _market_row_spec(item)
		"war", "war_closed":
			return _war_spec(item, kind == "war")
		"free_agent":
			return _free_agent_spec(item)
		"loan":
			return _loan_spec(item)
		"mover":
			return _mover_spec(item)
		"bid":
			return _bid_spec(item)
		"term":
			return _term_spec(item)
		"verdict":
			return _verdict_spec(item)
		"check":
			return _check_spec(item)
		"step":
			return _step_spec(item)
		"link_row":
			return _link_row_spec(item)
	return {"left": "", "right": "", "style": {"body": true}}


static func _link_row_spec(item: Dictionary) -> Dictionary:
	var link: Dictionary = item.get("row", {})
	var left := "%s → %s" % [str(link.get("parent_name", "")).to_upper(),
		str(link.get("feeder_name", "")).to_upper()]
	var kind_label := str(link.get("kind_label", ""))
	var terms := str(link.get("terms", ""))
	var style := {"body": true, "left_size": &"meta", "left_bold": true, "sub_size": &"caption",
		"sub_left_ink": UiTheme.color(&"gold"),
		"sub_right_ink": UiTheme.color(&"dim")}
	if bool(item.get("narrow", false)):
		style["sub_left"] = "%s · %s" % [kind_label, terms]
		style["sub_wrap"] = true
	else:
		style["sub_left"] = kind_label
		style["sub_right"] = terms
	return {"left": left, "right": "", "style": style}


static func _window_spec(item: Dictionary) -> Dictionary:
	var window: Dictionary = item.get("window", {})
	var open := bool(window.get("open", false))
	var left := str(window.get("name", MarketWindows.name(str(window.get("country", ""))))).to_upper()
	var right := "OPEN · CLOSES %s" % str(window.get("closes_on", "")) if open \
		else "CLOSED · OPENS %s" % str(window.get("opens_on", ""))
	var style := {"body": true, "left_size": &"meta", "left_bold": true,
		"edge": UiTheme.color(&"gold") if open else UiTheme.color(&"border"),
		"right_ink": UiTheme.color(&"gold") if open else UiTheme.color(&"dim"),
		"right_bold": true}
	return {"left": left, "right": right, "style": style}


static func _market_row_spec(item: Dictionary) -> Dictionary:
	var news: Dictionary = item.get("row", {})
	var left := str(news.get("headline", ""))
	var right := str(item.get("right", ""))
	var style := {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
	if item.has("right_tone"):
		style["right_ink"] = UiTheme.color(StringName(str(item.get("right_tone", "gold"))))
	if item.has("right_inset"):
		style["right_inset"] = float(item.get("right_inset", 0.0))
	return {"left": left, "right": right, "style": style}


static func _war_spec(item: Dictionary, live: bool) -> Dictionary:
	var war: Dictionary = item.get("row", {})
	var left := "%s → %s" % [str(war.get("player_name", "")), str(war.get("seller_name", ""))]
	var right := ""
	if live:
		right = "%d BIDDERS · %s" % [int(war.get("bidders", 0)),
			MarketCurrency.format(int(war.get("lead", 0)))]
	else:
		right = str(war.get("state", "")).to_upper()
	var style := {"body": true, "right_ink": UiTheme.color(&"gold") if live \
		else UiTheme.color(&"dim"), "right_bold": true}
	return {"left": left, "right": right, "style": style}


static func _free_agent_spec(item: Dictionary) -> Dictionary:
	var agent: Dictionary = item.get("row", {})
	var left := str(agent.get("name", ""))
	var right := "%s · %s · %s" % [str(agent.get("pos", "")), str(agent.get("ovr", "")),
		str(agent.get("last_club", ""))]
	var style := {"body": true, "left_size": &"meta"}
	return {"left": left, "right": right, "style": style}


static func _loan_spec(item: Dictionary) -> Dictionary:
	var loan: Dictionary = item.get("row", {})
	var left := "%s → %s" % [str(loan.get("player_name", "")), str(loan.get("loanee_name", ""))]
	var right := "ENDS %s" % str(loan.get("end_date", ""))
	var style := {"body": true}
	_apply_selected(style, item)
	if bool(item.get("selected", false)):
		style["left_ink"] = UiTheme.color(&"gold")
	return {"left": left, "right": right, "style": style}


static func _mover_spec(item: Dictionary) -> Dictionary:
	var mover: Dictionary = item.get("row", {})
	var left := "%s → %s" % [str(mover.get("from_name", "")), str(mover.get("to_name", ""))]
	var right := "%s · %s" % [str(mover.get("player_name", "")),
		MarketCurrency.format(int(mover.get("fee", 0)))]
	var style := {"body": true, "right_ink": UiTheme.color(&"gold"), "right_bold": true}
	return {"left": left, "right": right, "style": style}


static func _bid_spec(item: Dictionary) -> Dictionary:
	var bid: Dictionary = item.get("row", {})
	var live := str(bid.get("state", "")) == MarketWars.ACTIVE
	var lead := bool(item.get("lead", false))
	var left := str(bid.get("buyer_name", ""))
	var right := MarketCurrency.format(int(bid.get("fee", 0)))
	if lead:
		right = "%s · HIGHEST" % right
	var style := {"body": true, "left_ink": UiTheme.color(&"text") if live \
		else UiTheme.color(&"dim"), "right_ink": UiTheme.color(&"gold") if live \
		else UiTheme.color(&"dim"), "right_bold": true,
		"pickable": live and bool(item.get("pickable", false)),
		"selected": bool(item.get("selected", false))}
	var rationale := str(item.get("rationale", ""))
	if rationale != "":
		style["sub_left"] = rationale
		style["sub_size"] = &"caption"
		style["sub_left_ink"] = UiTheme.color(&"soft")
		style["sub_wrap"] = true
	if not live:
		var shown_state := str(bid.get("state", "")).to_upper()
		if shown_state != "":
			left = "%s · %s" % [left, shown_state]
	else:
		_apply_selected(style, item)
	return {"left": left, "right": right, "style": style}


static func _apply_selected(style: Dictionary, item: Dictionary) -> void:
	if not bool(item.get("selected", false)):
		return
	style["fill"] = UiTheme.color(&"gold").darkened(0.74)
	style["edge"] = UiTheme.color(&"gold")
	style["edge_width"] = 2


static func _term_spec(item: Dictionary) -> Dictionary:
	var left := str(item.get("label", ""))
	var right := str(item.get("value", ""))
	var style := {"body": false, "left_size": &"caption", "left_bold": false,
		"left_ink": UiTheme.color(&"dim"), "right_size": &"label", "right_bold": true,
		"right_ink": UiTheme.color(&"text")}
	return {"left": left, "right": right, "style": style}


static func _verdict_spec(item: Dictionary) -> Dictionary:
	var tone := str(item.get("tone", "open"))
	var ink: Color = UiTheme.color(&"gold") if tone == "signed" else UiTheme.color(&"soft")
	var edge: Color = UiTheme.color(&"gold") if tone == "signed" else UiTheme.color(&"border")
	if tone == "alert":
		ink = UiTheme.color(&"danger")
		edge = UiTheme.color(&"danger")
	var style := {"body": true, "fill": UiTheme.color(&"panel_light"), "edge": edge,
		"left_size": &"meta", "left_bold": true, "left_ink": ink, "left_inset": 14.0,
		"right_size": &"caption", "right_bold": true, "right_ink": UiTheme.color(&"dim"),
		"right_inset": 14.0}
	return {"left": str(item.get("label", "")), "right": str(item.get("right", "")),
		"style": style}


static func _check_spec(item: Dictionary) -> Dictionary:
	var check: Dictionary = item.get("row", {})
	var ok := bool(check.get("ok", false))
	var warning := bool(check.get("warning", false))
	var left := MarketDealCopy.gate(str(check.get("name", "")))
	var right := MarketDealCopy.check_result(check)
	if ok:
		var ink: Color = UiTheme.color(&"gold") if warning else UiTheme.color(&"dim")
		var style := {"body": false, "left_size": &"caption", "left_bold": warning,
			"left_ink": ink, "right_size": &"caption", "right_bold": warning, "right_ink": ink}
		return {"left": left, "right": right, "style": style}
	var alert: Color = UiTheme.color(&"danger")
	var callout := {"body": true, "fill": UiTheme.color(&"panel_light"), "edge": alert,
		"left_size": &"meta", "left_bold": true, "left_ink": alert, "right_size": &"label",
		"right_bold": true, "right_ink": alert}
	return {"left": left, "right": right, "style": callout}


static func _step_spec(item: Dictionary) -> Dictionary:
	var step: Dictionary = item.get("row", {})
	var left := "%s  %s" % [str(step.get("date", "")), step_label(step)]
	var right := str(step.get("right", step.get("reason", step.get("detail", ""))))
	var style := {"body": false, "left_size": &"caption", "left_bold": false,
		"left_ink": UiTheme.color(&"soft")}
	return {"left": left, "right": right, "style": style}


static func _apply_pin(style: Dictionary, item: Dictionary) -> void:
	if not bool(item.get("pinned", false)):
		return
	style["edge"] = UiTheme.color(&"gold")
	style["edge_width"] = 2
	style["left_ink"] = UiTheme.color(&"gold")
