class_name LeagueJobsSheet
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
	y = _vacancies(items, view, vp, y, row_h, touch)
	y = _shortlists(items, view, vp, y, row_h, touch)
	y = _news(items, view, vp, y, row_h, "RUMOURS", "rumours",
		"NO RUMOURS · NO SEAT IS MOVING", true)
	y = _news(items, view, vp, y, row_h, "MOVES", "moves", "NO MOVES YET")
	y = _contracts(items, view, vp, y, row_h)
	y = _unemployed(items, view, vp, y, row_h)
	_news(items, view, vp, y, row_h, "OPEN FEED", "feed", "NO MANAGERIAL NEWS YET")
	return items


func _vacancies(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float, touch: bool) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "VACANCIES",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("vacancies", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "NO VACANCIES · EVERY SEAT IS FILLED",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := "job:" + str(row.get("episode", ""))
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · VACANT %dD" % [
				str(row.get("club_name", "")), int(row.get("days", 0))]},
			"right": str(row.get("caretaker", "")), "right_inset": 112.0,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		items.append({"id": "jpick:%s" % str(row.get("club_id", "")), "kind": "button",
			"label": "APPOINT…", "primary": false,
			"rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
				UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


func _shortlists(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float, touch: bool) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "SHORTLISTS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("shortlists", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note",
			"label": "NO SHORTLISTS · NO SEAT IS SEARCHING",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := "job:" + str(row.get("episode", ""))
		items.append({"id": door, "kind": "market_row",
			"row": {"headline": "%s · %s · FIT %d%%" % [str(row.get("club_name", "")),
				str(row.get("manager_name", "")),
				int(round(float(row.get("fit", 0.0)) * 100.0))]},
			"right": "",
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		items.append({"id": "jappoint:%s:%s" % [str(row.get("club_id", "")),
			str(row.get("manager_id", ""))], "kind": "button", "label": "APPOINT",
			"primary": false, "rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
				UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


func _news(items: Array, view: Dictionary, vp: Vector2, y_in: float, row_h: float,
		caption: String, key: String, empty: String, appoint := false) -> float:
	var touch := bool(view.get("touch", false))
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": caption,
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get(key, [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": empty,
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		var door := _rumour_appoint(row) if appoint else ""
		items.append({"id": "jobnews:" + str(row.get("id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("headline", ""))},
			"right": str(row.get("kind", "")).to_upper(),
			"right_inset": 120.0 if door != "" else 0.0,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		if door != "":
			items.append({"id": door, "kind": "button", "label": "APPOINT",
				"primary": false, "rect": Rect2(vp.x - 24.0 - 104.0, y + 3.0, 104.0,
					UiChrome.tap_h(28.0, touch))})
		y += row_h + GAP
	return y + 6.0


static func _rumour_appoint(row: Dictionary) -> String:
	if not bool(row.get("vacant", false)):
		return ""
	if [JobNews.SACK, JobNews.RESIGN, JobNews.MUTUAL, JobNews.REVIEW,
			JobNews.EXPIRE].has(str(row.get("kind", ""))):
		var club_id := str(row.get("club_id", ""))
		var manager_id := str(row.get("manager_id", ""))
		if club_id != "" and manager_id != "":
			return "jappoint:%s:%s" % [club_id, manager_id]
	return ""


func _contracts(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "CONTRACTS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("contracts", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": "NO CONTRACTS ON FILE",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		items.append({"id": "jobman:" + str(row.get("manager_id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("manager_name", ""))},
			"right": "EXPIRES %s · %s" % [str(row.get("expires_on", "")),
				str(row.get("club_name", ""))],
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	return y + 6.0


func _unemployed(items: Array, view: Dictionary, vp: Vector2, y_in: float,
		row_h: float) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": "UNEMPLOYED",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get("unemployed", [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": "NO MANAGER IS OUT OF WORK",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		y += 26.0
	for item in rows:
		var row: Dictionary = item
		items.append({"id": "jobman:" + str(row.get("manager_id", "")), "kind": "market_row",
			"row": {"headline": str(row.get("name", ""))},
			"right": str(row.get("line", "")),
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	return y + 6.0

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "JOBS", str(view.get("date", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
