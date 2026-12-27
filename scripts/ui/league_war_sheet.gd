class_name LeagueWarSheet
extends LeagueBoardSheet


const WIDE_AT := 1000.0
const SELLER_W := 380.0
const LANE_GAP := 18.0
const BUBBLE_MIN := 240.0
const BUBBLE_MAX := 460.0
const SELLER_H := 74.0
const BUBBLE_H := 56.0
const NAME_SHARE := 0.58
const ROUTE_H := 34.0
const METRICS_H := 26.0
const OPEN_DEAL_H := 44.0
const OUTCOME_PAD := 14.0


func _chrome_title(_view: Dictionary) -> String:
	return "TRANSFER NEGOTIATIONS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	if bool(view.get("empty", true)):
		lane.note(items, "That negotiation has closed.")
		return
	var player_id := str(view.get("player_id", ""))
	var title := lane.row(items, {"id": "player:" + player_id if player_id != "" else "",
		"kind": "title", "label": str(view.get("player_name", ""))}, 24.0, 4.0)
	name_lead(title, str(view.get("player_name", "")), player_id, 16)
	lane.note(items, _state_line(view), 18.0, 8.0)
	if _is_open(view):
		_open_body(items, vp, view, lane, touch)
	else:
		_outcome_body(items, view, lane, touch)
	lane.caption(items, "TIMELINE", 18.0)
	for step in view.get("timeline", []):
		var row: Dictionary = step
		lane.row(items, {"id": "", "kind": "step", "row": row}, row_h, 2.0)
	lane.skip(8.0)
	if not bool(view.get("can_act", false)):
		lane.note(items, _closed_line(view), 20.0, 6.0)
	if bool(view.get("can_act", false)):
		items.append_array(MarketMenu.items(vp, touch, _verbs(view), _menu_open(view)))


