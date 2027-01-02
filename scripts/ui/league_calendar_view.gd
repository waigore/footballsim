class_name LeagueCalendarView
extends RefCounted


const HEADER := LeagueChrome.HEADER

const COMPACT_H := 620.0

const CELL_H := 30.0
const CELL_H_TALL := 34.0

const CELL_GAP := 2.0

const LEGEND := "FIXTURES PLAYED / TOTAL"

const LEGEND_SHORT := "PLAYED / TOTAL"

const MONTH_SIZE := &"section"

const LEGEND_SIZE := &"caption"

const WEEKDAY_BAND := 24.0


static func cell_pitch(vp: Vector2, touch: bool) -> float:
	var base: float = CELL_H if vp.y < COMPACT_H else CELL_H_TALL
	var day_box: float = ChromeRhythm.box_h(UiTheme.medium(), LeagueCalendarBoard.DAY_SIZE)
	base = maxf(base, day_box * 2.0 + CELL_GAP)
	return maxf(base, UiChrome.TAP_H + CELL_GAP) if touch else base


static func has_filters(view: Dictionary) -> bool:
	return (view.get("filters", []) as Array).size() > 1


static func chips_top(touch: bool) -> float:
	var base: float = HEADER + (4.0 + UiChrome.TAP_H + 6.0 if touch else 38.0)
	return maxf(base, body_top({}) + 8.0)


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(ChromeRhythm.pitch(22.0, UiTheme.bold(),
		LeagueCalendarBoard.CHIP_SIZE, 8.0), touch)


static func chip_rects(vp: Vector2, view: Dictionary) -> Array:
	var filters: Array = view.get("filters", [])
	var touch := bool(view.get("touch", false))
	var out: Array = []
	if filters.size() <= 1:
		return out
	var gap := 6.0
	var w: float = minf(96.0,
		(vp.x - 48.0 - gap * float(filters.size() - 1)) / float(filters.size()))
	for i in range(filters.size()):
		var row: Dictionary = filters[i]
		out.append({"id": "cal:" + str(row.get("id", "")), "kind": "cal_chip",
			"label": str(row.get("label", "")), "selected": bool(row.get("selected", false)),
			"rect": Rect2(24.0 + float(i) * (w + gap), chips_top(touch), w, chip_h(touch))})
	return out


static func grid_top(touch: bool, filters: bool = false) -> float:
	var out: float = HEADER + 4.0 + UiChrome.TAP_H + 20.0 if touch else HEADER + 50.0
	var door_bottom: float = month_door_rects(Vector2.ZERO, touch)[0].end.y
	var ink_half: float = (WEEKDAY_BAND + ChromeRhythm.box_h(UiTheme.medium(),
		LeagueCalendarBoard.WEEKDAY_SIZE)) * 0.5
	out = maxf(out, door_bottom + 2.0 + ink_half)
	var month_bottom: float = HEADER + 25.0 + ChromeRhythm.descent(UiTheme.bold(), MONTH_SIZE)
	out = maxf(out, month_bottom + 2.0 + WEEKDAY_BAND)
	out = maxf(out, body_top({}) + WEEKDAY_BAND)
	if filters:
		out = maxf(out, chips_top(touch) + chip_h(touch) + WEEKDAY_BAND)
	return out


static func can_advance(state: Dictionary, chosen: String, season: LeagueSeason) -> bool:
	if season == null or season.save == null or season.finishing:
		return false
	if str(state.get("status", "")) == "complete":
		return false
	if int(state.get("total", 0)) - int(state.get("played", 0)) <= 0:
		return false
	var current := str(state.get("date", ""))
	return chosen != "" and current != "" and chosen > current


static func primary_shown(view: Dictionary) -> bool:
	return bool(view.get("can_advance", false)) \
		or bool((view.get("advance", {}) as Dictionary).get("running", false))


static func primary_shift(vp: Vector2, view: Dictionary) -> float:
	if not primary_shown(view):
		return 0.0
	return LeagueExtra.primary_width(vp, 140.0, bool(view.get("touch", false))) + 8.0


