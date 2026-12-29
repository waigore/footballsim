class_name LeagueStatsSheet
extends RefCounted


const HEADER := LeagueExtra.HEADER
const ROW_H := LeagueExtra.ROW_H
const GAP := LeagueExtra.GAP
const FIELD_H := LeagueExtra.FIELD_H

const STEP_W := 34.0
const STEP_H := 28.0
const STEP_GAP := 4.0
const STEP_AFTER := 24.0

const STAT_W := [72.0, 78.0]
const STAT_GAP := 8.0

var strip := StatsBoard.new()

var names := InterestNames.new()

var hints := DateHints.new()


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	names.clear()
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	var lane := _filters(items, vp, view, touch)
	_reports(items, lane, view, touch)
	_leaders(items, lane, view, touch)
	strip.settle(items)
	return items


func _filters(items: Array, vp: Vector2, view: Dictionary, touch: bool) -> SheetLane:
	var filters: Dictionary = view.get("filters", {})
	var chip_h: float = UiChrome.tap_h(30.0, touch)
	var step_h: float = UiChrome.tap_h(STEP_H, touch)
	var y := HEADER + 10.0

	var chips: Array = [{"id": "", "short": "ALL"}]
	for comp in view.get("competitions", []):
		chips.append({"id": str(comp["id"]), "short": str(comp.get("short", comp["id"]))})
	var gap := 8.0
	var cw: float = minf(150.0, (vp.x - 48.0 - gap * float(chips.size() - 1)) / float(maxf(chips.size(), 1)))
	var x := 24.0
	for chip in chips:
		items.append({"id": "statsleague:" + str(chip["id"]), "kind": "choice",
			"label": str(chip["short"]), "selected": str(filters.get("league", "")) == str(chip["id"]),
			"rect": Rect2(x, y, cw, chip_h)})
		x += cw + gap
	y += chip_h + 10.0


	var month_label: String = _month_label(str(filters.get("month", "")))
	var step := month_stepper(vp, y, month_label, UiChrome.fonts()["bold"], touch)
	items.append_array(step)
	var stat_x: float = (step[2]["rect"] as Rect2).end.x + STEP_AFTER
	if stat_x + float(STAT_W[0]) + STAT_GAP + float(STAT_W[1]) > vp.x - 24.0:
		y += step_h + 8.0
		stat_x = 24.0

	items.append({"id": "statsstat:goals", "kind": "chip", "label": "GOALS",
		"selected": str(filters.get("stat", "goals")) == "goals",
		"rect": Rect2(stat_x, y, float(STAT_W[0]), step_h)})
	items.append({"id": "statsstat:assists", "kind": "chip", "label": "ASSISTS",
		"selected": str(filters.get("stat", "goals")) == "assists",
		"rect": Rect2(stat_x + float(STAT_W[0]) + STAT_GAP, y, float(STAT_W[1]), step_h)})
	y += step_h + 10.0
	items.append({"id": "statsteam", "kind": "field", "value": str(filters.get("team", "")),
		"rect": Rect2(24.0, y, vp.x - 48.0, UiChrome.tap_h(FIELD_H, touch))})
	y += UiChrome.tap_h(FIELD_H, touch) + 12.0
	items.append({"id": "stats:reports", "kind": "door", "label": "MATCHDAY REPORTS", "primary": true,
		"rect": Rect2(24.0, y, minf(300.0, vp.x - 48.0), 44.0)})
	if bool(view.get("complete", false)):
		items.append({"id": "stats:podium", "kind": "door", "label": "PODIUM", "primary": false,
			"rect": Rect2(24.0 + minf(300.0, vp.x - 48.0) + 12.0, y, 160.0, 44.0)})
	y += 58.0
	return SheetLane.new(vp, y, ROW_H, GAP)


