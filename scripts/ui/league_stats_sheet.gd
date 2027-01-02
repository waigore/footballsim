class_name LeagueStatsSheet
extends RefCounted


const Pager := preload("res://scripts/ui/league_stats_pager.gd")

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

const CHIP_H := 30.0
const CHIP_GAP := 8.0
const ROW_GAP := 2.0
const TRAILING_AIR := 24.0

var strip := StatsBoard.new()

var names := InterestNames.new()

var hints := DateHints.new()

var focus_rect := Rect2()

var focus_scroll := false


func layout(vp: Vector2, view: Dictionary) -> Array:
	var touch := bool(view.get("touch", false))
	names.clear()
	focus_rect = Rect2()
	focus_scroll = bool(view.get("scroll_focus", false))
	var items: Array = []
	items.append(LeagueExtra.back_item(touch))
	if not view.has("hub") and not view.has("tab"):
		var legacy := _filters(items, vp, view, touch)
		_reports(items, legacy, view, touch)
		_leaders(items, legacy, view, touch)
		strip.settle(items)
		return items
	var tab := str(view.get("hub", view.get("tab", "matchdays")))
	if LeagueStatsTabs.canonical(tab) != "":
		tab = LeagueStatsTabs.canonical(tab)
	var y := LeagueStatsBar.tabs(items, vp, tab, touch)
	match tab:
		LeagueStatsTabs.OVERVIEW:
			_overview_view(items, vp, view, y, touch)
		LeagueStatsTabs.CLUBS:
			_hub_view(items, vp, view, y, touch, tab, "CLUB")
		LeagueStatsTabs.PLAYERS:
			_curated_view(items, vp, view, y, touch, tab)
		LeagueStatsTabs.EXPLORER:
			var result: Dictionary = LeagueStatsExplorerLayout.layout(items, vp, y, view,
				touch, names)
			var exp_focus: Rect2 = result.get("focus", Rect2()) as Rect2
			if exp_focus.size.y > 0.0:
				focus_rect = exp_focus
		_:
			var lane := _filters(items, vp, view, touch, y)
			_reports(items, lane, view, touch)
			_leaders(items, lane, view, touch)
	strip.settle(items)
	return items


func apply_focus_scroll(screen: Object) -> void:
	if not focus_scroll:
		return
	focus_scroll = false
	if screen != null and screen.state != null \
			and screen.state.stats_filter.has("focus_scroll"):
		screen.state.stats_filter["focus_scroll"] = false
	if screen == null or screen.body == null or focus_rect.size.y <= 0.0:
		return
	var body = screen.body
	var target: float = focus_rect.position.y + focus_rect.size.y * 0.5 \
		- float(body.top) - body.size.y * 0.5
	body.scroll_to(target)


func _overview_view(items: Array, vp: Vector2, view: Dictionary, top: float,
		touch: bool) -> void:
	var y := LeagueStatsBar.compact(items, vp, top, view, LeagueStatsTabs.OVERVIEW, touch)
	var overview: Dictionary = view.get("overview", {})
	y = LeagueStatsOverviewLayout.layout(items, vp, y, overview, touch, names)
	items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})


func _curated_view(items: Array, vp: Vector2, view: Dictionary, top: float, touch: bool,
		tab: String) -> void:
	var y := LeagueStatsBar.compact(items, vp, top, view, tab, touch)
	y = _chip_rows(items, vp, y, view.get("hub_categories", []), "statscat:", touch)
	y = _chip_rows(items, vp, y, view.get("hub_subs", []), "statssub:", touch)
	if tab == LeagueStatsTabs.PLAYERS:
		y = _chip_rows(items, vp, y, view.get("hub_positions", []), "statspos:", touch)
		if bool(view.get("hub_gk_only", false)):
			y = _gk_only(items, vp, y, touch)
	var title := "CLUB" if tab == LeagueStatsTabs.CLUBS else "PLAYER"
	var result: Dictionary = LeagueStatsTableLayout.layout(items, vp, y,
		view.get("table", {}) as Dictionary, touch, names, title)
	var focus: Rect2 = result.get("focus", Rect2()) as Rect2
	if focus.size.y > 0.0:
		focus_rect = focus


func _gk_only(items: Array, vp: Vector2, y_after: float, touch: bool) -> float:
	var h: float = LeagueStatsBar.tab_h(touch)
	var text := "GK ONLY"
	var w: float = UiChrome.text_width(UiTheme.medium(), text, StatsBoard.CAPTION_SIZE)
	items.append({"id": "", "kind": "caption", "label": text,
		"rect": Rect2(vp.x - 24.0 - w, y_after - CHIP_GAP - h, w, h)})
	return y_after


func _hub_view(items: Array, vp: Vector2, view: Dictionary, top: float, touch: bool,
		tab: String, title: String) -> void:
	var y := LeagueStatsBar.compact(items, vp, top, view, tab, touch)
	y = _chip_rows(items, vp, y, view.get("hub_kinds", []), "statskind:", touch)
	y = _chip_rows(items, vp, y, view.get("hub_families", []), "statsfamily:", touch)
	y = _chip_rows(items, vp, y, view.get("hub_metrics", []), "statsmetric:", touch)
	if title == "PLAYER":
		y = _chip_rows(items, vp, y, view.get("hub_positions", []), "statspos:", touch)
	_table(items, vp, view, y, touch, title)


