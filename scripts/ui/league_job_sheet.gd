class_name LeagueJobSheet
extends LeagueBoardSheet


func _chrome_title(_view: Dictionary) -> String:
	return "JOB"


func _layout(items: Array, vp: Vector2, view: Dictionary, start: float, row_h: float,
		touch: bool) -> void:
	var lane := SheetLane.new(vp, start, row_h, GAP)
	if bool(view.get("empty", true)):
		lane.note(items, "That job is no longer in the book.")
		return
	var club_id := str(view.get("club_id", ""))
	lane.row(items, {"id": EntityLabel.club_door(club_id) if club_id != "" else "",
		"kind": "title", "label": str(view.get("title", "")),
		"flag": EntityLabel.club_flag(club_id)}, 24.0)
	lane.note(items, "%s · %s · %s" % [
		str(view.get("state", "")).to_upper(),
		str(view.get("reason", "")).to_upper() if str(view.get("reason", "")) != "" else "NO REASON",
		str(view.get("date", ""))], 20.0, 6.0)
	var terms: Array = view.get("terms", [])
	if not terms.is_empty():
		lane.caption(items, "TERMS")
		for pair in terms:
			var row: Array = pair
			lane.row(items, {"id": "", "kind": "term", "label": str(row[0]),
				"value": str(row[1])}, row_h, 2.0)
		lane.skip(8.0)
	_candidates(items, lane, view, touch)
	_timeline(items, lane, view)
	_doors(items, view, lane.y, touch)


func _candidates(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	if not bool(view.get("searching", false)):
		return
	lane.caption(items, "SHORTLIST")
	var rows: Array = view.get("candidates", [])
	if rows.is_empty():
		lane.note(items, "NO CANDIDATES · THE SEARCH WIDENS")
		return
	for item in rows:
		var row: Dictionary = item
		var manager_id := str(row.get("manager_id", ""))
		var club_id := str(view.get("club_id", ""))
		var box := lane.row(items, {"id": EntityLabel.manager_door(manager_id), "kind": "term",
			"label": str(row.get("name", "")),
			"value": "FIT %d%%" % int(round(float(row.get("fit", 0.0)) * 100.0))},
			lane.row_h, 2.0)
		items.append({"id": "jappoint:%s:%s" % [club_id, manager_id], "kind": "button",
			"label": "APPOINT", "primary": false,
			"rect": Rect2(box.end.x - 216.0, box.position.y + 3.0, 100.0,
				UiChrome.tap_h(28.0, touch))})
		var blocked := bool(row.get("blocked", false))
		items.append({"id": ("junblock:" if blocked else "jblock:") + "%s:%s" % [club_id,
			manager_id], "kind": "button", "label": "UNBLOCK" if blocked else "BLOCK",
			"primary": false, "rect": Rect2(box.end.x - 108.0, box.position.y + 3.0, 108.0,
				UiChrome.tap_h(28.0, touch))})
	lane.skip(8.0)


func _timeline(items: Array, lane: SheetLane, view: Dictionary) -> void:
	lane.caption(items, "TIMELINE")
	var lines: Array = view.get("timeline", [])
	if lines.is_empty():
		lane.note(items, "NO EVENTS RECORDED")
		return
	for line in lines:
		lane.row(items, {"id": "", "kind": "note", "label": str(line)}, lane.row_h, 2.0)
	lane.skip(8.0)


func _doors(items: Array, view: Dictionary, y: float, touch: bool) -> void:
	var door_h: float = UiChrome.tap_h(40.0, touch)
	if bool(view.get("seated", false)):
		items.append({"id": "jsack:" + str(view.get("club_id", "")), "kind": "button",
			"label": "SACK", "primary": true,
			"rect": Rect2(24.0, y, 140.0, door_h)})
	elif bool(view.get("searching", false)):
		items.append({"id": "jpromote:" + str(view.get("club_id", "")), "kind": "button",
			"label": "PROMOTE CARETAKER", "primary": false,
			"rect": Rect2(24.0, y, 200.0, door_h)})
