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


func _chrome_title(_view: Dictionary) -> String:
	return "TRANSFER NEGOTIATIONS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var y := start
	var room := vp.x - 48.0
	if bool(view.get("empty", true)):
		items.append({"id": "", "kind": "note", "label": "That negotiation has closed.",
			"rect": Rect2(24.0, y, room, 22.0)})
		return
	var player_id := str(view.get("player_id", ""))
	items.append({"id": "player:" + player_id if player_id != "" else "", "kind": "title",
		"label": str(view.get("player_name", "")), "rect": Rect2(24.0, y, room, 24.0)})
	y += 28.0
	items.append({"id": "", "kind": "note", "label": _state_line(view),
		"rect": Rect2(24.0, y, room, 18.0)})
	y += 26.0
	var wide := vp.x >= WIDE_AT
	var seller_h: float = UiChrome.tap_h(SELLER_H, touch)
	var seller_id := str(view.get("seller_id", ""))
	var lane := 24.0
	var seller_w := room
	if wide:
		seller_w = SELLER_W
		lane = 24.0 + SELLER_W + LANE_GAP
	items.append({"id": "club:" + seller_id if seller_id != "" else "", "kind": "seller",
		"name": str(view.get("seller_name", "")),
		"flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"value": _ask(view), "note": "SELLING · ASKING PRICE",
		"rect": Rect2(24.0, y, seller_w, seller_h)})
	if wide:
		var lane_end := vp.x - 24.0
		var top_end := _bid_lane(items, vp, view, lane, lane_end, y, touch, true)
		y = maxf(top_end, y + seller_h) + 12.0
	else:
		y += seller_h + 10.0
		y = _bid_lane(items, vp, view, 24.0, vp.x - 24.0, y, touch, false) + 12.0
	if bool(view.get("can_act", false)):
		items.append({"id": "", "kind": "note",
			"label": "TAP A BID TO SELECT · USE ··· TO FORCE OR BLOCK",
			"rect": Rect2(24.0, y, room, 18.0)})
		y += 24.0
	items.append({"id": "", "kind": "caption", "label": "TIMELINE",
		"rect": Rect2(24.0, y, room, 18.0)})
	y += 22.0
	for step in view.get("timeline", []):
		var row: Dictionary = step
		items.append({"id": "", "kind": "step", "row": row,
			"rect": Rect2(24.0, y, room, row_h)})
		y += row_h + 2.0
	y += 8.0
	if not bool(view.get("can_act", false)):
		items.append({"id": "", "kind": "note", "label": _closed_line(view),
			"rect": Rect2(24.0, y, room, 20.0)})
		y += 26.0
	items.append_array(MarketMenu.items(vp, touch, _verbs(view), _menu_open(view)))


func _bid_lane(items: Array, vp: Vector2, view: Dictionary, lane: float, lane_end: float,
		y: float, touch: bool, wide: bool) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var more_open := bool(view.get("more", false))
	var picked := str(view.get("pick", ""))
	var head_w := lane_end - lane
	items.append({"id": "", "kind": "caption", "label": "BIDS",
		"rect": Rect2(lane, y, head_w * 0.5, 18.0)})
	items.append({"id": "", "kind": "caption", "label": "%d LIVE" % total,
		"rect": Rect2(lane + head_w * 0.5, y, head_w * 0.5, 18.0)})
	y += 22.0
	for item in bubbles:
		var bid: Dictionary = item
		var h: float = UiChrome.tap_h(BUBBLE_H, touch)
		var w: float = lane_end - lane
		if wide:
			w = lerpf(BUBBLE_MIN, BUBBLE_MAX, clampf(float(bid.get("weight", 0.0)), 0.0, 1.0))
			w = minf(w, lane_end - lane)
		var rect := Rect2(lane_end - w, y, w, h)
		var lead := bool(bid.get("lead", false))
		items.append({"id": "war:pick:" + str(bid.get("id", "")), "kind": "bubble", "row": bid,
			"name": str(bid.get("buyer_name", "")),
			"value": MarketCurrency.format(int(bid.get("fee", 0))),
			"note": _bid_note(bid, lead, picked),
			"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
			"lead": lead, "live": bool(bid.get("live", true)),
			"selected": str(bid.get("id", "")) == picked, "rect": rect})
		_club_door(items, rect, str(bid.get("buyer_id", "")))
		y += h + 4.0
	if more_open or total > bubbles.size():
		var door_w: float = minf(220.0, lane_end - lane)
		var label := "TOP %d ONLY" % bubbles.size() if more_open else "ALL %d BIDS" % total
		var door_h: float = UiChrome.tap_h(34.0, touch)
		items.append({"id": "war:more", "kind": "button", "primary": false, "label": label,
			"rect": Rect2(lane_end - door_w, y, door_w, door_h)})
		y += door_h + 6.0
	if more_open:
		for item in view.get("rest", []):
			var bid: Dictionary = item
			var rect := Rect2(lane, y, lane_end - lane, UiChrome.tap_h(LeagueExtra.ROW_H, touch))
			items.append({"id": "war:pick:" + str(bid.get("id", "")), "kind": "bid", "row": bid,
				"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
				"lead": bool(bid.get("lead", false)),
				"selected": str(bid.get("id", "")) == picked, "rect": rect})
			_club_door(items, rect, str(bid.get("buyer_id", "")))
			y += rect.size.y + 2.0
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


func _state_line(view: Dictionary) -> String:
	var state := str(view.get("state", "")).to_upper()
	if state == "":
		state = "CLOSED"
	return "%s · CLOSES %s" % [state, str(view.get("closes_on", ""))]


func _closed_line(view: Dictionary) -> String:
	return "THIS NEGOTIATION IS CLOSED · OPENED %s" % str(view.get("opens_on", ""))


func _bid_note(bid: Dictionary, lead: bool, picked: String) -> String:
	var parts := PackedStringArray()
	if lead:
		parts.append("HIGHEST")
	if str(bid.get("id", "")) == picked:
		parts.append("SELECTED")
	parts.append("SELLER %d" % int(round(float(bid.get("score", 0.0)) * 100.0)))
	if not bool(bid.get("live", true)):
		parts.append(str(bid.get("state", "")).to_upper())
	return " · ".join(parts)