func _open_body(items: Array, vp: Vector2, view: Dictionary, lane: SheetLane,
		touch: bool) -> void:
	var wide := vp.x >= WIDE_AT
	var seller_h: float = MarketBoardChrome.card_height(SELLER_H, touch)
	var seller_id := str(view.get("seller_id", ""))
	var lane_x := 24.0
	var seller_w := lane.width()
	if wide:
		seller_w = minf(SELLER_W, lane.width())
		lane_x = 24.0 + seller_w + LANE_GAP
	var seller := lane.at(24.0, seller_w, seller_h)
	items.append({"id": "club:" + seller_id if seller_id != "" else "",
		"kind": "seller", "name": str(view.get("seller_name", "")),
		"flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"value": _ask(view), "note": "SELLER · ASK", "rect": seller})
	if wide:
		var top_end := _bid_lane(items, view, lane_x, vp.x - 24.0, seller.position.y, touch, true)
		lane.y = maxf(top_end, seller.end.y) + 12.0
	else:
		lane.skip(seller_h + 10.0)
		var top_end := _bid_lane(items, view, 24.0, vp.x - 24.0, lane.y, touch, false)
		lane.y = top_end + 12.0
	if bool(view.get("can_act", false)):
		lane.note(items, "TAP A BID TO SELECT · USE ··· TO FORCE OR BLOCK", 18.0, 6.0)


func _outcome_body(items: Array, view: Dictionary, lane: SheetLane, touch: bool) -> void:
	var sold := str(view.get("outcome_kind", "")) == "sold"
	var route_h: float = UiChrome.tap_h(ROUTE_H, touch)
	var deal_h: float = UiChrome.tap_h(OPEN_DEAL_H, touch)
	var card_h := 12.0 + route_h + 2.0 + METRICS_H + OUTCOME_PAD
	if sold:
		card_h += 8.0 + deal_h
	var rect := lane.rect(card_h)
	var route := Rect2(rect.position.x + OUTCOME_PAD, rect.position.y + 12.0,
		rect.size.x - OUTCOME_PAD * 2.0, route_h)
	var metrics := Rect2(rect.position.x + OUTCOME_PAD, route.end.y + 2.0,
		rect.size.x - OUTCOME_PAD * 2.0, METRICS_H)
	var deal_rect := Rect2(metrics.position.x, metrics.end.y + 8.0, metrics.size.x, deal_h)
	var ask := int(view.get("ask", 0))
	var fee := int(view.get("fee", 0))
	var parts := PackedStringArray()
	if ask > 0:
		parts.append("ASK %s" % MarketCurrency.format(ask))
	parts.append("FEE %s" % MarketCurrency.format(fee))
	var deal_id := str(view.get("deal_id", ""))
	var open_deal := sold and bool(view.get("can_open_deal", deal_id != ""))
	items.append({"id": "", "kind": "outcome", "sold": sold,
		"seller_name": str(view.get("seller_name", "")),
		"seller_flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"buyer_name": str(view.get("winner_name", "")),
		"buyer_flag": EntityLabel.flag(str(view.get("winner_country", ""))),
		"metrics": "   ".join(parts), "delta": str(view.get("ask_delta", "")),
		"body": str(view.get("outcome_note", "")),
		"route_rect": route, "metrics_rect": metrics, "rect": rect})
	if sold:
		_club_door(items, Rect2(route.position, Vector2(route.size.x * 0.5 - 8.0,
			route.size.y)), str(view.get("seller_id", "")))
		_club_door(items, Rect2(route.position.x + route.size.x * 0.5,
			route.position.y, route.size.x * 0.5, route.size.y),
			str(view.get("winner_id", "")))
		items.append({"id": "deal:" + deal_id if open_deal else "",
			"kind": "button", "primary": true, "label": "OPEN DEAL",
			"disabled": not open_deal, "rect": deal_rect})
	lane.skip(card_h + 12.0)


func _bid_lane(items: Array, view: Dictionary, lane: float, lane_end: float,
		y: float, touch: bool, wide: bool) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var more_open := bool(view.get("more", false))
	var picked := str(view.get("pick", ""))
	var ask := int(view.get("ask", 0))
	var head_w := lane_end - lane
	var head_h: float = ChromeRhythm.pitch(18.0, UiTheme.bold(), 10)
	items.append({"id": "", "kind": "caption", "label": _live_bids_line(total),
		"rect": Rect2(lane, y, head_w, head_h)})
	y += head_h + ChromeRhythm.CLEAR
	for i in range(bubbles.size()):
		var bid: Dictionary = bubbles[i]
		var h: float = MarketBoardChrome.card_height(BUBBLE_H, touch)
		var w: float = lane_end - lane
		if wide:
			w = lerpf(BUBBLE_MIN, BUBBLE_MAX, clampf(float(bid.get("weight", 0.0)), 0.0, 1.0))
			w = minf(w, lane_end - lane)
		var rect := Rect2(lane, y, w, h)
		var lead := bool(bid.get("lead", false))
		items.append({"id": "war:pick:" + str(bid.get("id", "")), "kind": "bubble", "row": bid,
			"name": str(bid.get("buyer_name", "")),
			"value": MarketCurrency.format(int(bid.get("fee", 0))),
			"note": _bid_note(bid, lead, picked, ask),
			"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
			"lead": lead, "live": bool(bid.get("live", true)),
			"selected": str(bid.get("id", "")) == picked, "rect": rect})
		_club_door(items, rect, str(bid.get("buyer_id", "")))
		y += h
		if i < bubbles.size() - 1:
			y += 4.0
	if more_open or total > bubbles.size():
		if not bubbles.is_empty():
			y += 4.0
		var door_w: float = minf(220.0, lane_end - lane)
		var label := "TOP %d ONLY" % bubbles.size() if more_open else "ALL %d BIDS" % total
		var door_h: float = UiChrome.tap_h(34.0, touch)
		var door_x: float = lane if wide else lane_end - door_w
		items.append({"id": "war:more", "kind": "button", "primary": false, "label": label,
			"rect": Rect2(door_x, y, door_w, door_h)})
		y += door_h
	if more_open:
		var rest: Array = view.get("rest", [])
		if not rest.is_empty():
			y += 6.0
		for i in range(rest.size()):
			var bid: Dictionary = rest[i]
			var rect := Rect2(lane, y, lane_end - lane, UiChrome.tap_h(LeagueExtra.ROW_H, touch))
			items.append({"id": "war:pick:" + str(bid.get("id", "")), "kind": "bid", "row": bid,
				"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
				"lead": bool(bid.get("lead", false)),
				"selected": str(bid.get("id", "")) == picked, "rect": rect})
			_club_door(items, rect, str(bid.get("buyer_id", "")))
			y += rect.size.y
			if i < rest.size() - 1:
				y += 2.0
	return y


func _club_door(items: Array, rect: Rect2, club_id: String) -> void:
	if club_id == "":
		return
	items.append({"id": "club:" + club_id, "kind": "",
		"rect": Rect2(rect.position.x, rect.position.y, rect.size.x * NAME_SHARE, rect.size.y)})


func _verbs(view: Dictionary) -> Array:
	var act := bool(view.get("can_act", false))
	var picked := str(view.get("pick", "")) != ""
	return [
		{"verb": "forcewar", "label": "FORCE WINNER", "disabled": not act or not picked},
		{"verb": "blockwar", "label": "BLOCK WINDOW", "disabled": not act},
	]


func _menu_open(view: Dictionary) -> bool:
	return str(view.get("menu", "")) == "forcewar"


func _ask(view: Dictionary) -> String:
	var ask := int(view.get("ask", 0))
	return MarketCurrency.format(ask) if ask > 0 else "NO ASK"


func _live_bids_line(total: int) -> String:
	if total == 1:
		return "LIVE BIDS · 1 LIVE — SOLE BIDDER"
	return "LIVE BIDS · %d LIVE" % total


func _is_open(view: Dictionary) -> bool:
	var layout := str(view.get("layout", ""))
	if layout == "open" or layout == "outcome":
		return layout == "open"
	return str(view.get("state", "")) == MarketWars.OPEN


func _state_line(view: Dictionary) -> String:
	var given := str(view.get("status_line", ""))
	if given != "":
		return given
	var state := str(view.get("state", "")).to_upper()
	var closed_at := str(view.get("settle_date", view.get("closes_on", "")))
	if state == "":
		state = "CLOSED"
	if closed_at == "":
		return state
	return "%s · %s" % [state, closed_at]


func _closed_line(view: Dictionary) -> String:
	return "THIS NEGOTIATION IS CLOSED · OPENED %s" % str(view.get("opens_on", ""))


func _bid_note(bid: Dictionary, lead: bool, picked: String, ask: int = 0) -> String:
	var given := str(bid.get("note", ""))
	if given != "":
		return given
	return MarketWarView.bid_note(bid, lead, picked, ask)
