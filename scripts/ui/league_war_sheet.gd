class_name LeagueWarSheet
extends LeagueBoardSheet


const SELLER_W := 380.0
const BUBBLE_H := LeagueWarBids.BUBBLE_H
const SELLER_H := 74.0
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
	if view.has("news"):
		lane.caption(items, "RELATED NEWS", 18.0)
		var related: Array = view.get("news", []) as Array
		if related.is_empty():
			lane.note(items, "NO NEWS COVERAGE YET", 22.0, 6.0)
		else:
			_related_news(items, lane, related, row_h)
			lane.skip(8.0)

	if not bool(view.get("can_act", false)):
		lane.note(items, _closed_line(view), 20.0, 6.0)


func _open_body(items: Array, vp: Vector2, view: Dictionary, lane: SheetLane,
		touch: bool) -> void:
	var split := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, 2, ResponsiveGrid.GUTTER)
	var wide := int(split["cols"]) >= 2
	var seller_id := str(view.get("seller_id", ""))
	var lane_x := 24.0
	var seller_w := lane.width()
	if wide:
		seller_w = minf(SELLER_W, float(split["cell_w"]))
		lane_x = 24.0 + seller_w + float(split["gutter"])
	var seller_reasons := str(view.get("seller_reasons", ""))
	var seller_extra: float = MarketBoardLayout.card_extra("SELLER · ASK", seller_reasons,
		seller_w, false)
	var seller_h: float = MarketBoardLayout.card_height(SELLER_H, touch, seller_extra)
	var seller := lane.at(24.0, seller_w, seller_h)
	items.append({"id": "club:" + seller_id if seller_id != "" else "",
		"kind": "seller", "name": str(view.get("seller_name", "")),
		"flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"value": _ask(view), "note": "SELLER · ASK", "rationale": seller_reasons,
		"rect": seller})
	if seller_id != "":
		names.add(InterestNames.lead(seller, UiTheme.bold(), str(view.get("seller_name", "")),
			13), seller_id)
	var lane_end := vp.x - 24.0
	var bid_y: float = seller.position.y if wide else seller.end.y + 10.0
	if not wide:
		lane.y = bid_y
	var top_end := LeagueWarBids.top(items, view, lane_x, lane_end, bid_y, touch, wide)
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
	var bid_end := LeagueWarBids.rest(items, view, lane_x, lane_end, strip_bottom, touch, wide,
		act)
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
		parts.append("Asking price %s" % MarketCurrency.format(ask))
	parts.append("Fee %s" % MarketCurrency.format(fee))
	var deal_id := str(view.get("deal_id", ""))
	var open_deal: bool = sold and bool(view.get("can_open_deal", deal_id != ""))
	items.append({"id": "", "kind": "outcome", "sold": sold,
		"seller_name": str(view.get("seller_name", "")),
		"seller_flag": EntityLabel.flag(str(view.get("seller_country", ""))),
		"buyer_name": str(view.get("winner_name", "")),
		"buyer_flag": EntityLabel.flag(str(view.get("winner_country", ""))),
		"metrics": " · ".join(parts), "delta": str(view.get("ask_delta", "")),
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
		lane.y = _rationale_panel(items, rect.position.x, rect.end.x, lane.y, raw, fee,
			str(view.get("winner_name", "")))


func _rationale_panel(items: Array, x: float, end_x: float, y: float, raw: String,
		fee: int, club_name: String = "") -> float:
	var panel := MarketRationalePanel.item(x, y, maxf(end_x - x, 1.0), raw, fee, club_name)
	if panel.is_empty():
		return y
	items.append(panel)
	return (panel["rect"] as Rect2).end.y + ChromeRhythm.CLEAR


func _strip_text(view: Dictionary, width: float) -> String:
	var notice := str(view.get("notice", ""))
	if notice != "":
		return notice
	var picked := LeagueWarBids.pick_of(view)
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


func _verbs(view: Dictionary) -> Array:
	var act := bool(view.get("can_act", false))
	var picked := LeagueWarBids.pick_of(view) != ""
	return [
		{"verb": "forcewar", "label": "FORCE WINNER", "primary": true,
			"disabled": not act or not picked},
		{"verb": "blockwar", "label": "BLOCK WINDOW", "disabled": not act},
	]


func _ask(view: Dictionary) -> String:
	var ask := int(view.get("ask", 0))
	return MarketCurrency.format(ask) if ask > 0 else "NO ASK"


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


func _related_news(items: Array, lane: SheetLane, related: Array, row_h: float) -> void:
	for article in related:
		var item: Dictionary = article
		lane.row(items, {"id": "news:open:%d" % int(item.get("id", 0)), "kind": "step",
			"row": {"date": FixtureCalendar.day_label(str(item.get("date", ""))),
				"label": str(NewsCopy.compose(item).get("headline", ""))}}, row_h, 2.0)
