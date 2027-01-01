class_name LeagueTableLayout
extends RefCounted


const COMPACT := "compact"
const FULL := "full"
const FORM := "form"

const CLUB_MIN := 150.0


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
