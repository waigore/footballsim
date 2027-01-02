class_name LeagueExtra
extends RefCounted


const HEADER := 58.0
const ROW_H := 34.0
const GAP := 6.0
const FIELD_H := 38.0


const TITLE_X := 136.0
const TITLE_SIZE := &"title"
const CAPTION_SIZE := &"caption"


const CAPTION_MIN := 140.0

const NAV_DOOR := 44.0
const NAV_W := 76.0
const NAV_GAP := 8.0
const NAV_LANE := 12.0
const TOUCH_PRIMARY_W := 96.0
const TOUCH_TIGHT_W := 560.0
const TITLE_FLOOR := 40.0
const PRIMARY_GAP := 12.0

const EDGE := 24.0
const SEARCH_GAP := 10.0
const SEARCH_TITLE_MIN := 96.0

static var header_cache := {}

static var band_field := Rect2()
static var band_door := Rect2()

static var band_lanes: Callable = Callable()
static var caption_seen := ""


static func reserve(lanes: Callable) -> void:
	band_lanes = lanes


static func release() -> void:
	band_lanes = Callable()
	band_field = Rect2()
	band_door = Rect2()


static func settle_lanes(vp: Vector2, touch: bool, right: float) -> void:
	if not band_lanes.is_valid():
		band_field = Rect2()
		band_door = Rect2()
		return
	var pair: Array = band_lanes.call(vp, touch, right)
	band_field = pair[0] if pair.size() > 0 else Rect2()
	band_door = pair[1] if pair.size() > 1 else Rect2()


static func back_rect(touch := false) -> Rect2:
	if touch:
		return Rect2(24.0, 6.0, 96.0, UiChrome.TAP_H)
	return Rect2(24.0, 12.0, 96.0, 32.0)


static func nav_rect(vp: Vector2, touch := false) -> Rect2:
	var back: Rect2 = back_rect(touch)
	var width: float = NAV_DOOR if touch else NAV_W
	var lane_end: float = vp.x - 24.0 - primary_width(vp, 140.0, touch)
	if back.end.x + NAV_GAP + width + NAV_GAP > lane_end:
		return Rect2()
	return Rect2(back.end.x + NAV_GAP, back.position.y, width, back.size.y)


static func search_door_rect(vp: Vector2, reserve_title: bool = true) -> Rect2:
	var until: float = vp.x - EDGE - primary_width(vp, 140.0, true) - SEARCH_GAP
	var left: float = back_rect(true).end.x + SEARCH_GAP
	var nav: Rect2 = nav_rect(vp, true)
	if nav.size.x > 0.0:
		left = maxf(left, nav.end.x + SEARCH_GAP)
	var rect := Rect2(left, back_rect(true).position.y, NAV_DOOR, UiChrome.TAP_H)
	var needed: float = SEARCH_TITLE_MIN if reserve_title else 0.0
	if rect.end.x + needed > until:
		return Rect2()
	return rect


static func title_x(vp: Vector2, touch := false, nav := true) -> float:
	if not touch:
		if not nav:
			return TITLE_X
		var desk: Rect2 = nav_rect(vp)
		if desk.size.x <= 0.0:
			return TITLE_X
		return desk.end.x + NAV_LANE
	var left: float = TITLE_X
	if nav:
		var door: Rect2 = nav_rect(vp, true)
		if door.size.x > 0.0:
			left = door.end.x + NAV_LANE
	var search: Rect2 = search_door_rect(vp, false)
	if search.size.x > 0.0:
		left = maxf(left, search.end.x + NAV_LANE)
	return left


static func back_item(touch := false) -> Dictionary:
	return {"id": "back", "kind": "button", "label": "BACK", "pinned": true,
		"rect": back_rect(touch)}


static func primary_width(vp: Vector2, width: float, touch: bool) -> float:
	if touch and vp.x < TOUCH_TIGHT_W:
		return minf(width, TOUCH_PRIMARY_W)
	return width


static func primary_rect(vp: Vector2, width: float = 140.0, touch := false) -> Rect2:
	var w: float = primary_width(vp, width, touch)
	if touch:
		return Rect2(vp.x - 24.0 - w, 6.0, w, UiChrome.TAP_H)
	return Rect2(vp.x - 24.0 - w, 12.0, w, 32.0)


static func primary_right(vp: Vector2, width: float = 140.0, touch := false) -> float:
	return primary_width(vp, width, touch) + PRIMARY_GAP


static func row_h(touch: bool) -> float:
	return UiChrome.tap_h(ROW_H, touch)


