class_name LeagueJobPickSheet
extends LeagueBoardSheet


const FIELD_H := LeagueExtra.FIELD_H

func _chrome_title(_view: Dictionary) -> String:
	return "APPOINT"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		_touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	var club_id := str(view.get("club_id", ""))
	if club_id == "":
		lane.note(items, "No vacancy is open to appoint.")
		return
	var club := str(view.get("club_name", club_id))
	lane.row(items, {"id": EntityLabel.club_door(club_id), "kind": "title",
		"label": "APPOINT · %s" % club.to_upper(),
		"flag": EntityLabel.club_flag(club_id)}, 24.0, 8.0)
	lane.row(items, {"id": "jobpick:filter", "kind": "field",
		"value": str(view.get("query", "")),
		"hint": "FILTER EMPLOYED MANAGERS (TYPE A NAME OR CLUB)"}, FIELD_H, 12.0)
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
	for item in rows:
		var row: Dictionary = item
		var manager_id := str(row.get("manager_id", ""))
		var headline := str(row.get("name", row.get("manager_name", "")))
		var right := "APPOINT"
		if fit:
			right = "FIT %d%%" % int(round(float(row.get("fit", 0.0)) * 100.0))
		elif str(row.get("club_name", "")) != "":
			headline = "%s · %s" % [headline, str(row.get("club_name", ""))]
		lane.row(items, {"id": "jappoint:%s:%s" % [club_id, manager_id], "kind": "market_row",
			"row": {"headline": headline}, "right": right})
	lane.skip(6.0)
