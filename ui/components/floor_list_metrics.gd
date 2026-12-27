class_name FloorListMetrics
extends RefCounted


const ROW_H := 30.0
const PAD := 5.0
const GAP := 2.0
const EDGE_INSET := 8.0
const TOP_FLOOR := LeagueChrome.HEADER
const VISIBLE_CAP := 5


static func row_h(touch_rows: bool) -> float:
	return UiChrome.tap_h(ROW_H, touch_rows)


static func height_for(rows: int, touch_rows: bool = false) -> float:
	return PAD * 2.0 + float(rows) * row_h(touch_rows) + float(maxi(rows - 1, 0)) * GAP


static func place_for(anchor: Rect2, vp: Vector2, fold: float, count: int,
		touch_rows: bool, cap: int = VISIBLE_CAP) -> Rect2:
	var height := height_for(mini(cap, count), touch_rows)
	var left := clampf(anchor.position.x, EDGE_INSET,
		maxf(EDGE_INSET, vp.x - anchor.size.x - EDGE_INSET))
	var below: float = anchor.end.y + GAP
	var above: float = anchor.position.y - GAP - height
	var fits := below + height <= fold - EDGE_INSET
	var top := below if fits else above
	var lowest: float = maxf(minf(fold, vp.y) - EDGE_INSET - height, TOP_FLOOR)
	return Rect2(Vector2(left, clampf(top, TOP_FLOOR, lowest)), Vector2(anchor.size.x, height))


static func cap_below(anchor: Rect2, vp: Vector2, fold: float, count: int,
		touch_rows: bool, cap: int = VISIBLE_CAP) -> int:
	var limit := mini(cap, count)
	if limit <= 0:
		return 0
	var room := maxf(fold - EDGE_INSET - (anchor.end.y + GAP), 0.0)
	var step := row_h(touch_rows) + GAP
	var fit := 0 if room < PAD * 2.0 + row_h(touch_rows) \
		else int(floor((room - PAD * 2.0 + GAP) / step))
	return clampi(mini(fit, limit), 1, limit)


static func place_below(anchor: Rect2, vp: Vector2, fold: float, count: int,
		touch_rows: bool, cap: int, rows: int = -1) -> Rect2:
	var shown := cap_below(anchor, vp, fold, count, touch_rows, cap) if rows < 0 else rows
	var height := height_for(shown, touch_rows)
	var left := clampf(anchor.position.x, EDGE_INSET,
		maxf(EDGE_INSET, vp.x - anchor.size.x - EDGE_INSET))
	var top: float = minf(anchor.end.y + GAP,
		maxf(TOP_FLOOR, minf(fold, vp.y) - EDGE_INSET - height))
	return Rect2(Vector2(left, top), Vector2(anchor.size.x, height))


static func max_scroll(count: int, visible: int, touch_rows: bool) -> float:
	var over := count - visible
	if over <= 0:
		return 0.0
	return float(over) * (row_h(touch_rows) + GAP)


static func scroll_for(at: int, count: int, visible: int, touch_rows: bool) -> float:
	var step := row_h(touch_rows) + GAP
	var room := height_for(visible, touch_rows) - PAD * 2.0
	var top := float(at) * step
	var limit := max_scroll(count, visible, touch_rows)
	if top + row_h(touch_rows) > room:
		return clampf(top + row_h(touch_rows) - room, 0.0, limit)
	return clampf(top, 0.0, limit)


static func first_selectable(headings: Array, count: int) -> int:
	for i in range(count):
		if not (headings[i] if i < headings.size() else false):
			return i
	return 0


static func step_selectable(headings: Array, count: int, from: int, delta: int) -> int:
	var at := from
	while at >= 0 and at < count:
		at += delta
		if at < 0 or at >= count:
			break
		if not (headings[at] if at < headings.size() else false):
			return at
	return from


static func keep_in_view(mark: int, scroll: float, count: int, visible: int,
		touch_rows: bool) -> float:
	var step := row_h(touch_rows) + GAP
	var room := height_for(visible, touch_rows) - PAD * 2.0
	var top := float(mark) * step
	if top < scroll:
		scroll = top
	elif top + row_h(touch_rows) > scroll + room:
		scroll = top + row_h(touch_rows) - room
	return clampf(scroll, 0.0, max_scroll(count, visible, touch_rows))
