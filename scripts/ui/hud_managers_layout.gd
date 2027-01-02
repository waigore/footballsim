class_name HudManagersLayout
extends RefCounted


const WIDTH := 332.0
const TOP := 140.0
const PAD := 16.0
const HEAD_H := 44.0
const LINE_H := 16.0
const FOOT_MIN := 12.0
const FOOT_GAP := 8.0
const PILL_GAP := 8.0
const COMPACT_GAP := 4.0
const COMPACT_HEAD_H := 30.0
const COMPACT_EMPTY_H := 38.0
const COMPACT_LINE_H := 14.0
const COMPACT_FOOT_MIN := 12.0
const EDGE := 8.0
const COMPACT_EDGE := 4.0
const HEAD_INSET := 4.0
const COMPACT_HEAD_INSET := 2.0
const COMPACT_AIR := 2.0
const TEXT_PAD := 4.0
const COMPACT_TEXT_PAD := 2.0
const ROW_ROLE := &"meta"
const COMPACT_ROW_ROLE := &"label"
const HEAD_ROLE := &"caption"
const SUBJECT_ROLE := &"lead"
const COMPACT_SUBJECT_ROLE := &"meta"
const FOOTER_ROLE := &"caption"
const SURFACE := &"hud"


static func row_px(vp: Vector2) -> int:
	return UiTypography.hud_size(
		COMPACT_ROW_ROLE if HudLayout.is_compact(vp) else ROW_ROLE)


static func row_height() -> float:
	return ChromeRhythm.pitch(LINE_H, UiTheme.medium(), ROW_ROLE, TEXT_PAD, SURFACE)


static func compact_row_height() -> float:
	return ChromeRhythm.pitch(COMPACT_LINE_H, UiTheme.medium(), COMPACT_ROW_ROLE,
		COMPACT_TEXT_PAD, SURFACE)


static func header_height() -> float:
	return ChromeRhythm.stack_pitch(HEAD_H, HEAD_INSET, UiTheme.bold(), HEAD_ROLE,
		SUBJECT_ROLE, ChromeRhythm.CLEAR, SURFACE)


static func compact_header_height() -> float:
	return ChromeRhythm.stack_pitch(COMPACT_HEAD_H, COMPACT_HEAD_INSET, UiTheme.bold(),
		HEAD_ROLE, COMPACT_SUBJECT_ROLE, COMPACT_AIR, SURFACE)


static func footer_height() -> float:
	return ChromeRhythm.pitch(FOOT_MIN, UiTheme.medium(), FOOTER_ROLE, TEXT_PAD, SURFACE)


static func compact_footer_height() -> float:
	return ChromeRhythm.pitch(COMPACT_FOOT_MIN, UiTheme.medium(), FOOTER_ROLE,
		COMPACT_TEXT_PAD, SURFACE)


static func compact_chrome_height() -> float:
	return COMPACT_EDGE * 2.0 + compact_header_height() + compact_footer_height()


static func card_height(rows: int) -> float:
	return EDGE * 2.0 + header_height() + float(maxi(rows, 0)) * row_height() \
		+ footer_height()


static func _slot_rows(slot: Rect2) -> int:
	if slot.size.y < compact_chrome_height():
		return -1
	return maxi(0, int(floor((slot.size.y - compact_chrome_height())
		/ compact_row_height())))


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
		return maxf(COMPACT_EMPTY_H, compact_chrome_height())
	return compact_chrome_height() + float(rows) * compact_row_height()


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
		if compact_slot(vp).size.y < compact_height(0):
			return Rect2()
		return Rect2(at.x, at.y, width_for(vp), compact_height(rows))
	return Rect2(at.x, at.y, width_for(vp), card_height(rows))


static func baseline_layout(rows: int, vp: Vector2) -> Dictionary:
	if HudLayout.is_compact(vp):
		var head_h: float = compact_header_height()
		var head: Array = ChromeRhythm.stack_baselines(head_h, COMPACT_HEAD_INSET,
			UiTheme.bold(), HEAD_ROLE, COMPACT_SUBJECT_ROLE, COMPACT_AIR, SURFACE)
		var row_h: float = compact_row_height()
		var foot_h: float = compact_footer_height()
		return {
			"eyebrow": COMPACT_EDGE + float(head[0]),
			"subject": COMPACT_EDGE + float(head[1]),
			"rows": COMPACT_EDGE + head_h,
			"row_h": row_h,
			"row_baseline": ChromeRhythm.row_baseline(row_h, UiTheme.medium(),
				COMPACT_ROW_ROLE, SURFACE),
			"footer": compact_height(rows) - COMPACT_EDGE - foot_h \
				+ ChromeRhythm.row_baseline(foot_h, UiTheme.medium(), FOOTER_ROLE,
					SURFACE),
		}
	var head_d: float = header_height()
	var lines: Array = ChromeRhythm.stack_baselines(head_d, HEAD_INSET, UiTheme.bold(),
		HEAD_ROLE, SUBJECT_ROLE, ChromeRhythm.CLEAR, SURFACE)
	var step: float = row_height()
	var foot_d: float = footer_height()
	return {
		"eyebrow": EDGE + float(lines[0]),
		"subject": EDGE + float(lines[1]),
		"rows": EDGE + head_d,
		"row_h": step,
		"row_baseline": ChromeRhythm.row_baseline(step, UiTheme.medium(), ROW_ROLE,
			SURFACE),
		"footer": card_height(rows) - EDGE - foot_d \
			+ ChromeRhythm.row_baseline(foot_d, UiTheme.medium(), FOOTER_ROLE,
				SURFACE),
	}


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
	var room: float = HudControlsPage.rect(vp).position.y - FOOT_GAP - TOP - card_height(0)
	var most: int = maxi(1, int(room / row_height()))
	if rows.size() <= most:
		return rows
	var cut: Array = rows.slice(0, maxi(0, most - 1))
	cut.append("…")
	return cut
