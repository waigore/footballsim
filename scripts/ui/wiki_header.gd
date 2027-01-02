class_name WikiHeader
extends RefCounted


const HEADER := 168.0

const DOOR_Y := 8.0
const DOOR_W := 104.0
const DESKTOP_DOOR_H := 34.0
const COMPACT_DOOR_Y := 4.0
const COMPACT_DOOR_H := 32.0
const HEAD_PAD := 4.0
const BAND_LEAD := 12.0
const TOP_MIN := 44.0
const BAND_CLEAR := 8.0
const TITLE_SWATCH_BOTTOM := 4.0
const HEAD_BOTTOM_PAD := 14.0
const CRUMB_PILL_H := 24.0
const EYEBROW_ROLE := &"caption"
const TITLE_ROLE := &"display"
const SUB_ROLE := &"meta"
const FULL_ROLE := &"subhead"
const FULL_LANE_PAD := 16.0


static func crumbs_present(screen: Object) -> bool:
	if screen == null or not screen.has_method("crumb_pages"):
		return false
	var trail: Array = screen.crumb_pages()
	return not trail.is_empty()


static func metrics(vp: Vector2, compact: bool, touch: bool, has_strip: bool,
		has_crumbs := false, full_name := "") -> Dictionary:
	var width: float = ResponsiveGrid.usable_width(vp)
	if not compact:
		var bold_font: Font = UiTheme.bold()
		var med_font: Font = UiTheme.medium()
		var door_h: float = UiChrome.TAP_H if touch else DESKTOP_DOOR_H
		var top_end: float = maxf(DOOR_Y + door_h, TOP_MIN)
		var eyebrow_top: float = top_end + BAND_CLEAR
		var eyebrow_y: float = eyebrow_top + ChromeRhythm.ascent(bold_font, EYEBROW_ROLE)
		var eyebrow_bottom: float = eyebrow_y + ChromeRhythm.descent(bold_font, EYEBROW_ROLE)
		var title_top: float = eyebrow_bottom + BAND_CLEAR
		var title_y: float = title_top + ChromeRhythm.ascent(bold_font, TITLE_ROLE)
		var title_bottom: float = maxf(title_y + ChromeRhythm.descent(bold_font, TITLE_ROLE),
			title_y + TITLE_SWATCH_BOTTOM)
		var full_top: float = title_bottom + BAND_CLEAR
		var full_lines := 0
		var full_h := 0.0
		var lane_w: float = maxf(width - FULL_LANE_PAD, 80.0)
		if full_name != "":
			var full_font: Font = UiTypography.font(FULL_ROLE)
			full_lines = WikiWrap.lines(full_font, full_name, FULL_ROLE, lane_w)
			full_h = float(full_lines) * ChromeRhythm.box_h(full_font, FULL_ROLE)
		var sub_top: float = full_top + (full_h + BAND_CLEAR if full_h > 0.0 else 0.0)
		var sub_y: float = sub_top + ChromeRhythm.ascent(med_font, SUB_ROLE)
		var sub_bottom: float = sub_y + ChromeRhythm.descent(med_font, SUB_ROLE)
		var crumb_top: float = sub_bottom + BAND_CLEAR
		var crumb_h: float = WikiHeaderCrumbs.pill_height(CRUMB_PILL_H, touch)
		var content_bottom: float = crumb_top + crumb_h if has_crumbs else sub_bottom
		return {
			"compact": false, "head": maxf(HEADER, ceilf(content_bottom + HEAD_BOTTOM_PAD)),
			"width": width, "door_y": DOOR_Y, "door_h": door_h, "top_end": top_end,
			"eyebrow_top": eyebrow_top, "eyebrow_y": eyebrow_y, "eyebrow_bottom": eyebrow_bottom,
			"title_y": title_y, "title_top": title_top, "title_bottom": title_bottom,
			"full_top": full_top, "full_h": full_h, "full_lines": full_lines, "full_lane": lane_w,
			"sub_top": sub_top, "sub_y": sub_y, "sub_bottom": sub_bottom,
			"crumb_top": crumb_top, "crumb_h": crumb_h, "content_bottom": content_bottom,
			"title": true, "strip_y": 0.0,
		}
	var door_h: float = UiChrome.TAP_H if touch else COMPACT_DOOR_H
	var door_bottom: float = COMPACT_DOOR_Y + door_h
	var strip_y := COMPACT_DOOR_Y if has_strip else 0.0
	return {
		"compact": true, "head": door_bottom + HEAD_PAD, "width": width,
		"door_y": COMPACT_DOOR_Y, "door_h": door_h,
		"title_y": door_bottom - door_h * 0.5 + 5.0, "eyebrow_gap": 0.0, "sub_gap": 0.0,
		"title": false, "strip_y": strip_y,
	}


static func strip_band(vp: Vector2, touch: bool) -> Rect2:
	var door_h: float = UiChrome.TAP_H if touch else COMPACT_DOOR_H
	var left: float = 24.0 + DOOR_W + BAND_LEAD
	if touch:
		var search_door: Rect2 = SearchBand.door_rect(vp)
		if search_door.size.x > 0.0:
			left = maxf(left, search_door.end.x + BAND_LEAD)
	var right: float = vp.x - 68.0 - BAND_LEAD
	return Rect2(left, COMPACT_DOOR_Y, maxf(right - left, 40.0), door_h)


static func body_rect(vp: Vector2, compact: bool, touch := false, has_strip := false,
		nav_h := 0.0, bar_shown := true, has_crumbs := false,
		full_name := "") -> Rect2:
	var m := metrics(vp, compact, touch, has_strip, has_crumbs, full_name)
	var w: float = m["width"]
	var head: float = float(m["head"]) + nav_h
	var safe: float = DisplayCaps.safe_bottom(vp)
	var floor_y: float = StatusBarLayout.content_bottom(vp, safe, UiTheme.medium(), bar_shown)
	if not bar_shown:
		floor_y = ChromeRhythm.usable_bottom(vp, safe)
	return Rect2((vp.x - w) * 0.5, head, w, maxf(floor_y - head, 40.0))


static func compact(screen: WikiScreen) -> bool:
	return HudLayout.is_compact(screen.design_vp())


static func body_for(screen: WikiScreen) -> Rect2:
	var bar_shown: bool = screen.status_bar == null or screen.status_bar.shown()
	return body_rect(screen.design_vp(), compact(screen), screen.touch,
		not screen.strip.chips.is_empty(), WikiNavBand.height(screen), bar_shown,
		crumbs_present(screen), str(screen.page_data.get("full_name", "")))


static func page_column(vp: Vector2) -> Rect2:
	return Rect2(ResponsiveGrid.MARGIN, 0.0, ResponsiveGrid.usable_width(vp), vp.y)


static func reading_left(vp: Vector2, back: Rect2) -> float:
	var left: float = back.end.x + BAND_LEAD
	var door: Rect2 = SearchBand.door_rect(vp)
	if door.size.x > 0.0:
		left = maxf(left, door.end.x + BAND_LEAD)
	return left
