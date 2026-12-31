class_name LeagueWarSheet
extends LeagueBoardSheet


const SELLER_W := 380.0
const BUBBLE_MIN := 240.0
const BUBBLE_MAX := 460.0
const SELLER_H := 74.0
const BUBBLE_H := 56.0
const NAME_SHARE := 0.58
const OPEN_DEAL_H := 44.0


func _chrome_title(_view: Dictionary) -> String:
	return "TRANSFER NEGOTIATIONS"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	if bool(view.get("empty", true)):
		lane.note(items, "That negotiation has closed.")
		return
	var player_id := str(view.get("player_id", ""))
	var title_h := SheetLane.line_h(24.0, 4.0, UiTheme.bold(), SheetLane.TITLE_SIZE)
	var title := lane.row(items, {"id": "player:" + player_id if player_id != "" else "",
		"kind": "title", "label": str(view.get("player_name", ""))}, title_h, 4.0)
	name_lead(title, str(view.get("player_name", "")), player_id, 16)
	var subtitle := str(view.get("player_subtitle", ""))
	if subtitle != "":
		lane.note(items, subtitle, 18.0, 4.0)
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


func _open_body(items: Array, vp: Vector2, view: Dictionary, lane: SheetLane,
		touch: bool) -> void:
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	var wide := int(split["cols"]) >= 2
	var seller_h: float = MarketBoardLayout.card_height(SELLER_H, touch)
	var seller_id := str(view.get("seller_id", ""))
	var lane_x := 24.0
	var seller_w := lane.width()
	if wide:
		seller_w = minf(SELLER_W, float(split["cell_w"]))
		lane_x = 24.0 + seller_w + float(split["gutter"])
	var seller := lane.at(24.0, seller_w, seller_h)
	items.append({"id": "club:" + seller_id if seller_id != "" else "",
		"kind": "seller", "name": str(view.get("seller_name", "")),
		"flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"value": _ask(view), "note": "SELLER · ASK", "rect": seller})
	if seller_id != "":
		names.add(InterestNames.lead(seller, UiTheme.bold(), str(view.get("seller_name", "")),
			13), seller_id)
	var lane_end := vp.x - 24.0
	var bid_y: float = seller.position.y if wide else seller.end.y + 10.0
	if not wide:
		lane.y = bid_y
	var top_end := _bid_top(items, view, lane_x, lane_end, bid_y, touch, wide)
	var act := bool(view.get("can_act", false))
	var strip_bottom := top_end
	if act:
		var strip_x: float = lane_x if wide else SheetLane.MARGIN
		var strip_w: float = lane_end - strip_x
		var strip_y := top_end + ChromeRhythm.CLEAR
		strip_y = MarketMenu.line(items, _strip_text(view, strip_w), strip_x, strip_y,
			strip_w)
		strip_bottom = MarketMenu.place(items, strip_x, strip_y, strip_w, touch,
			_verbs(view), 2)
	var bid_end := _bid_more(items, view, lane_x, lane_end, strip_bottom, touch, wide, act)
	lane.y = maxf(maxf(bid_end, top_end), seller.end.y) + 12.0


func _outcome_body(items: Array, view: Dictionary, lane: SheetLane, touch: bool) -> void:
	var sold := str(view.get("outcome_kind", "")) == "sold"
	var route_h: float = MarketBoardLayout.outcome_route_h(touch)
	var deal_h: float = UiChrome.tap_h(OPEN_DEAL_H, touch)
	var pad: float = MarketBoardLayout.PAD_X
	var compact := str(view.get("outcome_rationale", ""))
	var raw := str(view.get("outcome_rationale_raw", ""))
	var room := lane.width() - pad * 2.0
	var band: float = MarketBoardLayout.outcome_rationale_band(compact, room) if sold else 0.0
	var card_h: float = MarketBoardLayout.outcome_height(sold, touch, deal_h, band)
	var rect := lane.rect(card_h)
	var route := Rect2(rect.position.x + pad, rect.position.y + 12.0,
		rect.size.x - pad * 2.0, route_h)
	var metrics := Rect2(rect.position.x + pad, route.end.y + 2.0,
		rect.size.x - pad * 2.0, MarketBoardLayout.outcome_metrics_h(touch))
	var rationale_rect := Rect2(metrics.position.x, metrics.end.y + 2.0, metrics.size.x,
		maxf(band - 2.0, 0.0))
	var deal_rect := Rect2(metrics.position.x, metrics.end.y + 8.0 + band, metrics.size.x, deal_h)
	var ask := int(view.get("ask", 0))
	var fee := int(view.get("fee", 0))
	var parts := PackedStringArray()
	if ask > 0:
		parts.append("ASK %s" % MarketCurrency.format(ask))
	parts.append("FEE %s" % MarketCurrency.format(fee))
	var deal_id := str(view.get("deal_id", ""))
	var open_deal: bool = sold and bool(view.get("can_open_deal", deal_id != ""))
	items.append({"id": "", "kind": "outcome", "sold": sold,
		"seller_name": str(view.get("seller_name", "")),
		"seller_flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"buyer_name": str(view.get("winner_name", "")),
		"buyer_flag": EntityLabel.flag(str(view.get("winner_country", ""))),
		"metrics": "   ".join(parts), "delta": str(view.get("ask_delta", "")),
		"body": str(view.get("outcome_note", "")),
		"rationale": compact if sold else "", "rationale_rect": rationale_rect,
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
	if not sold or raw == "":
		return
	var open_winner := str(view.get("rationale_open", "")) == "winner"
	var toggle_h: float = UiChrome.tap_h(44.0, touch)
	var toggle_rect := Rect2(rect.position.x, rect.end.y + 4.0, rect.size.x, toggle_h)
	items.append({"id": "war:rationale:winner", "kind": "button", "primary": false,
		"label": "HIDE BUYER SCOUTING" if open_winner else "BUYER SCOUTING BREAKDOWN",
		"rect": toggle_rect})
	lane.y = toggle_rect.end.y + 4.0
	if open_winner:
		lane.y = _rationale_panel(items, rect.position.x, rect.end.x, lane.y, raw, fee)


func _rationale_panel(items: Array, x: float, end_x: float, y: float, raw: String,
		fee: int) -> float:
	var width := maxf(end_x - x, 1.0)
	var item := {"id": "", "kind": "rationale", "raw": raw, "current_fee": fee,
		"rect": Rect2(x, y, width, 1.0)}
	var height := MarketRationalePanel.height_for(item, width)
	if height <= 0.0:
		return y
	item["rect"] = Rect2(x, y, width, height)
	items.append(item)
	return y + height + ChromeRhythm.CLEAR


func _bid_top(items: Array, view: Dictionary, lane: float, lane_end: float,
		y: float, touch: bool, wide: bool) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var picked := _pick_of(view)
	var can_act := bool(view.get("can_act", false))
	var ask := int(view.get("ask", 0))
	var open_id := str(view.get("rationale_open", ""))
	var head_w := lane_end - lane
	var head_h: float = ChromeRhythm.pitch(18.0, UiTheme.bold(), 10)
	items.append({"id": "", "kind": "caption", "label": _live_bids_line(total),
		"rect": Rect2(lane, y, head_w, head_h)})
	y += head_h + ChromeRhythm.CLEAR
	for item in bubbles:
		var bid: Dictionary = item
		var club_id := str(bid.get("buyer_id", ""))
		var compact := str(bid.get("rationale", ""))
		var raw := str(bid.get("rationale_raw", ""))
		var bid_id := str(bid.get("id", ""))
		var is_open := raw != "" and open_id == bid_id
		var toggle_wide := wide and raw != ""
		var toggle_label := "SCOUTING" if toggle_wide else ""
		var toggle_w: float = MarketCardSplit.toggle_width("SCOUTING") if toggle_wide else 0.0
		var wanted: float = lerpf(BUBBLE_MIN, BUBBLE_MAX,
			clampf(float(bid.get("weight", 0.0)), 0.0, 1.0)) if wide else -1.0
		var pair := MarketCardSplit.card_split(lane, lane_end, y,
			MarketBoardLayout.card_height(BUBBLE_H, touch), club_id, wanted, toggle_label,
			toggle_w)
		var extra: float = MarketBoardLayout.card_extra(compact, (pair["card"] as Rect2).size.x,
			can_act)
		var h: float = MarketBoardLayout.card_height(BUBBLE_H, touch, extra)
		pair = MarketCardSplit.card_split(lane, lane_end, y, h, club_id, wanted, toggle_label,
			toggle_w)
		var rect: Rect2 = pair["card"]
		var live := bool(bid.get("live", true))
		var lead := bool(bid.get("lead", false))
		items.append({"id": "war:pick:" + bid_id if live else "",
			"kind": "bubble", "row": bid,
			"name": str(bid.get("buyer_name", "")),
			"value": MarketCurrency.format(int(bid.get("fee", 0))),
			"note": _bid_note(bid, lead, picked, ask),
			"rationale": compact,
			"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
			"lead": lead, "live": live, "pickable": can_act,
			"selected": live and bid_id == picked, "rect": rect})
		if toggle_wide:
			items.append(MarketCardSplit.toggle_item(bid_id, is_open, true, pair["toggle"]))
		if bool(pair["button"]):
			items.append(MarketCardSplit.club_item(club_id, pair["club"]))
		y += h + 4.0
		if raw != "" and not wide:
			var toggle_rect := Rect2(lane, y, lane_end - lane, UiChrome.tap_h(44.0, touch))
			items.append(MarketCardSplit.toggle_item(bid_id, is_open, false, toggle_rect))
			y += toggle_rect.size.y + 4.0
		if is_open:
			y = _rationale_panel(items, lane, lane_end, y, raw, int(bid.get("fee", 0)))
	return y


func _bid_more(items: Array, view: Dictionary, lane: float, lane_end: float,
		y: float, touch: bool, wide: bool, gap_above: bool = false) -> float:
	var bubbles: Array = view.get("top", [])
	var total := int(view.get("total", bubbles.size()))
	var more_open := bool(view.get("more", false))
	var picked := _pick_of(view)
	var can_act := bool(view.get("can_act", false))
	var open_id := str(view.get("rationale_open", ""))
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
	if more_open:
		for item in view.get("rest", []):
			var bid: Dictionary = item
			var club_id := str(bid.get("buyer_id", ""))
			var compact := str(bid.get("rationale", ""))
			var raw := str(bid.get("rationale_raw", ""))
			var bid_id := str(bid.get("id", ""))
			var is_open := raw != "" and open_id == bid_id
			var toggle_wide := wide and raw != ""
			var toggle_label := "SCOUTING" if toggle_wide else ""
			var toggle_w: float = MarketCardSplit.toggle_width("SCOUTING") if toggle_wide else 0.0
			var pair := MarketCardSplit.card_split(lane, lane_end, y,
				UiChrome.tap_h(LeagueExtra.ROW_H, touch), club_id, -1.0, toggle_label, toggle_w)
			var room := maxf((pair["card"] as Rect2).size.x - ChromeRhythm.INSET_X * 2.0, 1.0)
			var row_h: float = MarketBoardLayout.bid_row_height(LeagueExtra.ROW_H, touch,
				compact, room)
			pair = MarketCardSplit.card_split(lane, lane_end, y, row_h, club_id, -1.0,
				toggle_label, toggle_w)
			var rect: Rect2 = pair["card"]
			var live := bool(bid.get("live", true))
			items.append({"id": "war:pick:" + bid_id if live else "",
				"kind": "bid", "row": bid, "rationale": compact,
				"flag": EntityLabel.flag(str(bid.get("buyer_country", ""))),
				"lead": bool(bid.get("lead", false)), "pickable": can_act,
				"selected": live and bid_id == picked, "rect": rect})
			if toggle_wide:
				items.append(MarketCardSplit.toggle_item(bid_id, is_open, true, pair["toggle"]))
			if bool(pair["button"]):
				items.append(MarketCardSplit.club_item(club_id, pair["club"]))
			y += rect.size.y + 2.0
			if raw != "" and not wide:
				var toggle_rect := Rect2(lane, y, lane_end - lane, UiChrome.tap_h(44.0, touch))
				items.append(MarketCardSplit.toggle_item(bid_id, is_open, false, toggle_rect))
				y += toggle_rect.size.y + 2.0
			if is_open:
				y = _rationale_panel(items, lane, lane_end, y, raw, int(bid.get("fee", 0)))
	return y


func _strip_text(view: Dictionary, width: float) -> String:
	var notice := str(view.get("notice", ""))
	if notice != "":
		return notice
	var picked := _pick_of(view)
	if picked != "":
		var bid := _bid_of(view, picked)
		var fee := MarketCurrency.format(int(bid.get("fee", 0)))
		var prefix := "SELECTED · "
		var suffix := " · " + fee
		var room := maxf(width - MarketMenu.line_width(prefix)
			- MarketMenu.line_width(suffix), 0.0)
		var club := MarketMenu.fit(str(bid.get("buyer_name", "")).to_upper(), room)
		return prefix + club + suffix
	if _has_live_bid(view):
		return "SELECT A LIVE BID TO FORCE A WINNER"
	return "NO LIVE BIDS TO FORCE"


static func _bid_of(view: Dictionary, bid_id: String) -> Dictionary:
	for key in ["top", "rest", "bids"]:
		for item in view.get(key, []):
			var row: Dictionary = item
			if str(row.get("id", "")) == bid_id:
				return row
	return {}


static func _has_live_bid(view: Dictionary) -> bool:
	for key in ["top", "rest", "bids"]:
		for item in view.get(key, []):
			if bool((item as Dictionary).get("live", false)):
				return true
	return int(view.get("total", 0)) > 0


func _club_door(items: Array, rect: Rect2, club_id: String) -> void:
	if club_id == "":
		return
	items.append({"id": "club:" + club_id, "kind": "",
		"rect": Rect2(rect.position.x, rect.position.y, rect.size.x * NAME_SHARE, rect.size.y)})


static func _pick_of(view: Dictionary) -> String:
	var picked := str(view.get("pick", ""))
	if picked == "":
		return ""
	for key in ["top", "rest"]:
		for item in view.get(key, []):
			var bid: Dictionary = item
			if str(bid.get("id", "")) == picked and bool(bid.get("live", true)):
				return picked
	return ""


func _verbs(view: Dictionary) -> Array:
	var act := bool(view.get("can_act", false))
	var picked := _pick_of(view) != ""
	return [
		{"verb": "forcewar", "label": "FORCE WINNER", "primary": true,
			"disabled": not act or not picked},
		{"verb": "blockwar", "label": "BLOCK WINDOW", "disabled": not act},
	]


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
