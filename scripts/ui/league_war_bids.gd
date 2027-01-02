class_name LeagueWarBids
extends RefCounted


const BUBBLE_MIN := 240.0
const BUBBLE_MAX := 460.0
const BUBBLE_H := 56.0
const BUBBLE_GAP := 4.0
const ROW_GAP := 2.0


static func top(items: Array, view: Dictionary, lane: float, lane_end: float, y: float,
		touch: bool, wide: bool) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var head_h: float = ChromeRhythm.pitch(18.0, UiTheme.bold(),
		UiTypography.size(&"caption"))
	items.append({"id": "", "kind": "caption", "label": _live_bids_line(total),
		"rect": Rect2(lane, y, lane_end - lane, head_h)})
	y += head_h + ChromeRhythm.CLEAR
	return _stack(items, bubbles, view, lane, lane_end, y, touch, wide, true)


static func rest(items: Array, view: Dictionary, lane: float, lane_end: float, y: float,
		touch: bool, wide: bool, gap_above: bool = false) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var more_open := bool(view.get("more", false))
	if not more_open and total <= bubbles.size():
		return y
	if gap_above:
		y += ChromeRhythm.CLEAR
	if more_open or total > bubbles.size():
		var door_w: float = minf(220.0, lane_end - lane)
		var label: String = "TOP %d ONLY" % bubbles.size() if more_open else "ALL %d BIDS" % total
		var door_h: float = UiChrome.tap_h(34.0, touch)
		var door_x: float = lane if wide else lane_end - door_w
		items.append({"id": "war:more", "kind": "button", "primary": false, "label": label,
			"rect": Rect2(door_x, y, door_w, door_h)})
		y += door_h + 6.0
	if not more_open:
		return y
	return _stack(items, view.get("rest", []), view, lane, lane_end, y, touch, wide, false)


static func pick_of(view: Dictionary) -> String:
	var picked := str(view.get("pick", ""))
	if picked == "":
		return ""
	for key in ["top", "rest"]:
		for item in view.get(key, []):
			var bid: Dictionary = item
			if str(bid.get("id", "")) == picked and bool(bid.get("live", true)):
				return picked
	return ""


static func _stack(items: Array, bids: Array, view: Dictionary, lane: float, lane_end: float,
		y: float, touch: bool, wide: bool, bubble: bool) -> float:
	var picked := pick_of(view)
	var can_act := bool(view.get("can_act", false))
	var open_id := str(view.get("rationale_open", ""))
	var ask := int(view.get("ask", 0))
	for item in bids:
		var bid: Dictionary = item
		var club_id := str(bid.get("buyer_id", ""))
		var compact := str(bid.get("rationale", ""))
		var raw := str(bid.get("rationale_raw", ""))
		var bid_id := str(bid.get("id", ""))
		var is_open := raw != "" and open_id == bid_id
		var toggle_wide := wide and raw != ""
		var toggle_label := "SCOUTING" if toggle_wide else ""
		var toggle_w := 0.0
		if toggle_wide:
			toggle_w = maxf(MarketCardSplit.toggle_width("SCOUTING"),
				MarketCardSplit.toggle_width("HIDE SCOUTING"))
		var wanted := -1.0
		if bubble and wide:
			wanted = lerpf(BUBBLE_MIN, BUBBLE_MAX,
				clampf(float(bid.get("weight", 0.0)), 0.0, 1.0))
		var base_h: float = MarketBoardLayout.card_height(BUBBLE_H, touch) if bubble \
			else UiChrome.tap_h(LeagueExtra.ROW_H, touch)
		var pair := MarketCardSplit.card_split(lane, lane_end, y, base_h, club_id, wanted,
			toggle_label, toggle_w)
		var card_w: float = (pair["card"] as Rect2).size.x
		var h: float = base_h
		var live := bool(bid.get("live", true))
		var lead := bool(bid.get("lead", false))
		var note_text := _bid_note(bid, lead, picked, ask)
		if bubble:
			var extra: float = MarketBoardLayout.card_extra(note_text, compact, card_w,
				can_act)
			h = MarketBoardLayout.card_height(BUBBLE_H, touch, extra)
		else:
			var room := maxf(card_w - ChromeRhythm.INSET_X * 2.0, 1.0)
			h = MarketBoardLayout.bid_row_height(LeagueExtra.ROW_H, touch, compact, room)
		pair = MarketCardSplit.card_split(lane, lane_end, y, h, club_id, wanted, toggle_label,
			toggle_w)
		var rect: Rect2 = pair["card"]
		var item_id := "war:pick:" + bid_id if live else ""
		if bubble:
			items.append({"id": item_id, "kind": "bubble", "row": bid,
				"name": str(bid.get("buyer_name", "")),
				"value": MarketCurrency.format(int(bid.get("fee", 0))),
				"note": note_text, "rationale": compact,
				"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
				"lead": lead, "live": live, "pickable": can_act,
				"selected": live and bid_id == picked, "rect": rect})
		else:
			items.append({"id": item_id, "kind": "bid", "row": bid, "rationale": compact,
				"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
				"lead": lead, "pickable": can_act,
				"selected": live and bid_id == picked, "rect": rect})
		if toggle_wide:
			items.append(MarketCardSplit.toggle_item(bid_id, is_open, true, pair["toggle"]))
		if bool(pair["button"]):
			items.append(MarketCardSplit.club_item(club_id, pair["club"]))
		var gap := BUBBLE_GAP if bubble else ROW_GAP
		y += h + gap
		if raw != "" and not wide:
			var toggle_rect := Rect2(lane, y, lane_end - lane, UiChrome.tap_h(44.0, touch))
			items.append(MarketCardSplit.toggle_item(bid_id, is_open, false, toggle_rect))
			y += toggle_rect.size.y + gap
		if is_open:
			var panel := MarketRationalePanel.item(lane, y, maxf(lane_end - lane, 1.0), raw,
				int(bid.get("fee", 0)), str(bid.get("buyer_name", "")))
			if not panel.is_empty():
				items.append(panel)
				y += (panel["rect"] as Rect2).size.y + ChromeRhythm.CLEAR
	return y


static func _live_bids_line(total: int) -> String:
	if total == 1:
		return "LIVE BIDS · 1 LIVE — SOLE BIDDER"
	return "LIVE BIDS · %d LIVE" % total


static func _bid_note(bid: Dictionary, lead: bool, picked: String, ask: int = 0) -> String:
	var given := str(bid.get("note", ""))
	if given != "":
		return given
	return MarketWarView.bid_note(bid, lead, picked, ask)
