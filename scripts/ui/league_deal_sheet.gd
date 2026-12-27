class_name LeagueDealSheet
extends LeagueBoardSheet


const WIDE_AT := 1000.0
const GAP_X := 14.0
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
	_verdict(items, lane, view)
	if str(view.get("loan_back_text", "")) != "":
		lane.note(items, str(view["loan_back_text"]), 22.0, 4.0)
	_briefing(items, lane, view)
	_route_package(items, lane, view, vp, touch)
	if can_show_strip(view):
		var bottom: float = MarketMenu.place(items, SheetLane.MARGIN, lane.y, lane.width(),
			touch, _verbs(view), 4)
		lane.y = bottom + ChromeRhythm.CLEAR
	_compliance(items, lane, view, touch)
	var state := str(view.get("state", ""))
	var window_open := bool((view.get("window", {}) as Dictionary).get("open", false))
	var escape_free := bool(view.get("free_agent", false))
	var terminal := state == MarketDealRecords.BLOCKED or state == MarketDealRecords.FAILED
	if not bool(view.get("can_act", false)) and state != MarketDealRecords.SIGNED \
			and (not window_open or (escape_free and not terminal)):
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


func _route_package(items: Array, lane: SheetLane, view: Dictionary, vp: Vector2,
		touch: bool) -> void:
	var wide := vp.x >= WIDE_AT
	var w := lane.width()
	var card_h: float = MarketBoardChrome.deal_card_height(touch)
	if wide:
		w = (lane.width() - GAP_X) * 0.5
		var left := SheetLane.MARGIN
		var right := left + w + GAP_X
		items.append({"id": "", "kind": "caption", "label": "ROUTE",
			"rect": Rect2(left, lane.y, w, 16.0)})
		items.append({"id": "", "kind": "caption", "label": "PACKAGE",
			"rect": Rect2(right, lane.y, w, 16.0)})
		lane.skip(20.0)
		_route_card(items, Rect2(left, lane.y, w, card_h), view, touch)
		_package_card(items, Rect2(right, lane.y, w, card_h), view)
		lane.skip(card_h + ChromeRhythm.CLEAR)
		return
	items.append({"id": "", "kind": "caption", "label": "ROUTE",
		"rect": Rect2(SheetLane.MARGIN, lane.y, w, 16.0)})
	lane.skip(20.0)
	_route_card(items, Rect2(SheetLane.MARGIN, lane.y, w, card_h), view, touch)
	lane.skip(card_h + ChromeRhythm.CLEAR)
	items.append({"id": "", "kind": "caption", "label": "PACKAGE",
		"rect": Rect2(SheetLane.MARGIN, lane.y, w, 16.0)})
	lane.skip(20.0)
	_package_card(items, Rect2(SheetLane.MARGIN, lane.y, w, card_h), view)
	lane.skip(card_h + ChromeRhythm.CLEAR)


func _route_card(items: Array, card: Rect2, view: Dictionary, touch: bool) -> void:
	var route_h: float = MarketBoardChrome.outcome_route_h(touch)
	var pad: float = MarketBoardChrome.PAD_X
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
	if blockers.is_empty() and warnings.is_empty() and passes.is_empty():
		return
	lane.caption(items, "COMPLIANCE")
	for row in blockers:
		lane.row(items, {"id": "", "kind": "check", "row": row}, lane.row_h, 2.0)
	for row in warnings:
		lane.row(items, {"id": "", "kind": "check", "row": row}, lane.row_h, 2.0)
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
	if not bool(view.get("can_act", false)):
		return false
	var state := str(view.get("state", ""))
	return state != MarketDealRecords.SIGNED and state != MarketDealRecords.BLOCKED \
		and state != MarketDealRecords.FAILED


func _verbs(_view: Dictionary) -> Array:
	return [
		{"verb": "force", "label": "FORCE THE DEAL", "primary": true},
		{"verb": "forceback", "label": "FORCE BUY + LOAN BACK"},
		{"verb": "block", "label": "BLOCK THE DEAL"},
		{"verb": "rewrite", "label": "REWRITE TERMS"},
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
