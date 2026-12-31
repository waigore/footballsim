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
const NARROW_VP := 620.0
const FILTER_GAP := 6.0
const FILTER_IDS := ["all", "full", "fast"]
const HEADER_ACTION_W := 96.0
const HEADER_ACTION_GAP := 8.0
const HEADER_ACTION_MIN := 44.0
const HEADER_EDGE := 24.0


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(TAB_CHIP_H, touch)


static func strip_h(vp: Vector2, has_fast: bool, touch: bool) -> float:
	return maxf(TAB_H, chip_h(touch)) + filter_h(vp, has_fast, touch)


static func header_actions(vp: Vector2, touch: bool, has_finals: bool) -> Dictionary:
	var count := 3 if has_finals else 2
	var right: float = vp.x - HEADER_EDGE
	var guard := 0.0
	if touch:
		guard = LeagueExtra.back_rect(true).end.x
		var nav: Rect2 = LeagueExtra.nav_rect(vp)
		if nav.size.x > 0.0:
			guard = maxf(guard, nav.end.x)
		var search: Rect2 = LeagueExtra.search_door_rect(vp)
		if search.size.x > 0.0:
			guard = maxf(guard, search.end.x)
		guard += HEADER_ACTION_GAP
	var width := HEADER_ACTION_W
	if guard > 0.0:
		var room: float = right - guard
		var fit: float = (room - HEADER_ACTION_GAP * float(count - 1)) / float(count)
		width = clampf(fit, HEADER_ACTION_MIN, HEADER_ACTION_W)
	var total: float = width * float(count) + HEADER_ACTION_GAP * float(count - 1)
	var left: float = maxf(right - total, guard)
	var y: float = LeagueExtra.back_rect(touch).position.y
	var h: float = LeagueExtra.back_rect(touch).size.y
	var rules := Rect2(left + total - width, y, width, h)
	var detail := Rect2(rules.position.x - HEADER_ACTION_GAP - width, y, width, h)
	var finals := Rect2(detail.position.x - HEADER_ACTION_GAP - width, y, width, h)
	return {"rules": rules, "detail": detail, "finals": finals}


static func has_fast(comps: Array) -> bool:
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			return true
	return false


static func counts(comps: Array) -> Dictionary:
	var full_n := 0
	var fast_n := 0
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			fast_n += 1
		else:
			full_n += 1
	return {"full": full_n, "fast": fast_n, "total": comps.size()}


static func visible_comps(comps: Array, filter: String) -> Array:
	var full_rows: Array = []
	var fast_rows: Array = []
	for comp in comps:
		if str((comp as Dictionary).get("detail", "")) == "fast":
			fast_rows.append(comp)
		else:
			full_rows.append(comp)
	if filter == "fast":
		return fast_rows
	if filter == "full":
		return full_rows
	var out: Array = full_rows.duplicate()
	out.append_array(fast_rows)
	return out


static func filter_h(vp: Vector2, has_fast: bool, touch: bool) -> float:
	if not has_fast or vp.x >= NARROW_VP:
		return 0.0
	return UiChrome.tap_h(TAB_CHIP_H, touch) + FILTER_GAP


static func _filter_items(stats: Dictionary, filter: String, touch: bool, narrow: bool,
		y: float) -> Dictionary:
	var items: Array = []
	var ch: float = chip_h(touch)
	var x := 24.0
	var chips_w := 0.0
	for fid in FILTER_IDS:
		var text := "ALL"
		if fid == "full":
			text = "FULL (%d)" % int(stats["full"])
		elif fid == "fast":
			text = "FAST (%d)" % int(stats["fast"])
		var w: float = maxf(ChromeRhythm.width(UiTheme.bold(), text,
			PinnedStrip.SWITCH_SIZE) + TAB_PAD, TAB_MIN_W)
		var chosen: bool = (filter == "" or filter == "all") if fid == "all" else filter == fid
		items.append({"id": "tbl:filter:" + fid, "kind": "choice", "label": text,
			"hint": "filter competition tabs", "selected": chosen, "pinned": true,
			"rect": Rect2(x, y, w, ch)})
		x += w + FILTER_GAP
		chips_w = x - 24.0
	var top: float = y + (ch + FILTER_GAP if narrow else 0.0)
	return {"items": items, "chips_w": chips_w, "top": top}


static func tabs(comps: Array, current: String, vp: Vector2, scroll := 0.0,
		bring := false, filter := "", touch := false) -> Dictionary:
	var blank := {"items": [], "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
		"content": 0.0, "cue_left": false, "cue_right": false}
	var stats := counts(comps)
	var has_f := int(stats["fast"]) > 0
	if comps.is_empty() or (comps.size() <= 1 and not has_f):
		return blank
	var ordered := visible_comps(comps, filter)
	if ordered.is_empty():
		ordered = visible_comps(comps, "")
	var narrow := vp.x < NARROW_VP
	var ch: float = chip_h(touch)
	var top := LeagueTableChrome.header_h(vp) + 2.0
	var items: Array = []
	var chips_w := 0.0
	if has_f:
		var built := _filter_items(stats, filter, touch, narrow, top)
		items.append_array(built["items"])
		chips_w = float(built["chips_w"])
		top = float(built["top"])
	var view_x: float = 24.0 if narrow else 24.0 + chips_w
	var view := Rect2(view_x, top, maxf(vp.x - 24.0 - view_x, 1.0), ch)
	if ordered.size() <= 1:
		return {"items": items, "scroll": 0.0, "max_scroll": 0.0, "view": Rect2(),
			"content": 0.0, "cue_left": false, "cue_right": false}
	var specs: Array = []
	for comp in ordered:
		var row: Dictionary = comp
		var cid := str(row.get("id", ""))
		var fast := str(row.get("detail", "")) == "fast"
		var code := LeagueCompetitionLabels.competition_code(row)
		specs.append({"id": cid, "code": code,
			"label": code + (" · FAST" if fast else ""), "fast": fast,
			"name": str(row.get("name", row.get("short", cid)))})
	var n := float(maxi(specs.size(), 1))
	var equal: float = (view.size.x - TAB_GAP * (n - 1.0)) / n
	var widths: Array = []
	var total := TAB_GAP * (n - 1.0)
	for spec in specs:
		var need: float = ChromeRhythm.width(UiTheme.bold(), str(spec["label"]),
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
	items.append({"id": "", "kind": "band", "pinned": true,
		"rect": Rect2(0.0, view.position.y, vp.x, ch), "view": view,
		"cue_left": at > 0.5, "cue_right": at < max_scroll - 0.5})
	var x: float = view.position.x - at
	for i in range(specs.size()):
		var spec: Dictionary = specs[i]
		items.append({"id": "tbl:league:" + str(spec["id"]), "kind": "choice",
			"label": str(spec["label"]), "hint": str(spec["name"]),
			"fast": bool(spec["fast"]),
			"selected": str(spec["id"]) == current, "pinned": true, "in_band": true,
			"clip": view, "rect": Rect2(x, view.position.y, float(widths[i]), ch)})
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
