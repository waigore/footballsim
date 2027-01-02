class_name LeagueSheet
extends RefCounted


const ROW_H := LeagueChrome.ROW_H
const ROW_GAP := LeagueChrome.ROW_GAP
const BAR_H := LeagueChrome.BAR_H
const HEADER := LeagueChrome.HEADER


const HUB_TITLE := "Today's Fixtures"
const DRIFT_LINE := 16.0
const DISMISS_W := 120.0

var cache := {}


var hints := DateHints.new()


var names := InterestNames.new()

var plan := LeaguePlanSheet.new()


var strip := PlanRowStrip.new()

var filter_band := Rect2()
var filter_max := 0.0


func _init() -> void:

	plan.names = names

static func zone_color(band: String) -> Color:
	return LeagueChrome.zone_color(band)

static func compact(vp: Vector2) -> bool:
	return LeagueChrome.compact(vp)

static func watch_pending(plan_state: Array) -> bool:
	return LeagueChrome.watch_pending(plan_state)


static func body_hint(state: Dictionary) -> String:
	var notice := str(state.get("suggest_notice", ""))
	if notice != "":
		return notice
	var plan: Array = state.get("plan", [])
	if watch_pending(plan) or watch_pending(state.get("pending", [])):
		return "CONTINUE OPENS THE NEXT WATCH"
	return ""


static func hub_caption(state: Dictionary) -> String:
	var notice := str(state.get("schedule_notice", ""))
	if notice != "":
		return notice
	var date := str(state.get("date", ""))
	var label: String = FixtureCalendar.day_label(date) if date != "" else str(state.get("day", ""))
	var caption := ""
	if label != "":
		caption = label + " · "
	caption += "%d OF %d PLAYED" % [int(state.get("played", 0)), int(state.get("total", 0))]
	if bool(state.get("settling", false)):
		caption += " · FINISHING THE WATCHED MATCH"
	return caption


static func interest_view(state: Dictionary) -> Dictionary:
	return LeagueInterestMark.set_of(state.get("interests", []))


static func drift_line() -> float:
	var font := UiTypography.font(&"label")
	var px := UiTypography.size(&"label")
	return maxf(DRIFT_LINE, maxf(font.get_height(px),
		ChromeRhythm.box_h(font, &"label")) + 4.0)


func _plan_lane(vp: Vector2, touch := false, can_suggest := false) -> Dictionary:
	var top: float = HEADER + (14.0 if not compact(vp) else 8.0)
	var suggest_h: float = UiChrome.tap_h(maxf(20.0,
		ChromeRhythm.box_h(UiTheme.bold(), &"caption") + 4.0), touch)
	var drop: float = 24.0
	if touch:
		drop = 24.0 + suggest_h + 8.0 if can_suggest else 16.0
	return {"left": 24.0, "right": vp.x - 24.0, "top": top + drop, "chrome_top": top,
		"suggest_h": suggest_h}


