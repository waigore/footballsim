class_name LeagueDealSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "DEAL"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	if bool(view.get("empty", true)):
		lane.note(items, "That deal is no longer in the book.")
		return
	var pid := str(view.get("player_id", ""))
	var title := lane.row(items, {"id": "player:" + pid if pid != "" else "", "kind": "title",
		"label": str(ViewCopy.player(view))}, 24.0)
	name_lead(title, ViewCopy.player(view), pid, 16)
	lane.note(items, "%s · %s · %s" % [
		_shown_state(str(view.get("state", "")), view), _reason(view),
		str(view.get("date", ""))], 20.0, 6.0)
	lane.caption(items, "TERMS")
	var doors := {"PLAYER": "player:" + str(view.get("player_id", "")),
		"FROM": "club:" + str(view.get("from_id", "")),
		"TO": "club:" + str(view.get("to_id", ""))}
	var flags := {"FROM": EntityLabel.flag(str(view.get("from_country", ""))),
		"TO": EntityLabel.flag(str(view.get("to_country", "")))}
	for pair in view.get("terms", []):
		var row: Array = pair
		var key := str(row[0])
		var term := {"id": "", "kind": "term", "label": key, "value": str(row[1])}
		if flags.get(key) != null:
			term["flag"] = flags[key]
		var box := lane.row(items, term, row_h, 2.0)
		if key == "PLAYER":
			name_trail(box, str(row[1]), pid, 11)
		var door := str(doors.get(key, ""))
		if door.ends_with(":"):
			door = ""
		if door != "":
			items.append({"id": door, "kind": "", "rect": box})
	lane.skip(8.0)
	lane.caption(items, "VALIDATION")
	for check in view.get("checks", []):
		var row: Dictionary = check
		lane.row(items, {"id": "", "kind": "check", "row": row}, row_h, 2.0)
	lane.skip(8.0)
	lane.caption(items, "TIMELINE")
	for step in view.get("timeline", []):
		var row: Dictionary = step
		lane.row(items, {"id": "", "kind": "step", "row": row}, row_h, 2.0)
	lane.skip(10.0)
	if not bool(view.get("can_act", false)) \
			and str(view.get("state", "")) != MarketDealRecords.SIGNED:
		lane.note(items, _window_line(view), 22.0, 6.0)
	items.append_array(MarketMenu.items(vp, touch, _verbs(view), _menu_open(view)))


static func _reason(view: Dictionary) -> String:
	if str(view.get("reason", "")) == "":
		return "NO REFUSAL"
	return MarketDealCopy.reason(str(view.get("reason", "")))


static func _window_line(view: Dictionary) -> String:
	var window: Dictionary = view.get("window", {})
	var line := "THE WINDOW IS CLOSED · OPENS %s" % str(window.get("opens_on", ""))
	if bool(view.get("free_agent", false)):
		return "A FREE AGENT MAY STILL SIGN"
	return line


func _verbs(view: Dictionary) -> Array:
	var act := bool(view.get("can_act", false))
	return [
		{"verb": "force", "label": "FORCE THE DEAL", "disabled": not act},
		{"verb": "block", "label": "BLOCK THE DEAL", "disabled": not act},
		{"verb": "rewrite", "label": "REWRITE TERMS", "disabled": not act},
	]


func _menu_open(view: Dictionary) -> bool:
	return str(view.get("menu", "")) == "force"


class ViewCopy:
	static func player(view: Dictionary) -> String:
		var deal: Dictionary = view.get("deal", {})
		return LeagueMarketView.player_name(str(deal.get("player_id", "")))


static func _shown_state(state: String, view: Dictionary) -> String:
	if state != MarketDealRecords.CLEARANCE_PENDING:
		return MarketDealCopy.state(state)
	var deal: Dictionary = view.get("deal", {})
	return MarketDealCopy.clearance(str(deal.get("clears_on", "")))
