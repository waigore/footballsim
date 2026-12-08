class_name LeagueInterestSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H

var cache := {}

var hints := DateHints.new()

var strip := InterestBoard.new()

var live := false


static func empty_note(touch: bool) -> String:
	return "No teams yet — search above, or long-press a team name anywhere." if touch \
		else "No teams yet — search above, or hold a team name anywhere."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	live = str(view.get("focus", "")) == LeagueFieldFocus.INTEREST
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var row_h: float = 48.0 if touch else ROW_H
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.row(items, {"id": "interest:search", "kind": "field",
		"value": str(view.get("query", ""))}, FIELD_H, 8.0)
	var results: Array = view.get("results", [])
	for club in results:
		lane.row(items, {"id": "interest:add:" + str(club["id"]), "kind": "result",
			"club": club})
	if not results.is_empty():
		lane.skip(8.0)
	lane.caption(items, "YOUR CLUBS")
	var clubs: Array = view.get("clubs", [])
	if clubs.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_note(touch),
			"rect": lane.rect(24.0)})
	var door_h: float = UiChrome.tap_h(ROW_H - 8.0, touch)
	for club in clubs:
		var box := lane.row(items, {"id": EntityLabel.club_door(str(club["id"])),
			"kind": "club", "club": club})
		items.append({"id": "interest:remove:" + str(club["id"]), "kind": "remove",
			"rect": Rect2(box.end.x - 96.0, box.position.y + (row_h - door_h) * 0.5,
				88.0, door_h)})
	return items


func settle(items: Array, vp: Vector2) -> void:
	strip.size = Vector2(vp.x, maxf(vp.y, 1.0))
	strip.settle(items, live)


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "TEAMS OF INTEREST",
		"%d MARKED" % (view.get("clubs", []) as Array).size(),
		0.0, true, bool(view.get("touch", false)))

# gd-tools: no cover end
