class_name HudPlayerCardGeometry
extends RefCounted


const W := 286.0
const W_TOUCH := 340.0
const H := 452.0
const TOP := 176.0
const ATTRIBUTES_TOP := 68.0
const ATTRIBUTES_HEADER := 10.0
const COMPACT_MIN_H := 96.0
const COMPACT_MAX_H := 132.0
const COMPACT_STATS_MIN_H := 108.0
const SHEET_COLS := 4


static func wide_box(vp: Vector2) -> Rect2:
	var wide := Rect2(vp.x - 12.0 - W, HudStatsPage.rect(vp).end.y + 20.0, W, H)
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, false)
	if wide.intersects(pill):
		wide.position.x = pill.position.x - 8.0 - wide.size.x
	return wide


static func uses_strip(vp: Vector2) -> bool:
	if HudLayout.is_compact(vp):
		return true
	var wide := wide_box(vp)
	if wide.position.x < HudLayout.PANEL_MARGIN:
		return true
	var bar: Rect2 = HudControlsPage.rect(vp, false)
	if wide.end.y > bar.position.y - 8.0:
		return true
	return wide.intersects(HudLayout.commentary_rect(vp))


static func rect_for(vp: Vector2) -> Rect2:
	if uses_strip(vp):
		var w: float = minf(W_TOUCH, vp.x - 48.0)
		var top: float = HudStatsPage.rect(vp).end.y + 2.0
		var bottom: float = HudLayout.commentary_rect(vp).position.y - 8.0
		var room: float = bottom - top
		if room < COMPACT_MIN_H:
			return Rect2()
		var h: float = clampf(room, COMPACT_MIN_H, COMPACT_MAX_H)
		var x: float = vp.x - 12.0 - w
		var r := Rect2(x, bottom - h, w, h)
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, HudLayout.is_compact(vp))
		if r.intersects(pill):
			var clamped_w: float = pill.position.x - 8.0 - x
			if clamped_w < 200.0:
				return Rect2()
			r.size.x = clamped_w
		return r
	return wide_box(vp)


static func stats_y(mode: String) -> float:
	var ay := TOP + ATTRIBUTES_TOP + ATTRIBUTES_HEADER
	if mode == "FULL":
		ay += float(SHEET_COLS + 5) * sheet_row_h() + sheet_slack()
	else:
		ay += 6.0 * simple_row_h() + simple_slack()
	return ay


static func stats_door(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		return Rect2(box.position.x + 10.0, box.position.y + 88.0, box.size.x - 20.0,
			maxf(box.size.y - 92.0, 20.0))
	return Rect2(box.end.x - 26.0 - 64.0, stats_y("FULL") + 1.0, 64.0, 14.0)


static func profile_rect(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		return Rect2(box.position.x + box.size.x - 100.0, box.position.y + 47.0, 86.0, 16.0)
	return Rect2(box.position.x + box.size.x - 118.0, box.position.y + box.size.y - 32.0, 104.0, 20.0)


static func attrs_rect(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		return Rect2()
	if uses_strip(vp):
		return Rect2(box.position.x + 22.0, box.position.y + 47.0, box.size.x - 128.0, 16.0)
	return Rect2(box.position.x + 14.0, box.position.y + box.size.y - 56.0, box.size.x - 28.0, 18.0)

static func card_row_h(compact: bool) -> float:
	var label_px: float = float(UiTypography.hud_size(card_label_role(compact)))
	var value_px: float = float(UiTypography.hud_size(card_value_role(compact)))
	if compact:
		return card_value_lead(true) + label_px * 0.5
	return card_value_lead(false) + value_px * 1.2


static func card_label_role(_compact: bool) -> StringName:
	return &"caption"


static func card_value_role(compact: bool) -> StringName:
	return &"label" if compact else &"lead"


static func card_value_lead(compact: bool) -> float:
	return float(UiTypography.hud_size(card_value_role(compact))) + 1.0


static func sheet_row_h() -> float:
	return ceilf(float(UiTypography.hud_size(&"caption")) * 0.9) + 2.0


static func simple_row_h() -> float:
	return ceilf(float(UiTypography.hud_size(&"caption")) * 1.2) + 3.0


static func sheet_slack() -> float:
	return ceilf(float(UiTypography.hud_size(&"caption")) * 0.5) + 1.0


static func simple_slack() -> float:
	return ceilf(float(UiTypography.hud_size(&"caption")) * 0.6) + 2.0


static func column_involvement_top(stats_y: float, rows: int) -> float:
	return stats_y + 22.0 + (card_row_h(false) * float(rows) + 8.0 if rows > 0 else 0.0)


static func half_rect(box: Rect2, half: int) -> Rect2:
	var w: float = (box.size.x - 6.0) * 0.5
	return Rect2(box.position.x + (w + 6.0) * float(half), box.position.y, w, box.size.y)
