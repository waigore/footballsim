class_name LeagueJobPickSheet
extends LeagueBoardSheet


const FIELD_H := LeagueExtra.FIELD_H

func _chrome_title(_view: Dictionary) -> String:
	return "APPOINT"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	var club_id := str(view.get("club_id", ""))
	if club_id == "":
		lane.note(items, "No vacancy is open to appoint.")
		return
	var club := str(view.get("club_name", club_id))
	lane.row(items, {"id": EntityLabel.club_door(club_id), "kind": "title",
		"label": "APPOINT · %s" % club.to_upper(),
		"flag": EntityLabel.club_flag(club_id)}, UiChrome.tap_h(24.0, touch), 8.0)
	lane.row(items, {"id": "jobpick:filter", "kind": "field",
		"value": str(view.get("query", "")),
		"hint": "FILTER EMPLOYED MANAGERS (TYPE A NAME OR CLUB)"},
		UiChrome.tap_h(FIELD_H, touch), 12.0)
	_band(items, lane, view, "SHORTLIST", "shortlist", club_id,
		"NO SHORTLIST · THE SEARCH WIDENS", true)
	_band(items, lane, view, "UNEMPLOYED", "unemployed", club_id,
		"NO MANAGER IS OUT OF WORK", false)
	_band(items, lane, view, "EMPLOYED", "employed", club_id,
		"NO EMPLOYED MANAGER MATCHES", false)


func _band(items: Array, lane: SheetLane, view: Dictionary, caption: String, key: String,
		club_id: String, empty: String, fit: bool) -> void:
	lane.caption(items, caption)
	var rows: Array = view.get(key, [])
	if rows.is_empty():
		lane.note(items, empty)
		lane.skip(6.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		if col == 0:
			row_top = y
		var manager_id := str(row.get("manager_id", ""))
		var headline := str(row.get("name", row.get("manager_name", "")))
		var right := "APPOINT"
		if fit:
			right = "FIT %d%%" % int(round(float(row.get("fit", 0.0)) * 100.0))
		elif str(row.get("club_name", "")) != "":
			headline = "%s · %s" % [headline, str(row.get("club_name", ""))]
		items.append({"id": "jappoint:%s:%s" % [club_id, manager_id], "kind": "market_row",
			"row": {"headline": headline}, "right": right,
			"rect": Rect2(float(xs[col]), y, cell_w, lane.row_h)})
		col += 1
		if col >= cols or i == rows.size() - 1:
			y = row_top + lane.row_h + lane.gap
			col = 0
	lane.y = y
	lane.skip(6.0)
