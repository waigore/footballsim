class_name LeagueWarSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var cache := {}

var hints := DateHints.new()

var _board: MarketBoard = null


func board() -> MarketBoard:
	if _board == null:
		_board = MarketBoard.new()
	_board.flavour = MarketBoard.Flavour.WAR
	return _board


func settle(items: Array, _vp: Vector2) -> void:
	board().settle(items)


func layer() -> Control:
	return board()

func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var y := HEADER + 12.0
	if bool(view.get("empty", true)):
		items.append({"id": "", "kind": "note", "label": "That bidding war has closed.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return items
	items.append({"id": "", "kind": "title", "label": str(view.get("player_name", "")),
		"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	y += 30.0
	items.append({"id": "", "kind": "note", "label": "%s · CLOSES %s" % [
		str(view.get("state", "")).to_upper(), str(view.get("closes_on", ""))],
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 26.0
	items.append({"id": "", "kind": "caption", "label": "BIDS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var can_act := bool(view.get("can_act", false))
	for bid in view.get("bids", []):
		var row: Dictionary = bid
		var active := str(row.get("state", "")) == MarketWars.ACTIVE
		items.append({"id": "god:forcewar:%s:%s" % [str(view.get("war_id", "")),
			str(row.get("id", ""))] if can_act and active else "", "kind": "bid", "row": row,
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
	if not can_act:
		items.append({"id": "", "kind": "note", "label": "THE WAR IS CLOSED · OPENED %s"
			% str(view.get("opens_on", "")), "rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 28.0
	var door_h: float = UiChrome.tap_h(40.0, touch)
	var door_w: float = minf(180.0, (vp.x - 48.0 - 8.0) / 2.0)
	items.append({"id": "god:blockwar:" + str(view.get("war_id", "")), "kind": "button",
		"label": "BLOCK WINDOW", "primary": false, "disabled": not can_act,
		"rect": Rect2(24.0, y, door_w, door_h)})
	items.append({"id": "", "kind": "note", "label": "TAP A BID TO FORCE IT",
		"rect": Rect2(24.0 + door_w + 8.0, y, vp.x - 48.0 - door_w - 8.0, door_h)})
	return items


func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "WAR", str(view.get("date", "")), 0.0, true,
		bool(view.get("touch", false)))