static func month_door_rects(vp: Vector2, touch: bool, shift: float = 0.0) -> Array:
	if touch:
		var w: float = UiChrome.TAP_H
		return [Rect2(vp.x - 24.0 - shift - w * 2.0 - 8.0, 6.0, w, w),
			Rect2(vp.x - 24.0 - shift - w, 6.0, w, w)]
	return [Rect2(vp.x - 24.0 - shift - 132.0, 12.0, 28.0, 24.0),
		Rect2(vp.x - 24.0 - shift - 28.0, 12.0, 28.0, 24.0)]


static func body_top(view: Dictionary) -> float:
	var month_px := UiTypography.size(&"body")
	var legend_px := UiTypography.size(&"caption")
	var ink_bottom := HEADER + 25.0 + maxf(UiTheme.bold().get_descent(month_px),
		UiTheme.bold().get_descent(legend_px))
	return ink_bottom + 6.0

var hints := DateHints.new()

var names := InterestNames.new()

var board := LeagueCalendarBoard.new()

var strip := board.results

var touch_mode := false


static func legend_rect(vp: Vector2, view: Dictionary, fonts: Dictionary) -> Dictionary:
	if not _month_has_fixtures(view):
		return {}
	var bold: Font = fonts["bold"]
	var label: String = LeagueMonth.label(str(view.get("month", "")))
	var left: float = 24.0 + UiChrome.text_width(bold, label, MONTH_SIZE) + 12.0
	var right: float = month_door_rects(vp, bool(view.get("touch", false)),
		primary_shift(vp, view))[0].position.x - 12.0
	var room: float = right - left
	for text in [_legend_text(view), LEGEND_SHORT]:
		var width: float = UiChrome.text_width(bold, str(text), LEGEND_SIZE)
		if width <= room:
			var box: float = ChromeRhythm.box_h(bold, LEGEND_SIZE)
			return {"text": str(text), "rect": Rect2(left, HEADER + 25.0 - box, width, box)}
	return {}


static func _legend_text(view: Dictionary) -> String:
	var marks := LeagueCalendarBoard.mark_legend(view.get("days", {}))
	var out: String = LEGEND if marks == "" else "%s%s%s" % [marks, "  ·  ", LEGEND]
	return out


static func _month_has_fixtures(view: Dictionary) -> bool:
	var days: Dictionary = view.get("days", {})
	for date in days:
		if int((days[date] as Dictionary).get("n", 0)) > 0:
			return true
	return false