func _reports(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	lane.caption(items, "PLAYED MATCHDAYS", 20.0, 6.0)
	var reports: Array = view.get("reports", [])
	if reports.is_empty():
		var note: String = "No matchdays match these filters."
		if int(view.get("played", 0)) == 0:
			note = "No matchday has been played yet."
		items.append({"id": "", "kind": "note", "label": note, "rect": lane.rect(24.0)})
		lane.skip(10.0)
		return
	var grid := ResponsiveGrid.layout(lane.vp, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, ResponsiveGrid.GUTTER)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gap := float(grid["gutter"])
	var row_h := UiChrome.tap_h(ROW_H, touch)
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(reports.size()):
		var row: Dictionary = reports[i]
		if col == 0:
			row_top = y
		var box := Rect2(float(xs[col]), y, cell_w, row_h)
		items.append({"id": "statsday:" + str(row["date"]), "kind": "day", "row": row,
			"rect": box})
		col += 1
		if col >= cols or i == reports.size() - 1:
			y = row_top + row_h + gap
			col = 0
	lane.y = y
	lane.skip(10.0)


func _leaders(items: Array, lane: SheetLane, view: Dictionary, touch: bool) -> void:
	var leaders: Array = view.get("leaders", [])
	if leaders.is_empty():
		return
	var filters: Dictionary = view.get("filters", {})
	lane.caption(items, "LEADERS  ·  %s" % str(filters.get("stat", "goals")).to_upper())
	var stars := LeagueInterestMark.set_of(view.get("player_interests", []))
	var grid := ResponsiveGrid.layout(lane.vp, ResponsiveGrid.MIN_COL_W,
		ResponsiveGrid.MAX_COLS, ResponsiveGrid.GUTTER)
	var cols := int(grid["cols"])
	var xs: Array = grid["xs"]
	var cell_w := float(grid["cell_w"])
	var gap := float(grid["gutter"])
	var row_h := UiChrome.tap_h(StatsBoard.LEADER_H, touch)
	var y := lane.y
	var row_top := y
	var col := 0
	for i in range(leaders.size()):
		var row: Dictionary = leaders[i]
		if col == 0:
			row_top = y
		var player_id := str(row.get("player_id", ""))
		row["starred"] = stars.has(player_id)
		var club_id := str(row.get("club_id", ""))
		var box := Rect2(float(xs[col]), y, cell_w, row_h)
		items.append({"id": EntityLabel.player_door(player_id), "kind": "leader",
			"row": row, "rank": i + 1, "rect": box})
		var bands := StatsBoard.leader_bands(box.size.x)
		if player_id != "":
			names.add_player(Rect2(box.position.x + float(bands["name_x"]), box.position.y,
				float(bands["name_w"]), box.size.y), player_id)
		if club_id != "":
			items.append({"id": EntityLabel.club_door(club_id), "kind": "",
				"rect": Rect2(box.position.x + float(bands["club_x"]), box.position.y,
					float(bands["club_w"]), box.size.y)})
		col += 1
		if col >= cols or i == leaders.size() - 1:
			y = row_top + row_h + 4.0
			col = 0
	lane.y = y


static func month_stepper(vp: Vector2, y: float, label: String, bold: Font, touch := false) -> Array:
	var step_w: float = UiChrome.tap_h(STEP_W, touch)
	var step_h: float = UiChrome.tap_h(STEP_H, touch)
	var stat_w: float = float(STAT_W[0]) + STAT_GAP + float(STAT_W[1])
	var room: float = vp.x - 48.0 - step_w * 2.0 - STEP_GAP * 2.0 - STEP_AFTER - stat_w
	var read_w: float = clampf(UiChrome.text_width(bold, label, 10) + 20.0, 72.0, maxf(room, 72.0))
	var prev := Rect2(24.0, y, step_w, step_h)
	var read := Rect2(prev.end.x + STEP_GAP, y, read_w, step_h)
	var next := Rect2(read.end.x + STEP_GAP, y, step_w, step_h)
	return [
		{"id": "statsmonth:-1", "kind": "chip", "label": "<", "rect": prev},
		{"id": "", "kind": "stepper", "label": label, "rect": read},
		{"id": "statsmonth:1", "kind": "chip", "label": ">", "rect": next},
	]


static func _month_label(month: String) -> String:
	if month == "":
		return "ALL MONTHS"
	return LeagueMonth.label(month)

# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	LeagueExtra.header(c, vp, fonts, "STATS", str(view.get("name", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