func hub_layout(vp: Vector2, state: Dictionary) -> Array:
	var touch := bool(state.get("touch", false))
	var can_suggest := bool(state.get("can_suggest", false))
	var full_plan: Array = state.get("plan", [])
	var flags := LeagueHubFilters.flags(state, full_plan)
	var filter_top := HEADER
	if touch:
		filter_top = maxf(HEADER, SearchBand.field_over_band(vp).end.y)
	var built: Dictionary = LeagueHubFilters.strip(vp, flags, full_plan, touch, filter_top,
		float(state.get("hub_scroll", 0.0)))
	var chips: Array = built.get("items", [])
	var shown: Array = LeagueHubFilters.shown(full_plan, flags)
	var filtered := LeagueHubFilters.filtered(flags) and not full_plan.is_empty()
	var offset: float = LeagueHubFilters.strip_height(touch) if not chips.is_empty() else 0.0
	filter_band = built.get("view", Rect2()) if not chips.is_empty() else Rect2()
	filter_max = float(built.get("max_scroll", 0.0))
	var content_top: float = filter_top + offset
	var drift := drift_items(str(state.get("drift_notice", "")), vp, content_top, touch)
	if not drift.is_empty():
		content_top += drift_height(touch)
	var hint_line := drift_line()
	var summary_h := hint_line if filtered else 0.0
	var lane := _plan_lane(vp, touch, can_suggest)
	var rows_top: float = content_top + (float(lane["top"]) - HEADER) + summary_h
	var items: Array = []
	items.append_array(chips)
	items.append_array(drift)
	var headlines: Dictionary = HeadlineStrip.layout(vp, state.get("storylines", {}), rows_top,
		touch, true, interest_view(state))
	items.append_array(headlines.get("items", []))
	rows_top = float(headlines.get("next_y", rows_top))
	items.append_array(LeaguePlanSheet.layout(shown, interest_view(state),
		float(lane["left"]), float(lane["right"]), rows_top, touch, vp))
	if can_suggest:
		var left_w: float = float(lane["right"]) - 24.0
		var suggest_y: float = content_top + (float(lane["chrome_top"]) - HEADER) + 2.0
		var suggest_rect := Rect2(24.0 + left_w - 150.0, suggest_y, 150.0,
			float(lane["suggest_h"]))
		if touch:
			suggest_rect = Rect2(24.0, content_top + 24.0 + summary_h, vp.x - 48.0,
				float(lane["suggest_h"]))
		items.append({"id": "suggest", "kind": "chip", "label": "SUGGEST WATCHES",
			"rect": suggest_rect})


	items.append(LeagueExtra.back_item(touch))
	items.append({"id": "continue", "kind": "button", "label": "CONTINUE", "primary": true,
		"pinned": true, "rect": LeagueExtra.primary_rect(vp, 140.0, touch)})
	var hint := body_hint(state)
	items.append({"id": "", "kind": "hint", "label": hint,
		"rect": Rect2(24.0, content_top + 4.0, vp.x - 48.0, hint_line)})
	if filtered:
		items.append({"id": "", "kind": "hint",
			"label": LeagueHubFilters.summary(shown.size(), full_plan.size()),
			"rect": Rect2(24.0, content_top + 4.0 + hint_line, vp.x - 48.0, hint_line)})
	if shown.is_empty():
		var label := "No fixtures match these filters." if not full_plan.is_empty() \
			else "No fixtures on this day — CONTINUE moves the clock."
		var empty_h := maxf(18.0, ChromeRhythm.box_h(UiTheme.medium(), &"meta") + 4.0)
		items.append({"id": "", "kind": "empty", "label": label,
			"rect": Rect2(24.0, rows_top, vp.x - 48.0, empty_h)})
	return items


static func drift_height(touch: bool) -> float:
	return maxf(drift_line() * 2.0, UiChrome.tap_h(28.0, touch)) + 14.0


static func drift_items(notice: String, vp: Vector2, top: float, touch: bool) -> Array:
	var out: Array = []
	if notice == "":
		return out
	var w: float = vp.x - 48.0 - DISMISS_W - 12.0
	var lines := notice.split(". ", true, 1)
	var line_h := drift_line()
	out.append({"id": "", "kind": "hint", "label": "i  " + str(lines[0]) + ("." if lines.size() > 1 else ""),
		"rect": Rect2(24.0, top + 6.0, w, line_h)})
	if lines.size() > 1:
		out.append({"id": "", "kind": "hint", "label": "   " + str(lines[1]),
			"rect": Rect2(24.0, top + 6.0 + line_h, w, line_h)})
	var chip_h: float = UiChrome.tap_h(28.0, touch)
	out.append({"id": "drift:dismiss", "kind": "chip", "label": "DISMISS  ×",
		"text_size": ChipPill.READ_SIZE,
		"rect": Rect2(vp.x - 24.0 - DISMISS_W, top + 4.0, DISMISS_W, chip_h)})
	return out


func settle(items: Array, _vp: Vector2) -> void:
	names.clear()
	for zone in strip.name_zones():
		names.add(zone["rect"] as Rect2, str(zone["club_id"]))

# gd-tools: no cover start

func draw_hub_chrome(c: CanvasItem, vp: Vector2, fonts: Dictionary, state: Dictionary,
		hints_out: DateHints) -> void:
	var date := str(state.get("date", ""))
	var label: String = FixtureCalendar.day_label(date) if date != "" else str(state.get("day", ""))
	var caption := hub_caption(state)
	var bold: Font = fonts["bold"]


	var touch := bool(state.get("touch", false))
	var right: float = LeagueExtra.primary_rect(vp, 140.0, touch).size.x + 12.0
	var band := LeagueExtra.header(c, vp, fonts, HUB_TITLE, caption, right, false,
		bool(state.get("touch", false)))
	if date != "" and str(band["caption"]) != "":
		var rect: Rect2 = band["caption_rect"]
		hints_out.add(Rect2(rect.position.x, 24.0, DateHints.width(bold, label, &"caption"), 14.0), date)

# gd-tools: no cover end
