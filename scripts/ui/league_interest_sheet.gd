class_name LeagueInterestSheet
extends InterestSheet


static func empty_note(touch: bool) -> String:
	return "No teams yet — search above, or long-press a team name anywhere." if touch \
		else "No teams yet — search above, or hold a team name anywhere."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	live = str(view.get("focus", "")) == LeagueFieldFocus.INTEREST
	var items: Array = row_lane(vp, view, "interest:search", "SEARCH CLUBS")
	var row_h: float = 48.0 if touch else ROW_H
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.skip(FIELD_H + 8.0)
	var results: Array = view.get("results", [])
	for club in results:
		lane.row(items, {"id": "interest:add:" + str(club["id"]), "kind": "result",
			"club": club})
	if not results.is_empty():
		lane.skip(8.0)
	lane.caption(items, "YOUR CLUBS")
	var clubs: Array = view.get("clubs", [])
	if not clubs.is_empty():
		lane.row(items, {"id": "interest:news", "kind": "chip", "label": "TOI NEWS"},
			UiChrome.tap_h(28.0, touch), 6.0)
	if clubs.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_note(touch),
			"rect": lane.rect(24.0)})
	for club in clubs:
		var box := lane.row(items, {"id": EntityLabel.club_door(str(club["id"])),
			"kind": "club", "club": club})
		items.append({"id": "interest:remove:" + str(club["id"]), "kind": "remove",
			"rect": remove_rect(box, row_h, touch)})
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	chrome_header(c, vp, fonts, view, "TEAMS OF INTEREST",
		"%d MARKED" % (view.get("clubs", []) as Array).size())

# gd-tools: no cover end
