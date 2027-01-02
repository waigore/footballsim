class_name SearchBand
extends RefCounted


const HEADER := LeagueChrome.HEADER
const LANE_GAP := 10.0
const FIELD_W := 320.0
const FIELD_MIN := 190.0
const FIELD_H := 30.0
const FIELD_DROP := 14.0
const TITLE_MIN := 96.0
const TITLE_KEEP := 110.0
const TITLE_KEEP_PX := 16.0
const TITLE_GAP := 12.0
const BAND_TOP := 6.0
const PAD := 6.0
const GAP := 2.0
const CHIP_GAP := 6.0
const CHIP_LIFT := 10.0
const NOTE_H := 34.0
const EDGE := 24.0


static func row_h(touch: bool) -> float:
	return UiChrome.tap_h(34.0, touch)


static func chip_h(touch: bool) -> float:
	return UiChrome.tap_h(24.0, touch)


static func chips_h(touch: bool) -> float:
	return chip_h(touch) + CHIP_LIFT


static func lane_start(vp: Vector2, touch: bool, nav := false) -> float:
	if not touch:
		var left: float = LeagueExtra.back_rect(false).end.x + LANE_GAP
		if nav:
			var desk: Rect2 = LeagueExtra.nav_rect(vp)
			if desk.size.x > 0.0:
				left = maxf(left, desk.end.x + LANE_GAP)
		return left
	var door: Rect2 = door_rect(vp)
	if door == Rect2():
		return LeagueExtra.back_rect(true).end.x + LANE_GAP
	return door.end.x + LANE_GAP


static func door_rect(vp: Vector2, reserve_title: bool = true) -> Rect2:
	return LeagueExtra.search_door_rect(vp, reserve_title)


static func lane_end(vp: Vector2, right: float) -> float:
	return vp.x - EDGE - right - LANE_GAP


static func field_rect(vp: Vector2, touch: bool, right: float, expanded: bool,
		door_w: float = 0.0, nav := false) -> Rect2:
	if touch:
		return Rect2(EDGE, HEADER + BAND_TOP, maxf(vp.x - EDGE * 2.0, 0.0),
			UiChrome.TAP_H) if expanded else Rect2()
	var left: float = lane_start(vp, false, nav)
	var until: float = lane_end(vp, right)
	var room: float = until - left
	if room < FIELD_MIN + TITLE_MIN:
		return Rect2()
	var width: float = minf(FIELD_W, room - TITLE_MIN)
	var x: float = left + (room - width) * 0.5
	var keep: float = LeagueExtra.title_x(vp, false, nav) + title_keep(nav) + TITLE_GAP \
		+ LeagueExtra.CAPTION_MIN + TITLE_GAP
	if x < keep:
		x = minf(keep, until - width)
	return Rect2(x, FIELD_DROP, width, FIELD_H)


static func title_keep(nav: bool) -> float:
	if not nav:
		return TITLE_KEEP
	var scale: float = float(UiTypography.size(LeagueExtra.TITLE_SIZE)) / TITLE_KEEP_PX
	return TITLE_KEEP * maxf(scale, 1.0)


static func field_over_band(vp: Vector2) -> Rect2:
	return Rect2(EDGE, HEADER + BAND_TOP, maxf(vp.x - EDGE * 2.0, 0.0), UiChrome.TAP_H)


static func collapse_door(field: Rect2) -> Rect2:
	if field == Rect2():
		return Rect2()
	return Rect2(field.end.x - UiChrome.TAP_H, field.position.y, UiChrome.TAP_H, field.size.y)


static func list_top(field: Rect2) -> float:
	return field.end.y + 4.0


static func fit_rows(field: Rect2, vp: Vector2, touch: bool, floor_y: float) -> int:
	var room: float = floor_y - 8.0 - list_top(field) - PAD * 2.0 - chips_h(touch)
	var step: float = row_h(touch) + GAP
	var count := int(floor((room + GAP) / maxf(step, 1.0)))
	return clampi(count, 1, EntitySearch.CAP)


static func list_rect(field: Rect2, vp: Vector2, count: int, touch: bool,
		fold: float = -1.0) -> Rect2:
	if field == Rect2() or count <= 0:
		return Rect2()
	var floor_y: float = fold if fold > 0.0 else vp.y
	var shown: int = mini(count, fit_rows(field, vp, touch, floor_y))
	var height: float = PAD * 2.0 + chips_h(touch) + float(shown) * row_h(touch) \
		+ float(maxi(shown - 1, 0)) * GAP
	return Rect2(field.position.x, list_top(field), field.size.x, height)


static func chip_rects(list: Rect2, kinds: Array, touch: bool) -> Array:
	var out: Array = []
	var y: float = list.position.y + PAD
	var span: float = float(maxi(kinds.size(), 1))
	var width: float = (list.size.x - PAD * 2.0 - CHIP_GAP * (span - 1.0)) / span
	width = clampf(width, 32.0, 104.0)
	var x: float = list.position.x + PAD
	for i in range(kinds.size()):
		out.append(Rect2(x, y, width, chip_h(touch)))
		x += width + CHIP_GAP
	return out


static func row_rects(list: Rect2, count: int, touch: bool) -> Array:
	var out: Array = []
	var y: float = list.position.y + PAD + chips_h(touch)
	for i in range(count):
		out.append(Rect2(list.position.x + PAD, y + float(i) * (row_h(touch) + GAP),
			list.size.x - PAD * 2.0, row_h(touch)))
	return out


static func note_rect(list: Rect2, touch: bool) -> Rect2:
	return Rect2(PAD + 8.0, PAD + chips_h(touch),
		maxf(list.size.x - PAD * 2.0 - 16.0, 20.0), NOTE_H)


static func note_height(touch: bool) -> float:
	return PAD * 2.0 + chips_h(touch) + NOTE_H