func _chip_rows(items: Array, vp: Vector2, top: float, options: Array, prefix: String,
		touch: bool) -> float:
	if options.is_empty():
		return top
	var mapped: Array = []
	for raw in options:
		var option: Dictionary = raw
		var opt_id := str(option.get("id", ""))
		if prefix == "statspos:" and opt_id == "":
			opt_id = "all"
		mapped.append({"id": prefix + opt_id, "label": str(option.get("label", "")),
			"selected": bool(option.get("selected", false)),
			"disabled": bool(option.get("disabled", false))})
	return _chip_flow(items, vp, top, mapped, touch)


func _chip_flow(items: Array, vp: Vector2, top: float, options: Array,
		touch: bool) -> float:
	if options.is_empty():
		return top
	var h: float = UiChrome.tap_h(CHIP_H, touch)
	var width := vp.x - 48.0
	var font: Font = UiTheme.bold()
	var x := 24.0
	var row_y := top
	for raw in options:
		var option: Dictionary = raw
		var label := str(option.get("label", ""))
		var w: float = clampf(UiChrome.text_width(font, label, StatsBoard.CHIP_SIZE) + 24.0,
			44.0, width)
		if x > 24.0 and x + w > vp.x - 24.0 + 0.01:
			x = 24.0
			row_y += h + CHIP_GAP
		items.append({"id": str(option.get("id", "")), "kind": "chip",
			"label": label, "selected": bool(option.get("selected", false)),
			"disabled": bool(option.get("disabled", false)),
			"rect": Rect2(x, row_y, w, h)})
		x += w + CHIP_GAP
	return row_y + h + CHIP_GAP


func _table(items: Array, vp: Vector2, view: Dictionary, top: float, touch: bool,
		title: String) -> void:
	var y := top
	var width := vp.x - 48.0
	var rows: Array = view.get("hub_rows", [])
	var available := bool(view.get("hub_available", false))
	var empty_note := str(view.get("hub_empty_note", ""))
	var compare_note := str(view.get("hub_compare_note", ""))
	if available:
		var head_h: float = UiChrome.tap_h(CHIP_H, touch)
		var value_label := "VALUE ▼" if bool(view.get("hub_sort_desc", true)) else "VALUE ▲"
		items.append({"id": "statssort:value", "kind": "hubhead", "name_label": title,
			"value_label": value_label, "rect": Rect2(24.0, y, width, head_h)})
		y += head_h + ROW_GAP
	var row_h: float = UiChrome.tap_h(ROW_H, touch)
	for raw in rows:
		var row: Dictionary = raw
		var box := Rect2(24.0, y, width, row_h)
		if title == "CLUB":
			var club_id := str(row.get("club_id", row.get("id", "")))
			items.append({"id": EntityLabel.club_door(club_id), "kind": "hubrow",
				"row": row, "player": false, "flag": EntityLabel.club_flag(club_id),
				"club_name": str(row.get("name", "")), "rect": box})
		else:
			items.append({"id": EntityLabel.player_door(str(row.get("id", ""))),
				"kind": "hubrow", "row": row, "player": true, "rect": box})
		if bool(row.get("focus", false)):
			focus_rect = box
		y += row_h + ROW_GAP
	if int(view.get("hub_total_pages", 0)) > 1:
		y += 10.0
		items.append_array(Pager.items(view, width, y, touch))
		y += UiChrome.tap_h(Pager.CHIP_H, touch) + 12.0
	if not rows.is_empty() and compare_note != "":
		y = _note(items, y, width, compare_note)
	elif rows.is_empty() and empty_note != "":
		y = _note(items, y, width, empty_note)
	items.append({"id": "", "kind": "", "rect": Rect2(24.0, y + TRAILING_AIR, 1.0, 0.0)})


func _note(items: Array, top: float, width: float, label: String) -> float:
	var h: float = SheetLane.line_h(SheetLane.NOTE_H, 6.0, UiTheme.medium(),
		SheetLane.NOTE_TEXT_SIZE)
	items.append({"id": "", "kind": "note", "label": label,
		"rect": Rect2(24.0, top, width, h)})
	return top + h + 6.0


func _filters(items: Array, vp: Vector2, view: Dictionary, touch: bool,
		top: float = -1.0) -> SheetLane:
	var filters: Dictionary = view.get("filters", {})
	var chip_h: float = UiChrome.tap_h(30.0, touch)
	var step_h: float = UiChrome.tap_h(STEP_H, touch)
	var y: float = HEADER + 10.0 if top < 0.0 else top

	var chips: Array = [{"id": "", "short": "ALL"}]
	for comp in view.get("competitions", []):
		chips.append({"id": str(comp["id"]), "short": str(comp.get("short", comp["id"]))})
	var gap := 8.0
	var cw: float = minf(150.0, (vp.x - 48.0 - gap * float(chips.size() - 1))
		/ float(maxf(chips.size(), 1)))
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
	var row_h := UiChrome.tap_h(StatsBoardRows.LEADER_H, touch)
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
		var bands := StatsBoardRows.leader_bands(box.size.x)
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


static func month_stepper(vp: Vector2, y: float, label: String, bold: Font,
		touch := false) -> Array:
	var step_w: float = UiChrome.tap_h(STEP_W, touch)
	var step_h: float = UiChrome.tap_h(STEP_H, touch)
	var stat_w: float = float(STAT_W[0]) + STAT_GAP + float(STAT_W[1])
	var room: float = vp.x - 48.0 - step_w * 2.0 - STEP_GAP * 2.0 - STEP_AFTER - stat_w
	var read_w: float = clampf(UiChrome.text_width(bold, label, StatsBoard.CHIP_SIZE) + 20.0,
		72.0, maxf(room, 72.0))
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
	LeagueExtra.header(c, vp, fonts, "STAT HUB", str(view.get("name", "")), 0.0, true,
		bool(view.get("touch", false)))

# gd-tools: no cover end
