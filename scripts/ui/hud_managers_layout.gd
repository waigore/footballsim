class_name HudManagersLayout
extends RefCounted


const WIDTH := 332.0
const TOP := 140.0
const PAD := 16.0
const FOOT_GAP := 8.0
const PILL_GAP := 8.0
const COMPACT_GAP := 4.0
const COMPACT_EMPTY_H := 38.0
const COMPACT_PAD_TOP := 1.0
const HEADER_ROLE := &"caption"
const NAME_ROLE := &"body"
const ROW_ROLE := &"body"
const HINT_ROLE := &"caption"
const NAME_GAP := 3.0
const COMPACT_NAME_GAP := 1.0


static func header_baseline() -> float:
	var font: Font = UiTypography.font(HEADER_ROLE)
	return 10.0 + ChromeRhythm.ascent(font, HEADER_ROLE, &"hud")


static func name_baseline() -> float:
	var font: Font = UiTypography.font(HEADER_ROLE)
	return header_baseline() + ChromeRhythm.descent(font, HEADER_ROLE, &"hud") + NAME_GAP \
		+ ChromeRhythm.ascent(font, NAME_ROLE, &"hud")


static func rows_offset() -> float:
	var font: Font = UiTypography.font(ROW_ROLE)
	return name_baseline() + ChromeRhythm.descent(font, NAME_ROLE, &"hud") + 2.0 \
		+ ChromeRhythm.ascent(font, ROW_ROLE, &"hud")


static func head_h() -> float:
	var font: Font = UiTypography.font(HEADER_ROLE)
	return rows_offset() + ChromeRhythm.box_h(font, HEADER_ROLE, &"hud") + 2.0


static func line_h() -> float:
	return ChromeRhythm.box_h(UiTypography.font(ROW_ROLE), ROW_ROLE, &"hud")


static func desktop_height(rows: int) -> float:
	return head_h() + float(rows) * line_h()


static func compact_header_baseline() -> float:
	var font: Font = UiTypography.font(HEADER_ROLE)
	return COMPACT_PAD_TOP + ChromeRhythm.ascent(font, HEADER_ROLE, &"hud")


static func compact_name_baseline() -> float:
	var font: Font = UiTypography.font(HEADER_ROLE)
	return compact_header_baseline() + ChromeRhythm.descent(font, HEADER_ROLE, &"hud") \
		+ COMPACT_NAME_GAP + ChromeRhythm.ascent(font, NAME_ROLE, &"hud")


static func compact_rows_offset() -> float:
	var font: Font = UiTypography.font(ROW_ROLE)
	return compact_name_baseline() + ChromeRhythm.descent(font, NAME_ROLE, &"hud") \
		+ COMPACT_NAME_GAP + ChromeRhythm.ascent(font, ROW_ROLE, &"hud")


static func compact_hint_space() -> float:
	return ChromeRhythm.box_h(UiTypography.font(HINT_ROLE), HINT_ROLE, &"hud") + 2.0


static func compact_empty_h() -> float:
	return maxf(COMPACT_EMPTY_H, compact_rows_offset() + compact_hint_space())


static func _slot_rows(slot: Rect2) -> int:
	if slot.size.y < compact_empty_h():
		return -1
	var room: float = slot.size.y - compact_rows_offset() - compact_hint_space()
	return maxi(0, int(floor(room / line_h())))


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
		return compact_empty_h()
	return compact_rows_offset() + float(rows) * line_h() + compact_hint_space()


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
		if compact_slot(vp).size.y < compact_empty_h():
			return Rect2()
		return Rect2(at.x, at.y, width_for(vp), compact_height(rows))
	return Rect2(at.x, at.y, width_for(vp), desktop_height(rows))


static func wrap_text(text: String, font: Font, width: float,
		role: StringName = ROW_ROLE) -> Array:
	var out: Array = []
	if text == "":
		return out
	if font == null or width <= 0.0:
		out.append(text)
		return out
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if ChromeRhythm.width(font, trial, role, &"hud") <= width:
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
	var room: float = HudControlsPage.rect(vp).position.y - FOOT_GAP - TOP - head_h()
	var most: int = maxi(1, int(room / line_h()))
	if rows.size() <= most:
		return rows
	var cut: Array = rows.slice(0, maxi(0, most - 1))
	cut.append("…")
	return cut
