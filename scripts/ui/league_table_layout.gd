class_name LeagueTableLayout
extends RefCounted


const COMPACT := "compact"
const FULL := "full"
const FORM := "form"

const CLUB_MIN := 150.0
const TAB_H := 30.0


static func columns(reading: String) -> Array:
	if reading == FORM:
		return LeagueFormColumns.FORM_COLS
	return LeagueColumns.FULL_COLS if reading == FULL else LeagueColumns.COMPACT_COLS


static func min_row(reading: String) -> float:
	if reading == COMPACT:
		return LeagueColumns.min_row(LeagueColumns.COMPACT_COLS)
	if reading == FORM:
		return LeagueFormColumns.min_row()
	return LeagueColumns.full_min_row(CLUB_MIN)


static func places(row: Rect2, reading: String, rows_in: Array = []) -> Dictionary:
	if reading == COMPACT:
		return LeagueColumns.of(row, LeagueColumns.COMPACT_COLS)
	if reading == FORM:
		return LeagueFormColumns.places(row)
	return LeagueColumns.full_of(row, CLUB_MIN, LeagueColumns.widest_club(rows_in))


const TAB_GAP := 8.0
const TAB_CHIP_H := 24.0
const TAB_PAD := 16.0
const TAB_MIN_W := 44.0