static func header_band(vp: Vector2, bold: Font, title: String, caption: String = "",
		right: float = 0.0, caps: bool = true, touch: bool = false,
		nav: bool = true) -> Dictionary:
	var lane_end: float = vp.x - 24.0 - right
	var label: String = title.to_upper() if caps else title
	var left: float = title_x(vp, touch, nav)
	var room: float = lane_end - left
	var floor_w: float = TITLE_FLOOR if touch else 0.0
	var shown: String = "" if room <= 0.0 or room < floor_w \
		else LeagueColumns.fit_name(label, bold, TITLE_SIZE, room)
	var title_w: float = UiChrome.text_width(bold, shown, TITLE_SIZE)
	var title_top: float = 36.0 - ChromeRhythm.ascent(bold, TITLE_SIZE)
	var out := {"title": shown, "title_rect": Rect2(left, title_top, title_w,
		ChromeRhythm.box_h(bold, TITLE_SIZE)), "caption": "", "caption_rect": Rect2()}
	if caption == "":
		return out


	var space: float = lane_end - (left + title_w + 12.0)
	if space < CAPTION_MIN:
		return out
	var fit: String = LeagueColumns.fit_name(caption, bold, CAPTION_SIZE, space)
	var caption_w: float = UiChrome.text_width(bold, fit, CAPTION_SIZE)
	out["caption"] = fit
	out["caption_rect"] = Rect2(lane_end - caption_w, 34.0 - ChromeRhythm.ascent(bold, CAPTION_SIZE),
		caption_w, ChromeRhythm.box_h(bold, CAPTION_SIZE))
	return out


static func header(c: CanvasItem, vp: Vector2, fonts: Dictionary, title: String,
		caption: String = "", right: float = 0.0, caps: bool = true,
		touch: bool = false, nav: bool = true,
		hairline_y: float = HEADER - 8.0) -> Dictionary:
	var bold: Font = fonts["bold"]
	var rect := back_rect(touch)
	UiChrome.panel(c, header_cache, rect, UiChrome.C_PANEL_LIGHT, 7)
	UiChrome.text_c(c, rect.get_center().x, rect.position.y + rect.size.y * 0.5 + 5.0,
		"BACK", &"meta", UiChrome.C_TEXT, bold)
	settle_lanes(vp, touch, right)
	var band: Dictionary = header_band(vp, bold, title, caption, right, caps, touch, nav)
	if band_field != Rect2() or band_door != Rect2():
		band = search_lanes(vp, bold, title, caption, right, touch, nav)
	caption_seen = caption if caption != "" and str(band["caption"]) == caption else ""
	var title_rect: Rect2 = band["title_rect"]
	UiChrome.text(c, Vector2(title_rect.position.x, 36.0), str(band["title"]), TITLE_SIZE,
		UiChrome.C_GOLD, bold)
	if str(band["caption"]) != "":
		var strip: Rect2 = band["caption_rect"]
		UiChrome.text_r(c, strip.end.x, 34.0, str(band["caption"]), CAPTION_SIZE,
			UiChrome.C_DIM, bold)
	hairline(c, vp, hairline_y)
	return band


static func search_lanes(vp: Vector2, bold: Font, title: String, caption: String,
		right: float, touch: bool, nav: bool) -> Dictionary:
	var lane_left: float = title_x(vp, touch, nav)
	var lane_end: float = vp.x - 24.0 - right
	var title_end: float = lane_end
	if not touch and band_field != Rect2():
		title_end = band_field.position.x - 12.0
	var label: String = title.to_upper()
	var room: float = title_end - lane_left
	var shown: String = ""
	if room > TITLE_FLOOR:
		shown = LeagueColumns.fit_name(label, bold, TITLE_SIZE, room)
	var title_w: float = UiChrome.text_width(bold, shown, TITLE_SIZE)
	var title_top: float = 36.0 - ChromeRhythm.ascent(bold, TITLE_SIZE)
	var out := {"title": shown, "title_rect": Rect2(lane_left, title_top, title_w,
		ChromeRhythm.box_h(bold, TITLE_SIZE)), "caption": "", "caption_rect": Rect2()}
	var space: float = title_end - (lane_left + title_w + 12.0)
	if caption == "" or space < CAPTION_MIN:
		return out
	var fit: String = LeagueColumns.fit_name(caption, bold, CAPTION_SIZE, space)
	out["caption"] = fit
	var caption_w: float = UiChrome.text_width(bold, fit, CAPTION_SIZE)
	out["caption_rect"] = Rect2(title_end - caption_w, 34.0 - ChromeRhythm.ascent(bold,
		CAPTION_SIZE), caption_w, ChromeRhythm.box_h(bold, CAPTION_SIZE))
	return out


static func hairline(c: CanvasItem, vp: Vector2, y: float = HEADER - 8.0) -> void:
	if c is LeagueChromeView:
		(c as LeagueChromeView).rect(Rect2(24.0, y, vp.x - 48.0, 1.0),
			Color(1, 1, 1, 0.08))


static func league_head_text(competition_id: String, matchday: int,
		stage: String = "") -> String:
	var name: String = PLRepository.shared().competition_name(competition_id)
	var parts := PackedStringArray()
	var round := MatchBilling.matchday_label(matchday)
	if Friendlies.is_friendly(competition_id):
		round = Friendlies.round_name(competition_id, stage)
		if round != "":
			round = round.to_upper()
	elif LeagueUefa.is_continental(competition_id):
		parts.append(LeagueContinental.night_label(competition_id))
		round = LeagueEurope.badge(stage)
	elif LeagueCup.is_cup(competition_id):
		round = LeagueCupView.stage_name(competition_id, stage)
	parts.append(name)
	if round != "":
		parts.append(round)
	var shown := PackedStringArray()
	for part in parts:
		var text := str(part).strip_edges()
		if text != "":
			shown.append(text)
	return "  ·  ".join(shown)


static func distinct_competitions(fixtures: Array) -> int:
	var ids := {}
	for fx in fixtures:
		ids[str(fx.get("competition_id", ""))] = true
	return ids.size()
