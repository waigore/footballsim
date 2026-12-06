class_name HudStatsLayout
extends RefCounted


const MOMENTUM_H := 22.0


const MOMENTUM_LABEL := 70.0
const MOMENTUM_INSET := 14.0
const MOMENTUM_TRACK_H := 4.0


const MOMENTUM_LABEL_Y := 10.0
const MOMENTUM_TRACK_Y := 12.0

const STATS_ROWS := 6
const STATS_STEP_TALL := 18.0
const STATS_STEP_COMPACT := 16.0
const STATS_RAIL_W := 26.0
const STATS_RAIL_TOP := 38.0


static func stats_rect(vp: Vector2) -> Rect2:
	if HudLayout.is_compact(vp):


		return Rect2(vp.x - HudLayout.PANEL_MARGIN - HudLayout.COMPACT_STATS_W, 12.0, HudLayout.COMPACT_STATS_W, stats_row_limit(vp) * 16.0 + 45.0 + MOMENTUM_H)
	return Rect2(vp.x - HudLayout.PANEL_MARGIN - 300.0, HudLayout.PANEL_MARGIN, 300.0, 132.0 + MOMENTUM_H)


static func momentum_rect(vp: Vector2) -> Rect2:
	var box := stats_rect(vp)
	var left: float = box.position.x + MOMENTUM_INSET + MOMENTUM_LABEL
	var right: float = box.end.x - MOMENTUM_INSET
	var y: float = momentum_rule_y(vp) + MOMENTUM_TRACK_Y
	return Rect2(left, y, maxf(right - left, 24.0), MOMENTUM_TRACK_H)


static func momentum_rule_y(vp: Vector2) -> float:
	return stats_rect(vp).end.y - MOMENTUM_H

static func stats_row_limit(vp: Vector2) -> int:
	if HudLayout.is_compact(vp) and vp.y < 400.0:
		return 3
	return 5


static func stats_step(vp: Vector2) -> float:
	return STATS_STEP_COMPACT if HudLayout.is_compact(vp) else STATS_STEP_TALL


static func stats_scroll_max(vp: Vector2) -> int:
	return maxi(0, STATS_ROWS - stats_row_limit(vp))


static func stats_window(vp: Vector2, scroll: int = 0) -> Vector2i:
	var rows := stats_row_limit(vp)
	var first := clampi(scroll, 0, stats_scroll_max(vp))
	return Vector2i(first, mini(first + rows, STATS_ROWS))


static func stats_rail_rect(vp: Vector2) -> Rect2:
	var box := stats_rect(vp)
	var rows := stats_row_limit(vp)
	var step := stats_step(vp)
	var top: float = box.position.y + STATS_RAIL_TOP
	var bottom: float = box.position.y + 45.0 + step * float(rows - 1) + 5.0
	return Rect2(box.end.x - 10.0 - STATS_RAIL_W, top, STATS_RAIL_W, maxf(bottom - top, 44.0))


static func stats_stepper_rects(vp: Vector2) -> Array:
	var rail := stats_rail_rect(vp)
	var gap := 2.0
	var h: float = floor((rail.size.y - gap) * 0.5)
	return [
		Rect2(rail.position.x, rail.position.y, rail.size.x, h),
		Rect2(rail.position.x, rail.position.y + h + gap, rail.size.x, rail.size.y - h - gap),
	]