static func tabs(comps: Array, current: String, vp: Vector2, scroll := 0.0,
		bring := false) -> Dictionary:
	var view := Rect2(24.0, LeagueTableChrome.header_h(vp) + 2.0,
		maxf(vp.x - 48.0, 1.0), TAB_CHIP_H)
	var blank := {"items": [], "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
		"content": 0.0, "cue_left": false, "cue_right": false}
	if comps.size() <= 1:
		return blank
	var specs: Array = []
	for comp in comps:
		var row: Dictionary = comp
		var cid := str(row.get("id", ""))
		specs.append({"id": cid, "code": LeagueCompetitionLabels.competition_code(row),
			"name": str(row.get("name", row.get("short", cid)))})
	var n := float(maxi(specs.size(), 1))
	var equal: float = (view.size.x - TAB_GAP * (n - 1.0)) / n
	var widths: Array = []
	var total := TAB_GAP * (n - 1.0)
	for spec in specs:
		var need: float = ChromeRhythm.width(UiTheme.bold(), str(spec["code"]),
			PinnedStrip.SWITCH_SIZE) + TAB_PAD
		var w: float = maxf(equal, maxf(need, TAB_MIN_W))
		w = ceilf(w * 4.0) / 4.0
		widths.append(w)
		total += w
	var max_scroll: float = maxf(total - view.size.x, 0.0)
	var at: float = clampf(scroll, 0.0, max_scroll)
	if bring:
		var selected := 0
		for i in range(specs.size()):
			if str(specs[i]["id"]) == current:
				selected = i
		var left := 0.0
		for i in range(selected):
			left += float(widths[i]) + TAB_GAP
		var right: float = left + float(widths[selected])
		if left < at:
			at = left
		elif right > at + view.size.x:
			at = right - view.size.x
		at = clampf(at, 0.0, max_scroll)
	var items: Array = [{"id": "", "kind": "band", "pinned": true,
		"rect": Rect2(0.0, view.position.y, vp.x, TAB_CHIP_H), "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}]
	var x: float = view.position.x - at
	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		items.append({"id": "tbl:league:" + str(spec["id"]), "kind": "choice",
			"label": str(spec["code"]), "hint": str(spec["name"]),
			"selected": str(spec["id"]) == current, "pinned": true, "in_band": true,
			"clip": view, "rect": Rect2(x, view.position.y, float(widths[i]), TAB_CHIP_H)})
		x += float(widths[i]) + TAB_GAP
	return {"items": items, "scroll": at, "max_scroll": max_scroll, "view": view,
		"content": total, "cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5}


static func current_tab(comps: Array, league_tab: String) -> String:
	for comp in comps:
		if str((comp as Dictionary).get("id", "")) == league_tab:
			return league_tab
	return str((comps[0] as Dictionary).get("id", "")) if not comps.is_empty() else ""


static func mode_row_h(touch: bool) -> float:
	return UiChrome.tap_h(LeagueChrome.BAR_H - 14.0, touch)


static func mode_bar(reading: String, vp: Vector2, touch: bool,
		bar_shown := true) -> Array:
	var safe: float = DisplayCaps.safe_bottom(vp)
	var floor_y: float = ChromeRhythm.usable_bottom(vp, safe)
	if bar_shown:
		floor_y = StatusBarLayout.bar_rect(vp, safe, UiTheme.medium()).position.y \
			- ChromeRhythm.CLEAR
	var bar_h := mode_row_h(touch)
	var bar_top := floor_y - bar_h
	return [
		{"id": "tbl:mode:" + COMPACT, "kind": "button", "label": "COMPACT",
			"pinned": true, "primary": reading == COMPACT,
			"rect": Rect2(24.0, bar_top, 104.0, bar_h)},
		{"id": "tbl:mode:" + FULL, "kind": "button", "label": "FULL",
			"pinned": true, "primary": reading == FULL,
			"rect": Rect2(134.0, bar_top, 78.0, bar_h)},
		{"id": "tbl:mode:" + FORM, "kind": "button", "label": "FORM",
			"pinned": true, "primary": reading == FORM,
			"rect": Rect2(218.0, bar_top, 62.0, bar_h)},
	]


static func form_caption(places: Dictionary, row_w: float, top: float) -> Dictionary:
	return {"id": "", "kind": "caption", "label": LeagueFormColumns.FORM_CAPTION,
		"sticky": true,
		"right": float((places["cols"] as Array)[0]["right"]),
		"rect": Rect2(float(places["club_x"]) - 2.0, top, row_w, LeagueFormColumns.CAPTION_H)}


static func rows(rows_in: Array, places: Dictionary, interest: Dictionary, view: Dictionary,
		top: float, row_h: float, row_w: float, divider_after: int = -1,
		divider_h: float = 0.0, divider_label: String = "", divider_locked: bool = false,
		full: bool = false, dividers: Array = [], zones: Dictionary = {},
		markers: Dictionary = {}) -> Array:
	var marks: Array = dividers.duplicate()
	if marks.is_empty() and divider_after >= 0 and divider_h > 0.0:
		marks.append({
			"after": divider_after, "height": divider_h, "label": divider_label,
			"locked": divider_locked,
		})
	var items: Array = []
	for i in range(rows_in.size()):
		var shift := 0.0
		for mark in marks:
			if int((mark as Dictionary).get("after", -1)) >= 0 \
					and i >= int((mark as Dictionary)["after"]):
				shift += float((mark as Dictionary).get("height", 0.0))
		for mark in marks:
			var after := int((mark as Dictionary).get("after", -1))
			var height := float((mark as Dictionary).get("height", 0.0))
			if i != after or height <= 0.0:
				continue
			items.append({
				"id": "table:split:%d" % after, "kind": "divider",
				"label": str((mark as Dictionary).get("label", "")),
				"locked": bool((mark as Dictionary).get("locked", false)),
				"rect": Rect2(24.0, top + shift - height + float(i) * row_h, row_w, height),
			})
		var club_id := str(rows_in[i]["club_id"])
		var zone := str(zones[club_id]) if zones.has(club_id) \
			else LeagueTableChrome.zone_for(rows_in[i], view.get("rules", {}),
				str(view.get("league_tab", "")))
		items.append({
			"id": "club:" + club_id, "kind": "table_row", "row": rows_in[i],
			"zebra": full and i % 2 == 1,
			"flag": EntityLabel.club_flag(club_id),
			"zone": zone,
			"marker": str(markers.get(club_id, "")),
			"rect": Rect2(24.0, top + shift + float(i) * row_h, row_w, row_h - 1.0),
			"places": places,
			"interested": interest.has(club_id),
			"form": (rows_in[i] as Dictionary).get("form", []),
		})
	return items
