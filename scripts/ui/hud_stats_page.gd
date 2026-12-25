class_name HudStatsPage
extends RefCounted


const ROWS := 6
const STEP_TALL := 18.0
const STEP_COMPACT := 16.0
const RAIL_W := 26.0
const RAIL_TOP := 38.0
const MOMENTUM_H := 22.0
const MOMENTUM_LABEL := 70.0
const MOMENTUM_INSET := 14.0
const MOMENTUM_TRACK_H := 4.0
const MOMENTUM_LABEL_Y := 10.0
const MOMENTUM_TRACK_Y := 12.0
const COMPACT_W := 240.0


static func rect(vp: Vector2) -> Rect2:
	if HudLayout.is_compact(vp):
		return Rect2(vp.x - HudLayout.PANEL_MARGIN - COMPACT_W, 12.0, COMPACT_W,
			row_limit(vp) * 16.0 + 45.0 + MOMENTUM_H)
	return Rect2(vp.x - HudLayout.PANEL_MARGIN - 300.0, HudLayout.PANEL_MARGIN, 300.0,
		132.0 + MOMENTUM_H)


static func row_limit(vp: Vector2) -> int:
	if HudLayout.is_compact(vp) and (vp.y < 400.0
			or ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) < 380.0):
		return 3
	return 5


static func step(vp: Vector2) -> float:
	return STEP_COMPACT if HudLayout.is_compact(vp) else STEP_TALL


static func scroll_max(vp: Vector2) -> int:
	return maxi(0, ROWS - row_limit(vp))


static func window(vp: Vector2, scroll: int = 0) -> Vector2i:
	var rows := row_limit(vp)
	var first := clampi(scroll, 0, scroll_max(vp))
	return Vector2i(first, mini(first + rows, ROWS))


static func momentum_rule_y(vp: Vector2) -> float:
	return rect(vp).end.y - MOMENTUM_H


static func momentum_rect(vp: Vector2) -> Rect2:
	var box := rect(vp)
	var left: float = box.position.x + MOMENTUM_INSET + MOMENTUM_LABEL
	var right: float = box.end.x - MOMENTUM_INSET
	var y: float = momentum_rule_y(vp) + MOMENTUM_TRACK_Y
	return Rect2(left, y, maxf(right - left, 24.0), MOMENTUM_TRACK_H)


static func rail_rect(vp: Vector2) -> Rect2:
	var box := rect(vp)
	var rows := row_limit(vp)
	var top: float = box.position.y + RAIL_TOP
	var bottom: float = box.position.y + 45.0 + step(vp) * float(rows - 1) + 5.0
	return Rect2(box.end.x - 10.0 - RAIL_W, top, RAIL_W, maxf(bottom - top, 44.0))


static func stepper_rects(vp: Vector2) -> Array:
	var rail := rail_rect(vp)
	var gap := 2.0
	var h: float = floor((rail.size.y - gap) * 0.5)
	return [
		Rect2(rail.position.x, rail.position.y, rail.size.x, h),
		Rect2(rail.position.x, rail.position.y + h + gap, rail.size.x, rail.size.y - h - gap),
	]
