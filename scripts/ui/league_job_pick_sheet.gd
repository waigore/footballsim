class_name LeagueJobPickSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H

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
	var club_id := str(view.get("club_id", ""))
	if club_id == "":
		items.append({"id": "", "kind": "note", "label": "No vacancy is open to appoint.",
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return items
	var club := str(view.get("club_name", club_id))
	items.append({"id": "", "kind": "title", "label": "APPOINT · %s" % club.to_upper(),
		"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	y += 32.0
	items.append({"id": "jobpick:filter", "kind": "field", "value": str(view.get("query", "")),
		"hint": "FILTER EMPLOYED MANAGERS (TYPE A NAME OR CLUB)",
		"rect": Rect2(24.0, y, vp.x - 48.0, FIELD_H)})
	y += FIELD_H + 12.0
	y = _band(items, view, vp, y, row_h, "SHORTLIST", "shortlist", club_id,
		"NO SHORTLIST · THE SEARCH WIDENS", true)
	y = _band(items, view, vp, y, row_h, "UNEMPLOYED", "unemployed", club_id,
		"NO MANAGER IS OUT OF WORK", false)
	_band(items, view, vp, y, row_h, "EMPLOYED", "employed", club_id,
		"NO EMPLOYED MANAGER MATCHES", false)
	return items


func _band(items: Array, view: Dictionary, vp: Vector2, y_in: float, row_h: float,
		caption: String, key: String, club_id: String, empty: String, fit: bool) -> float:
	var y := y_in
	items.append({"id": "", "kind": "caption", "label": caption,
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var rows: Array = view.get(key, [])
	if rows.is_empty():
		items.append({"id": "", "kind": "note", "label": empty,
			"rect": Rect2(24.0, y, vp.x - 48.0, 22.0)})
		return y + 32.0
	for item in rows:
		var row: Dictionary = item
		var manager_id := str(row.get("manager_id", ""))
		var headline := str(row.get("name", row.get("manager_name", "")))
		var right := "APPOINT"
		if fit:
			right = "FIT %d%%" % int(round(float(row.get("fit", 0.0)) * 100.0))
		elif str(row.get("club_name", "")) != "":
			headline = "%s · %s" % [headline, str(row.get("club_name", ""))]
		items.append({"id": "jappoint:%s:%s" % [club_id, manager_id], "kind": "market_row",
			"row": {"headline": headline}, "right": right,
			"rect": Rect2(24.0, y, vp.x - 48.0, row_h)})
		y += row_h + GAP
	return y + 6.0

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "APPOINT", str(view.get("date", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
