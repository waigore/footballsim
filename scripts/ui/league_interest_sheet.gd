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
	var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W, ResponsiveGrid.MAX_COLS,
		ResponsiveGrid.GUTTER)
	var gap := float(grid["gutter"])
	var results: Array = view.get("results", [])
	if not results.is_empty():
		_results_grid(items, lane, results, grid, row_h, gap)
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
	if not clubs.is_empty():
		_clubs_grid(items, lane, clubs, view, grid, club_h, gap, touch, open)
	return items


func _results_grid(items: Array, lane: SheetLane, results: Array, grid: Dictionary,
		row_h: float, gap: float) -> void:
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var y := lane.y
	var row_top := y
	var col := 0
	var tallest := 0.0
	for i in range(results.size()):
		var club: Dictionary = results[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, row_h)
		items.append({"id": "interest:add:" + str(club["id"]), "kind": "result",
			"club": club, "rect": box})
		tallest = maxf(tallest, row_h)
		col += 1
		if col >= cols or i == results.size() - 1:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
	lane.y = y


func _clubs_grid(items: Array, lane: SheetLane, clubs: Array, view: Dictionary,
		grid: Dictionary, club_h: float, gap: float, touch: bool, open: String) -> void:
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var usable := float(grid["usable_w"])
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	var y := lane.y
	var row_top := y
	var col := 0
	var tallest := 0.0
	var row_open := ""
	for i in range(clubs.size()):
		var club: Dictionary = clubs[i]
		if col == 0:
			row_top = y
			row_open = ""
		var cid := str(club["id"])
		var box := Rect2(float(xs[col]), y, cell_w, club_h)
		items.append({"id": EntityLabel.club_door(cid), "kind": "club", "club": club,
			"right_reserve": ROW_RESERVE, "rect": box})
		items.append({"id": "interest:remove:" + cid, "kind": "remove",
			"rect": remove_rect(box, club_h, touch)})
		var alerts_x: float = box.end.x - REMOVE_INSET - ALERT_W - ALERT_GAP
		items.append({"id": "interest:watchall:" + cid, "kind": "chip",
			"label": "WATCH ALL",
			"rect": Rect2(alerts_x - WATCH_ALL_W - ALERT_GAP,
				box.position.y + (club_h - chip_h) * 0.5, WATCH_ALL_W, chip_h)})
		items.append({"id": "interest:alerts:" + cid, "kind": "chip",
			"label": "ALERTS ▴" if open == cid else "ALERTS ▾",
			"rect": Rect2(alerts_x, box.position.y + (club_h - chip_h) * 0.5,
				ALERT_W, chip_h)})
		if open == cid:
			row_open = cid
		tallest = maxf(tallest, club_h)
		col += 1
		if col >= cols or i == clubs.size() - 1:
			y = row_top + tallest + gap
			col = 0
			tallest = 0.0
			if row_open != "":
				y = _alerts_panel(items, row_open, y, usable, touch, view)
				row_open = ""
	lane.y = y


func _alerts_panel(items: Array, cid: String, y: float, usable: float, touch: bool,
		view: Dictionary) -> float:
	var mask := int(view.get("mask", 0))
	var tick_h: float = UiChrome.tap_h(TICK_H, touch)
	for category in view.get("categories", []):
		items.append({"id": "interest:alert:%s:%s" % [cid, str(category["id"])],
			"kind": "tick", "label": str(category["label"]),
			"checked": LeagueInterestAlerts.has(mask, int(category["bit"])),
			"rect": Rect2(24.0, y, usable, tick_h)})
		y += tick_h + 4.0
	var chip_h: float = UiChrome.tap_h(CHIP_H, touch)
	items.append({"id": "interest:alertreset:" + cid, "kind": "chip",
		"label": "RESET DEFAULTS", "rect": Rect2(24.0, y, usable, chip_h)})
	return y + chip_h + 6.0

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	chrome_header(c, vp, fonts, view, "TEAMS OF INTEREST",
		"%d MARKED" % (view.get("clubs", []) as Array).size())

# gd-tools: no cover end