func layout(vp: Vector2, view: Dictionary) -> Array:
	touch_mode = bool(view.get("touch", false))
	var touch := touch_mode
	var items: Array = []
	var month := str(view.get("month", ""))


	var filtered := has_filters(view)
	for chip in chip_rects(vp, view):
		items.append(chip)
	var top := grid_top(touch, filtered)
	var cw := (vp.x - 48.0) / 7.0
	var ch: float = cell_pitch(vp, touch)
	var count := LeagueMonth.days(month)
	var first := LeagueMonth.first_weekday(month)
	for i in range(count):
		var slot := first + i
		var col := slot % 7
		var row := slot / 7
		var date := "%s-%02d" % [month, i + 1]
		var info: Dictionary = (view.get("days", {}) as Dictionary).get(date, {})
		items.append({
			"id": "day:" + date, "kind": "cell", "date": date, "day": i + 1,
			"info": info, "selected": str(view.get("day", "")) == date,
			"rect": Rect2(24.0 + float(col) * cw, top + float(row) * ch, cw - 2.0, ch - 2.0),
		})
	var rows := int(ceil(float(first + count) / 7.0))
	var y := top + float(rows) * ch + 10.0
	var last_comp := ""
	var place := LeagueReportCompact.grid(vp, touch)
	var cols := int(place["cols"])
	var xs: Array = place["x"]
	var col_w := float(place["w"])
	var comp_doors: Dictionary = view.get("comp_doors", {}) as Dictionary
	var col := 0
	var row_top := y
	var tallest := 0.0
	for fx in view.get("day_fixtures", []):
		var comp := str(fx.get("competition_id", ""))
		var heading := comp != last_comp and (_has_many_comps(view)
			or Friendlies.is_friendly(comp) or LeagueUefa.is_continental(comp))
		if heading:
			if col > 0:
				y = row_top + tallest + 2.0
				col = 0
				tallest = 0.0
			last_comp = comp
			var stage := str(fx.get("stage", ""))
			if _has_many_comps(view) or stage != "" or Friendlies.is_friendly(comp):
				var head := _day_head(comp, fx, touch, comp_doors, y, vp.x - 48.0)
				items.append(head)
				y += (head["rect"] as Rect2).size.y + 2.0 + _home_rise()
				row_top = y
		var h: float = maxf(UiChrome.tap_h(22.0, touch),
			maxf(LeagueBlock.height(fx, true), ResultCard.min_height()))
		h = maxf(h, ChromeRhythm.pitch(22.0, UiTheme.bold(), LeagueReportCompact.NAME_SIZE))
		if col == 0:
			row_top = y
		items.append({"id": "match:" + str(fx["id"]), "kind": "fixture",
			"fixture": fx, "played": str(fx.get("status", "")) == "played",
			"rect": Rect2(float(xs[col]), y, col_w, h)})
		tallest = maxf(tallest, h)
		col += 1
		if col >= cols:
			y = row_top + tallest + 2.0
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + 2.0
	var doors := month_door_rects(vp, touch, primary_shift(vp, view))
	items.append({"id": "month:-1", "kind": "chip", "label": "<", "pinned": true, "rect": doors[0]})
	items.append({"id": "month:1", "kind": "chip", "label": ">", "pinned": true, "rect": doors[1]})
	if primary_shown(view):
		var adv: Dictionary = view.get("advance", {})
		var running := bool(adv.get("running", false))
		items.append({"id": LeagueBusy.ADVANCE, "kind": "button",
			"label": LeagueBusy.advance_label(adv) if running else "ADVANCE TO DATE",
			"primary": true, "pinned": true,
			"disabled": bool(adv.get("stopping", false)),
			"rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	items.append(LeagueExtra.back_item(touch))
	settle(items)
	return items


static func _home_rise() -> float:
	var px := LeagueReportCompact.name_px()
	return maxf(UiTheme.bold().get_ascent(px) - 15.0, 0.0)


static func _day_head(comp: String, fx: Dictionary, touch: bool, comp_doors: Dictionary,
		y: float, width: float) -> Dictionary:
	var door := str(comp_doors.get(comp, ""))
	var head_h := ChromeRhythm.pitch(16.0, UiTheme.bold(), LeagueCalendarBoard.HEAD_SIZE)
	if door != "" and touch:
		head_h = maxf(head_h, UiChrome.TAP_H)
	return {"id": door, "kind": "league_head", "competition": comp,
		"clickable": door != "", "matchday": int(fx.get("matchday", 1)),
		"stage": str(fx.get("stage", "")), "rect": Rect2(24.0, y, width, head_h)}


static func _has_many_comps(view: Dictionary) -> bool:
	var seen := {}
	for fx in view.get("day_fixtures", []):
		seen[str(fx.get("competition_id", ""))] = true
	return seen.size() > 1


func settle(items: Array, _vp: Vector2 = Vector2.ZERO) -> void:
	names.clear()
	board.settle(items)
	var zones := strip.name_zones()
	for zone in zones:
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))
	var doors: Array = EntityLabel.club_doors(zones)
	items.append_array(NameTapFit.fit(doors, items) if touch_mode else doors)


func calendar_layer() -> Control:
	return board


# gd-tools: no cover start

func draw_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, view: Dictionary,
		_hints: DateHints) -> void:
	var caption := str(view.get("advance_notice", ""))
	var adv: Dictionary = view.get("advance", {})
	if bool(adv.get("running", false)):
		if bool(adv.get("stopping", false)):
			caption = "STOPPING AFTER %s" % str(adv.get("current", ""))
		else:
			caption = "%s · %d LEFT" % [str(adv.get("current", "")),
				int(adv.get("remaining", 0))]
	var touch := bool(view.get("touch", false))
	var right: float = LeagueExtra.primary_width(vp, 140.0, touch) + 12.0
	LeagueExtra.header(c, vp, fonts, "CALENDAR", caption, right, true, touch)
	UiChrome.text(c, Vector2(24.0, HEADER + 25.0), LeagueMonth.label(str(view.get("month", ""))),
		MONTH_SIZE, UiChrome.C_TEXT, fonts["bold"])
	var legend := legend_rect(vp, view, fonts)
	if not legend.is_empty():
		var rect: Rect2 = legend["rect"]
		UiChrome.text(c, Vector2(rect.position.x, rect.end.y), str(legend["text"]),
			LEGEND_SIZE, UiChrome.C_DIM, fonts["bold"])

# gd-tools: no cover end
