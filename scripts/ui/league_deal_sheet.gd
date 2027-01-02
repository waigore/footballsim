class_name LeagueDealSheet
extends LeagueBoardSheet


const TOGGLE_H := 44.0


func _chrome_title(_view: Dictionary) -> String:
	return "DEAL"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	if bool(view.get("empty", true)):
		lane.note(items, "That deal is no longer in the book.")
		return
	var pid := str(view.get("player_id", ""))
	var player := ViewCopy.player(view)
	var title_h := SheetLane.line_h(24.0, lane.gap, UiTheme.bold(), SheetLane.TITLE_SIZE)
	var title := lane.row(items, {"id": "player:" + pid if pid != "" else "", "kind": "title",
		"label": player}, title_h)
	name_lead(title, player, pid, 16)
	var subtitle := str(view.get("player_subtitle", ""))
	if subtitle != "":
		lane.note(items, subtitle, 18.0, 4.0)
	_verdict(items, lane, view)
	if str(view.get("loan_back_text", "")) != "":
		lane.note(items, str(view["loan_back_text"]), 22.0, 4.0)
	_briefing(items, lane, view)
	_route_package(items, lane, view, vp, touch)
	if can_show_strip(view):
		var y: float = lane.y
		y = MarketMenu.line(items, strip_line(view), SheetLane.MARGIN, y, lane.width())
		y = MarketMenu.place(items, SheetLane.MARGIN, y, lane.width(), touch,
			_verbs(view), 4)
		lane.y = y + ChromeRhythm.CLEAR
	_compliance(items, lane, view, touch)
	if view.has("news"):
		lane.caption(items, "RELATED NEWS", 18.0)
		var related: Array = view.get("news", []) as Array
		if related.is_empty():
			lane.note(items, "NO NEWS COVERAGE YET", 22.0, 6.0)
		else:
			_related_news(items, lane, related, row_h)
			lane.skip(8.0)
	var state := str(view.get("state", ""))
	var window_open := bool((view.get("window", {}) as Dictionary).get("open", false))
	if not can_show_strip(view) and state != MarketDealRecords.SIGNED and not window_open:
		lane.note(items, _window_line(view), 22.0, 6.0)



