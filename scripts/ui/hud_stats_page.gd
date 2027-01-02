class_name HudStatsPage
extends RefCounted


const ROWS := 6
const RAIL_W := 26.0
const MOMENTUM_LABEL := 70.0
const MOMENTUM_INSET := 14.0
const MOMENTUM_TRACK_H := 4.0
const COMPACT_W := 240.0
const DESKTOP_W := 300.0
const HEAD_ROLE := &"label"
const ABBR_ROLE := &"meta"
const LABEL_ROLE := &"caption"
const ROW_ROLE := &"lead"
const MOMENTUM_ROLE := &"caption"
const PAD_TOP := 10.0
const RULE_GAP := 4.0
const ROWS_GAP := 4.0
const MOMENTUM_GAP := 6.0
const MOMENTUM_TAIL := 10.0
const RAIL_TOP_GAP := 7.0
const TOP := 24.0
const COMPACT_TOP := 12.0
const HEADER_GAP_Y := 10.0


static func _font(role: StringName) -> Font:
	return UiTypography.font(role)


static func header_baseline(top: float) -> float:
	return top + PAD_TOP + ChromeRhythm.ascent(_font(HEAD_ROLE), HEAD_ROLE, &"hud")


static func rule_y(top: float) -> float:
	return top + PAD_TOP + ChromeRhythm.box_h(_font(HEAD_ROLE), HEAD_ROLE, &"hud") + RULE_GAP


static func rows_offset() -> float:
	return rule_y(0.0) + ROWS_GAP + ChromeRhythm.ascent(_font(ROW_ROLE), ROW_ROLE, &"hud")


static func step(_vp: Vector2 = Vector2.ZERO) -> float:
	return ChromeRhythm.box_h(_font(ROW_ROLE), ROW_ROLE, &"hud")


static func momentum_h() -> float:
	return ChromeRhythm.box_h(_font(MOMENTUM_ROLE), MOMENTUM_ROLE, &"hud") + MOMENTUM_TAIL


static func momentum_label_y(vp: Vector2) -> float:
	return momentum_rule_y(vp) + ChromeRhythm.ascent(_font(MOMENTUM_ROLE), MOMENTUM_ROLE, &"hud")


static func momentum_track_y(vp: Vector2) -> float:
	return momentum_rule_y(vp) + ChromeRhythm.box_h(_font(MOMENTUM_ROLE), MOMENTUM_ROLE, &"hud")


static func rows_top(vp: Vector2) -> float:
	return rect(vp).position.y


static func rect(vp: Vector2) -> Rect2:
	var rows := row_limit(vp)
	var compact := HudLayout.is_compact(vp)
	var w: float = COMPACT_W if compact else DESKTOP_W
	var top: float = COMPACT_TOP if compact else TOP
	var rows_end: float = rows_offset() + float(rows - 1) * step(vp) \
		+ ChromeRhythm.descent(_font(ROW_ROLE), ROW_ROLE, &"hud")
	var h: float = rows_end + MOMENTUM_GAP + momentum_h()
	return Rect2(vp.x - HudLayout.PANEL_MARGIN - w, top, w, h)


static func row_limit(vp: Vector2) -> int:
	if HudLayout.is_compact(vp) and (vp.y < 400.0
			or ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) < 380.0):
		return 3
	return 5


static func scroll_max(vp: Vector2) -> int:
	return maxi(0, ROWS - row_limit(vp))


static func window(vp: Vector2, scroll: int = 0) -> Vector2i:
	var rows := row_limit(vp)
	var first := clampi(scroll, 0, scroll_max(vp))
	return Vector2i(first, mini(first + rows, ROWS))


static func momentum_rule_y(vp: Vector2) -> float:
	return rect(vp).end.y - momentum_h()


static func momentum_rect(vp: Vector2) -> Rect2:
	var box := rect(vp)
	var left: float = box.position.x + MOMENTUM_INSET + MOMENTUM_LABEL
	var right: float = box.end.x - MOMENTUM_INSET
	var y: float = momentum_track_y(vp)
	return Rect2(left, y, maxf(right - left, 24.0), MOMENTUM_TRACK_H)


static func rail_rect(vp: Vector2) -> Rect2:
	var box := rect(vp)
	var rows := row_limit(vp)
	var top: float = box.position.y + rows_offset() - RAIL_TOP_GAP
	var bottom: float = box.position.y + rows_offset() \
		+ step(vp) * float(rows - 1) + 5.0
	return Rect2(box.end.x - 10.0 - RAIL_W, top, RAIL_W, maxf(bottom - top, 44.0))


static func stepper_rects(vp: Vector2) -> Array:
	var rail := rail_rect(vp)
	var gap := 2.0
	var h: float = floor((rail.size.y - gap) * 0.5)
	return [
		Rect2(rail.position.x, rail.position.y, rail.size.x, h),
		Rect2(rail.position.x, rail.position.y + h + gap, rail.size.x, rail.size.y - h - gap),
	]
