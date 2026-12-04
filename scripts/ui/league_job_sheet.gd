class_name LeagueJobSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP

var hints := DateHints.new()

var board := MarketBoard.new()


func settle(items: Array, vp: Vector2) -> void:
	board.settle(items, vp)


func body_board() -> Control:
	return board


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	var y := HEADER + 12.0
	if bool(view.get("empty", true)):
		items.append({"id": "", "kind": "note", "label": "That job is no longer in the book.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return items
	items.append({"id": "", "kind": "title", "label": str(view.get("title", "")),
		"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	y += 30.0
	items.append({"id": "", "kind": "note", "label": "%s · %s · %s" % [
		str(view.get("state", "")).to_upper(),
		str(view.get("reason", "")).to_upper() if str(view.get("reason", "")) != "" else "NO REASON",
		str(view.get("date", ""))], "rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 26.0
	var terms: Array = view.get("terms", [])
	if not terms.is_empty():
		items.append({"id": "", "kind": "caption", "label": "TERMS",
			"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
		y += 24.0
		for pair in terms:
			var row: Array = pair
			items.append({"id": "", "kind": "term", "label": str(row[0]),
				"value": str(row[1]), "rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
			y += row_h + 2.0
		y += 8.0
	y = _candidates(items, view, vp, y, row_h, touch)
	y = _timeline(items, view, vp, y, row_h)
	_doors(items, view, vp, y, touch)
	return items


func _candidates(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float, touch: bool) -> float:
	var y := y_in
	if not bool(view.get("searching", false)):
		return y
	items.append({"id": "", "kind": "caption", "label": "SHORTLIST",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("candidates", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "NO CANDIDATES · THE SEARCH WIDENS",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return y + 26.0
	for item in rows:
		var row: Dictionary = item
		var manager_id := str(row.get("manager_id", ""))
		var club_id := str(view.get("club_id", ""))
		items.append({"id": "", "kind": "term", "label": str(row.get("name", "")),
			"value": "FIT %d%%" % int(round(float(row.get("fit", 0.0)) * 100.0)),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		items.append({"id": "jappoint:%s:%s" % [club_id, manager_id], "kind": "button",
			"label": "APPOINT", "primary": false,
			"rect": Rect2(vp.x - 24.0 - 216.0, y + 3.0, 100.0, UiChrome.tap_h(28.0, touch))})
		var blocked := bool(row.get("blocked", false))
		items.append({"id": ("junblock:" if blocked else "jblock:") + "%s:%s" % [club_id,
			manager_id], "kind": "button", "label": "UNBLOCK" if blocked else "BLOCK",
			"primary": false, "rect": Rect2(vp.x - 24.0 - 108.0, y + 3.0, 108.0,
				UiChrome.tap_h(28.0, touch))})
		y += row_h + 2.0
	return y + 8.0


func _timeline(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "TIMELINE",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var lines: Array = view.get("timeline", [])
	if lines.is_empty():
		items.append({"id": "", "kind": "note", "label": "NO EVENTS RECORDED",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return y + 26.0
	for line in lines:
		items.append({"id": "", "kind": "note", "label": str(line),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + 2.0
	return y + 8.0


func _doors(items: Array, view: Dictionary, vp: Vector2, y: float, touch: bool) -> void:
	var door_h: float = UiChrome.tap_h(40.0, touch)
	if bool(view.get("seated", false)):
		items.append({"id": "jsack:" + str(view.get("club_id", "")), "kind": "button",
			"label": "SACK", "primary": true,
			"rect": Rect2(24.0, y, 140.0, door_h)})
	elif bool(view.get("searching", false)):
		items.append({"id": "jpromote:" + str(view.get("club_id", "")), "kind": "button",
			"label": "PROMOTE CARETAKER", "primary": false,
			"rect": Rect2(24.0, y, 200.0, door_h)})

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "JOB", str(view.get("date", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