func _verdict(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var state := str(view.get("state", ""))
	var deal: Dictionary = view.get("deal", {})
	var label := MarketDealCopy.verdict(state, str(view.get("reason", "")),
		str(view.get("clears_on", deal.get("clears_on", ""))))
	var tone := "open"
	if state == MarketDealRecords.SIGNED:
		tone = "signed"
	elif state == MarketDealRecords.FAILED or state == MarketDealRecords.BLOCKED:
		tone = "alert"
	lane.row(items, {"id": "", "kind": "verdict", "label": label,
		"right": str(view.get("date", "")), "tone": tone}, 32.0, 6.0)


func _briefing(items: Array, lane: SheetLane, view: Dictionary) -> void:
	var line := str(view.get("briefing", ""))
	if line == "":
		line = MarketDealCopy.briefing(view)
	lane.note(items, line, 22.0, 8.0)
	var why := str(view.get("briefing_rationale", ""))
	if why != "":
		lane.wrapped_note(items, why, 22.0, 8.0)
	var pricing := str(view.get("briefing_pricing", ""))
	if pricing != "":
		lane.wrapped_note(items, pricing, 22.0, 8.0)


func _route_package(items: Array, lane: SheetLane, view: Dictionary, vp: Vector2,
		touch: bool) -> void:
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	var w := lane.width()
	var card_h: float = MarketBoardLayout.deal_card_height(touch)
	var cap_h := SheetLane.line_h(16.0, 4.0, UiTheme.bold(), SheetLane.CAPTION_SIZE)
	if int(split["cols"]) >= 2:
		var cell_w := float(split["cell_w"])
		var xs: Array = split["xs"]
		var left := float(xs[0])
		var right := float(xs[1])
		items.append({"id": "", "kind": "caption", "label": "ROUTE",
			"rect": Rect2(left, lane.y, cell_w, cap_h)})
		items.append({"id": "", "kind": "caption", "label": "PACKAGE",
			"rect": Rect2(right, lane.y, cell_w, cap_h)})
		lane.skip(cap_h + 4.0)
		_route_card(items, Rect2(left, lane.y, cell_w, card_h), view, touch)
		_package_card(items, Rect2(right, lane.y, cell_w, card_h), view)
		lane.skip(card_h + ChromeRhythm.CLEAR)
		return
	items.append({"id": "", "kind": "caption", "label": "ROUTE",
		"rect": Rect2(SheetLane.MARGIN, lane.y, w, cap_h)})
	lane.skip(cap_h + 4.0)
	_route_card(items, Rect2(SheetLane.MARGIN, lane.y, w, card_h), view, touch)
	lane.skip(card_h + ChromeRhythm.CLEAR)
	items.append({"id": "", "kind": "caption", "label": "PACKAGE",
		"rect": Rect2(SheetLane.MARGIN, lane.y, w, cap_h)})
	lane.skip(cap_h + 4.0)
	_package_card(items, Rect2(SheetLane.MARGIN, lane.y, w, card_h), view)
	lane.skip(card_h + ChromeRhythm.CLEAR)


func _route_card(items: Array, card: Rect2, view: Dictionary, touch: bool) -> void:
	var route_h: float = MarketBoardLayout.outcome_route_h(touch)
	var pad: float = MarketBoardLayout.PAD_X
	var route := Rect2(card.position.x + pad,
		card.position.y + (card.size.y - route_h) * 0.5,
		card.size.x - pad * 2.0, route_h)
	items.append({"id": "", "kind": "outcome", "sold": true,
		"seller_name": str(view.get("from_name", ViewCopy.club(view, "FROM"))),
		"buyer_name": str(view.get("to_name", ViewCopy.club(view, "TO"))),
		"seller_flag": EntityLabel.flag(str(view.get("from_country", ""))),
		"buyer_flag": EntityLabel.flag(str(view.get("to_country", ""))),
		"metrics": "", "delta": "", "body": "",
		"route_rect": route, "metrics_rect": Rect2(route.position, Vector2.ZERO),
		"rect": card})
	_club_door(items, Rect2(route.position, Vector2(route.size.x * 0.5 - 8.0, route.size.y)),
		str(view.get("from_id", ViewCopy.club_id(view, "FROM"))))
	_club_door(items, Rect2(route.position.x + route.size.x * 0.5, route.position.y,
		route.size.x * 0.5, route.size.y), str(view.get("to_id", ViewCopy.club_id(view, "TO"))))


func _package_card(items: Array, rect: Rect2, view: Dictionary) -> void:
	var years := int(view.get("years", 1))
	var line := "%s · %d %s" % [str(view.get("wage_text", "")), years,
		"YEAR" if years == 1 else "YEARS"]
	var foot := "AGENT %s · BONUS %s · SELL-ON %s" % [
		str(view.get("agent_text", "")), str(view.get("bonus_text", "")),
		str(view.get("sell_on_text", ""))]
	items.append({"id": "", "kind": "package", "caption": "FEE",
		"fee": str(view.get("fee_text", "")), "line": line, "foot": foot, "rect": rect})


func _compliance(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	var blockers: Array = []
	var warnings: Array = []
	var passes: Array = []
	for check in view.get("checks", []):
		var row: Dictionary = check
		if not bool(row.get("ok", false)):
			blockers.append(row)
		elif bool(row.get("warning", false)):
			warnings.append(row)
		else:
			passes.append(row)
	var has_checks: bool = not (blockers.is_empty() and warnings.is_empty() and passes.is_empty())
	var raw := str(view.get("rationale_raw", ""))
	var has_rationale := MarketRationaleCopy.valid(raw)
	if not has_checks and not has_rationale:
		return
	lane.caption(items, "COMPLIANCE")
	for row in blockers:
		lane.row(items, {"id": "", "kind": "check", "row": row}, lane.row_h, 2.0)
	for row in warnings:
		lane.row(items, {"id": "", "kind": "check", "row": row}, lane.row_h, 2.0)
	if has_rationale:
		var rationale_open := bool(view.get("rationale_open", false))
		_toggle(items, lane, "deal:rationale",
			"HIDE SCOUTING BREAKDOWN" if rationale_open else "SCOUTING BREAKDOWN", touch)
		if rationale_open:
			var deal_fee := int((view.get("deal", {}) as Dictionary).get("fee", 0))
			_rationale_panel(items, lane, raw, deal_fee, str(view.get("to_name", "")))
	var details_open := bool(view.get("details", false))
	_toggle(items, lane, "deal:details", "HIDE DETAILS" if details_open else "DETAILS", touch)
	if details_open:
		for row in passes:
			lane.row(items, {"id": "", "kind": "check", "row": row}, lane.row_h, 2.0)
	var trail_open := bool(view.get("trail", false))
	_toggle(items, lane, "deal:trail",
		"HIDE PAPER TRAIL" if trail_open else "PAPER TRAIL", touch)
	if not trail_open:
		return
	var steps: Array = view.get("timeline", [])
	if steps.is_empty():
		lane.note(items, "No events recorded yet.")
	for step in steps:
		var row: Dictionary = step
		lane.row(items, {"id": "", "kind": "step", "row": row}, lane.row_h, 2.0)


func _rationale_panel(items: Array, lane: SheetLane, raw: String, fee: int = 0,
		club_name: String = "") -> void:
	var item := MarketRationalePanel.item(SheetLane.MARGIN, lane.y, lane.width(), raw, fee,
		club_name)
	if item.is_empty():
		return
	items.append(item)
	lane.skip((item["rect"] as Rect2).size.y + 4.0)


func _toggle(items: Array, lane: SheetLane, id: String, label: String, touch: bool) -> void:
	var h: float = UiChrome.tap_h(TOGGLE_H, touch)
	lane.row(items, {"id": id, "kind": "button", "label": label, "primary": false}, h, 4.0)


func _club_door(items: Array, rect: Rect2, club_id: String) -> void:
	if club_id == "":
		return
	items.append({"id": "club:" + club_id, "kind": "", "rect": rect})


func _window_line(view: Dictionary) -> String:
	var window: Dictionary = view.get("window", {})
	var line := "THE WINDOW IS CLOSED · OPENS %s" % str(window.get("opens_on", ""))
	if bool(view.get("free_agent", false)):
		return "A FREE AGENT MAY STILL SIGN"
	return line


static func can_show_strip(view: Dictionary) -> bool:
	var state := str(view.get("state", ""))
	if state == MarketDealRecords.SIGNED:
		return false
	if state == MarketDealRecords.CLEARANCE_PENDING:
		return true
	if not (state in [MarketDealRecords.PROPOSED, MarketDealRecords.NEGOTIATING,
			MarketDealRecords.AGREED, MarketDealRecords.FAILED,
			MarketDealRecords.WITHDRAWN, MarketDealRecords.BLOCKED]):
		return false
	var window: Dictionary = view.get("window", {}) as Dictionary
	return bool(window.get("open", false)) or bool(view.get("free_agent", false))


static func can_loan_back(view: Dictionary) -> bool:
	var deal: Dictionary = view.get("deal", {}) as Dictionary
	var kind := str(view.get("kind", deal.get("kind", "")))
	if kind == MarketDeals.LOAN:
		return false
	var from_id := str(view.get("from_id", deal.get("from_club_id", "")))
	return from_id != ""


static func strip_line(view: Dictionary) -> String:
	var notice := str(view.get("notice", ""))
	if notice != "":
		return notice
	var state := str(view.get("state", ""))
	var window_open := bool((view.get("window", {}) as Dictionary).get("open", false))
	if state in [MarketDealRecords.FAILED, MarketDealRecords.WITHDRAWN,
			MarketDealRecords.BLOCKED]:
		return "REWRITE TERMS TO RE-OPEN THIS DEAL"
	if state == MarketDealRecords.CLEARANCE_PENDING and not window_open:
		return "WINDOW SHUT · TERMS CANNOT CHANGE"
	if not can_loan_back(view):
		return "LOAN BACK NEEDS A PERMANENT SALE"
	return "STEP IN ON THIS DEAL"


static func verb_enabled(view: Dictionary, verb: String) -> bool:
	if not can_show_strip(view):
		return false
	for item in _verbs(view):
		var row: Dictionary = item
		if str(row.get("verb", "")) == verb:
			return not bool(row.get("disabled", false))
	return false


static func _verbs(view: Dictionary) -> Array:
	var state := str(view.get("state", ""))
	var window_open := bool((view.get("window", {}) as Dictionary).get("open", false))
	var back := can_loan_back(view)
	var force_on := false
	var back_on := false
	var block_on := false
	var rewrite_on := false
	if state in [MarketDealRecords.PROPOSED, MarketDealRecords.NEGOTIATING,
			MarketDealRecords.AGREED]:
		force_on = true
		back_on = back
		block_on = true
		rewrite_on = true
	elif state == MarketDealRecords.CLEARANCE_PENDING:
		force_on = true
		back_on = back
		block_on = true
		rewrite_on = window_open
	elif state in [MarketDealRecords.FAILED, MarketDealRecords.WITHDRAWN]:
		block_on = true
		rewrite_on = true
	elif state == MarketDealRecords.BLOCKED:
		rewrite_on = true
	return [
		{"verb": "force", "label": "FORCE THE DEAL", "primary": true,
			"disabled": not force_on},
		{"verb": "forceback", "label": "FORCE BUY + LOAN BACK", "disabled": not back_on},
		{"verb": "block", "label": "BLOCK THE DEAL", "disabled": not block_on},
		{"verb": "rewrite", "label": "REWRITE TERMS", "disabled": not rewrite_on},
	]


class ViewCopy:
	static func player(view: Dictionary) -> String:
		var given := str(view.get("player_name", ""))
		if given != "":
			return given
		var deal: Dictionary = view.get("deal", {})
		for pair in view.get("terms", []):
			var row: Array = pair
			if str(row[0]) == "PLAYER":
				return str(row[1])
		return LeagueMarketView.player_name(str(deal.get("player_id", "")))

	static func club(view: Dictionary, key: String) -> String:
		var given := str(view.get(key.to_lower() + "_name", ""))
		if given != "":
			return given
		for pair in view.get("terms", []):
			var row: Array = pair
			if str(row[0]) == key:
				return str(row[1])
		return ""

	static func club_id(view: Dictionary, key: String) -> String:
		var given := str(view.get(key.to_lower() + "_id", ""))
		if given != "":
			return given
		return ""


func _related_news(items: Array, lane: SheetLane, related: Array, row_h: float) -> void:
	for article in related:
		var item: Dictionary = article
		lane.row(items, {"id": "news:open:%d" % int(item.get("id", 0)), "kind": "step",
			"row": {"date": FixtureCalendar.day_label(str(item.get("date", ""))),
				"label": str(NewsCopy.compose(item).get("headline", ""))}}, row_h, 2.0)
