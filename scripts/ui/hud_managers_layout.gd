class_name HudManagersLayout
extends RefCounted


const WIDTH := 332.0
const TOP := 140.0
const PAD := 16.0
const HEAD_H := 70.0
const LINE_H := 16.0
const FOOT_GAP := 8.0
const PILL_GAP := 8.0
const COMPACT_GAP := 4.0
const COMPACT_HEAD_H := 40.0
const COMPACT_EMPTY_H := 38.0
const COMPACT_LINE_H := 14.0
const TEXT_PX := &"body"


static func _slot_rows(slot: Rect2) -> int:
	if slot.size.y < COMPACT_EMPTY_H:
		return -1
	return maxi(0, int(floor((slot.size.y - COMPACT_HEAD_H) / COMPACT_LINE_H)))


static func compact_slot(vp: Vector2) -> Rect2:
	var banner: Rect2 = HudLayout.sim_chip_rect(vp, true)
	var toggle: Rect2 = HudLayout.hud_toggle_rect(vp, true)
	var bottom: float = minf(HudLayout.commentary_rect(vp).position.y,
		HudControlsPage.rect(vp, true).position.y) - COMPACT_GAP
	var left_x: float = toggle.end.x + PILL_GAP
	var below_y: float = banner.end.y + PILL_GAP
	var below := Rect2(left_x, below_y,
		minf(WIDTH, maxf(0.0, vp.x - HudLayout.PANEL_MARGIN - left_x)),
		maxf(0.0, bottom - below_y))
	var right_x: float = banner.end.x + PILL_GAP
	var right_y: float = HudStatsPage.rect(vp).end.y + COMPACT_GAP
	var beside := Rect2(right_x, right_y,
		minf(WIDTH, maxf(0.0, vp.x - HudLayout.PANEL_MARGIN - right_x)),
		maxf(0.0, bottom - right_y))
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
	beside = _clear_pill(beside, pill)
	below = _clear_pill(below, pill)
	return beside if _slot_rows(beside) > _slot_rows(below) else below


static func _clear_pill(slot: Rect2, pill: Rect2) -> Rect2:
	if not slot.intersects(pill):
		return slot
	slot.size.x = maxf(0.0, pill.position.x - PILL_GAP - slot.position.x)
	return slot


static func compact_height(rows: int) -> float:
	if rows <= 0:
		return COMPACT_EMPTY_H
	return maxf(COMPACT_HEAD_H, COMPACT_HEAD_H + float(rows) * COMPACT_LINE_H)


static func origin(vp: Vector2) -> Vector2:
	if HudLayout.is_compact(vp):
		return compact_slot(vp).position
	return Vector2(HudLayout.PANEL_MARGIN, TOP)


static func width_for(vp: Vector2) -> float:
	if HudLayout.is_compact(vp):
		return compact_slot(vp).size.x
	return minf(WIDTH, vp.x - origin(vp).x - HudLayout.PANEL_MARGIN)


static func card_rect(rows: int, vp: Vector2) -> Rect2:
	var at := origin(vp)
	if HudLayout.is_compact(vp):
		if compact_slot(vp).size.y < COMPACT_EMPTY_H:
			return Rect2()
		return Rect2(at.x, at.y, width_for(vp), compact_height(rows))
	return Rect2(at.x, at.y, width_for(vp), HEAD_H + float(rows) * LINE_H)


static func wrap_text(text: String, font: Font, width: float, px: Variant) -> Array:
	var size: int = UiTypography.resolve(px, &"hud")
	var out: Array = []
	if text == "":
		return out
	if font == null or width <= 0.0:
		out.append(text)
		return out
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			line = trial
			continue
		if line != "":
			out.append(line)
		line = word
	if line != "":
		out.append(line)
	return out


static func fit(rows: Array, vp: Vector2) -> Array:
	if HudLayout.is_compact(vp):
		var most: int = _slot_rows(compact_slot(vp))
		if most <= 0:
			return []
		if rows.size() <= most:
			return rows
		var cut: Array = rows.slice(0, most - 1)
		cut.append("…")
		return cut
	var room: float = HudControlsPage.rect(vp).position.y - FOOT_GAP - TOP - HEAD_H
	var most: int = maxi(1, int(room / LINE_H))
	if rows.size() <= most:
		return rows
	var cut: Array = rows.slice(0, maxi(0, most - 1))
	cut.append("…")
	return cut
