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
	var door_h: float = UiChrome.tap_h(ROW_H - 8.0, touch)
	var y := HEADER + 10.0
	items.append({"id": "interest:search", "kind": "field", "value": str(view.get("query", "")),
		"rect": Rect2(24.0, y, vp.x - 48.0, FIELD_H)})
	y += FIELD_H + 8.0
	var results: Array = view.get("results", [])
	for i in range(results.size()):
		var club: Dictionary = results[i]
		items.append({"id": "interest:add:" + str(club["id"]), "kind": "result", "club": club,
			"rect": Rect2(24.0, y + float(i) * (row_h + GAP), vp.x - 48.0, row_h)})
	if not results.is_empty():
		y += float(results.size()) * (row_h + GAP) + 8.0
	items.append({"id": "", "kind": "caption", "label": "YOUR CLUBS",
		"rect": Rect2(24.0, y, vp.x - 48.0, 20.0)})
	y += 24.0
	var clubs: Array = view.get("clubs", [])
	if clubs.is_empty():
		items.append({"id": "", "kind": "note", "label": empty_note(touch),
			"rect": Rect2(24.0, y, vp.x - 48.0, 24.0)})
	for i in range(clubs.size()):
		var club: Dictionary = clubs[i]
		var row := Rect2(24.0, y + float(i) * (row_h + GAP), vp.x - 48.0, row_h)
		items.append({"id": EntityLabel.club_door(str(club["id"])), "kind": "club",
			"club": club, "rect": row})
		items.append({"id": "interest:remove:" + str(club["id"]), "kind": "remove",
			"rect": Rect2(row.end.x - 96.0, row.position.y + (row_h - door_h) * 0.5, 88.0, door_h)})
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
