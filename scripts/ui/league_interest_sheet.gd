class_name LeagueInterestSheet
extends InterestSheet


const ALERT_W := 96.0
const ALERT_GAP := 4.0
const CHIP_H := 28.0
const TICK_H := 34.0
const WATCH_ALL_W := 88.0
const ROW_RESERVE := 296.0


var alerts := ""


static func alerts_of(screen: Object) -> String:
	var sheets = screen.get("sheets")
	if sheets == null:
		return ""
	var interest = sheets.get("interest")
	if interest == null:
		return ""
	return str(interest.get("alerts"))


static func empty_note(touch: bool) -> String:
	return "No teams yet — search above, or long-press a team name anywhere." if touch \
		else "No teams yet — search above, or hold a team name anywhere."


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	live = str(view.get("focus", "")) == LeagueFieldFocus.INTEREST
	var items: Array = row_lane(vp, view, "interest:search", "SEARCH CLUBS")
	var row_h: float = 48.0 if touch else ROW_H
	var club_h: float = UiChrome.tap_h(
		InterestRows.club_height(48.0 if touch else ROW_H), touch)
	var lane := SheetLane.new(vp, HEADER + 10.0, row_h, GAP)
	lane.skip(field_h(touch) + 8.0)
	var results: Array = view.get("results", [])
	for club in results:
		lane.row(items, {"id": "interest:add:" + str(club["id"]), "kind": "result",
			"club": club})
	if not results.is_empty():
		lane.skip(8.0)
	var clubs: Array = view.get("clubs", [])
	if not clubs.is_empty():
		lane.row(items, {"id": "interest:auto", "kind": "tick",
			"label": "AUTO ADVANCE · SKIP TO FOLLOWED CLUBS",
			"checked": bool(view.get("auto", false))},
			UiChrome.tap_h(42.0, touch), 6.0)
	lane.row(items, {"id": "", "kind": "caption", "label": "YOUR CLUBS"},
		InterestBoard.caption_h(), InterestBoard.BAND_GAP)
	if not clubs.is_empty():
		lane.row(items, {"id": "interest:news", "kind": "chip", "label": "TOI NEWS"},
			UiChrome.tap_h(CHIP_H, touch), 6.0)
	if clubs.is_empty():
		lane.row(items, {"id": "", "kind": "note", "label": empty_note(touch)},
			InterestBoard.note_h(), InterestBoard.BAND_GAP)
	var open := str(view.get("alerts", ""))
	for club in clubs:
		var cid := str(club["id"])
		var box := lane.row(items, {"id": EntityLabel.club_door(cid),
			"kind": "club", "club": club, "right_reserve": ROW_RESERVE}, club_h)
		items.append({"id": "interest:remove:" + cid, "kind": "remove",
			"rect": remove_rect(box, club_h, touch)})
		var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
		var alerts_x: float = box.end.x - REMOVE_INSET - ALERT_W - ALERT_GAP
		items.append({"id": "interest:watchall:" + cid, "kind": "chip",
			"label": "WATCH ALL",
			"rect": Rect2(alerts_x - WATCH_ALL_W - ALERT_GAP,
				box.position.y + (club_h - chip_h) * 0.5, WATCH_ALL_W, chip_h)})
		items.append({"id": "interest:alerts:" + cid, "kind": "chip",
			"label": "ALERTS ▴" if open == cid else "ALERTS ▾",
			"rect": Rect2(alerts_x, box.position.y + (club_h - chip_h) * 0.5,
				ALERT_W, chip_h)})
		if open != cid:
			continue
		var mask := int(view.get("mask", 0))
		for category in view.get("categories", []):
			lane.row(items, {"id": "interest:alert:%s:%s" % [cid, str(category["id"])],
				"kind": "tick", "label": str(category["label"]),
				"checked": LeagueInterestAlerts.has(mask, int(category["bit"]))},
				UiChrome.tap_h(TICK_H, touch), 4.0)
		lane.row(items, {"id": "interest:alertreset:" + cid, "kind": "chip",
			"label": "RESET DEFAULTS"}, UiChrome.tap_h(CHIP_H, touch), 6.0)
	return items

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	chrome_header(c, vp, fonts, view, "TEAMS OF INTEREST",
		"%d MARKED" % (view.get("clubs", []) as Array).size())

# gd-tools: no cover end
