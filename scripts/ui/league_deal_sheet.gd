class_name LeagueDealSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "DEAL"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var y := start
	if bool(view.get("empty", true)):
		items.append({"id": "", "kind": "note", "label": "That deal is no longer in the book.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return
	var deal: Dictionary = view.get("deal", {})
	items.append({"id": "", "kind": "title", "label": str(ViewCopy.player(view)),
		"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	y += 30.0
	var reason := "NO REFUSAL"
	if str(view.get("reason", "")) != "":
		reason = MarketDealCopy.reason(str(view.get("reason", "")))
	items.append({"id": "", "kind": "note", "label": "%s · %s · %s" % [
		_shown_state(str(view.get("state", "")), view), reason,
		str(view.get("date", ""))], "rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 26.0
	items.append({"id": "", "kind": "caption", "label": "TERMS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	for pair in view.get("terms", []):
		var row: Array = pair
		items.append({"id": "", "kind": "term", "label": str(row[0]), "value": str(row[1]),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + 2.0
	y += 8.0
	items.append({"id": "", "kind": "caption", "label": "VALIDATION",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	for check in view.get("checks", []):
		var row: Dictionary = check
		items.append({"id": "", "kind": "check", "row": row,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + 2.0
	y += 8.0
	items.append({"id": "", "kind": "caption", "label": "TIMELINE",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	for step in view.get("timeline", []):
		var row: Dictionary = step
		items.append({"id": "", "kind": "step", "row": row,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + 2.0
	y += 10.0
	var can_act := bool(view.get("can_act", false))
	if not can_act and str(view.get("state", "")) != MarketDealRecords.SIGNED:
		var window: Dictionary = view.get("window", {})
		var line := "THE WINDOW IS CLOSED · OPENS %s" % str(window.get("opens_on", ""))
		if bool(view.get("free_agent", false)):
			line = "A FREE AGENT MAY STILL SIGN"
		items.append({"id": "", "kind": "note", "label": line,
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 28.0
	var doors := [
		{"id": "god:force:" + str(view.get("deal_id", "")), "label": "FORCE", "primary": true},
		{"id": "god:block:" + str(view.get("deal_id", "")), "label": "BLOCK", "primary": false},
		{"id": "god:rewrite:" + str(view.get("deal_id", "")), "label": "REWRITE", "primary": false},
	]
	var door_h: float = UiChrome.tap_h(40.0, touch)
	var door_w: float = minf(140.0, (vp.x - 48.0 - 16.0) / 3.0)
	for i in range(doors.size()):
		var door: Dictionary = doors[i]
		door["kind"] = "button"
		door["disabled"] = not can_act
		door["rect"] = Rect2(24.0 + float(i) * (door_w + 8.0), y, door_w, door_h)
		items.append(door)


class ViewCopy:
	static func player(view: Dictionary) -> String:
		var deal: Dictionary = view.get("deal", {})
		return LeagueMarketView.player_name(str(deal.get("player_id", "")))


static func _shown_state(state: String, view: Dictionary) -> String:
	if state != MarketDealRecords.CLEARANCE_PENDING:
		return MarketDealCopy.state(state)
	var deal: Dictionary = view.get("deal", {})
	return MarketDealCopy.clearance(str(deal.get("clears_on", "")))
