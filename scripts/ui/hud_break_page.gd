class_name HudBreakPage
extends RefCounted


const W := 460.0
const GAP := 10.0
const MAX_ROWS := 8
const COMPACT_PER_ROW := 2
const COMPACT_MAX_ROWS := 4
const TITLE_ROLE := &"title"
const COMPACT_TITLE_ROLE := &"section"
const SCORE_ROLE := &"section"
const ABBR_ROLE := &"label"
const LINE_ROLE := &"body"
const COMPACT_LINE_ROLE := &"caption"
const CONSEQ_ROLE := &"body"
const COMPACT_CONSEQ_ROLE := &"caption"
const SUB_ROLE := &"caption"
const PAD_TOP := 10.0
const COMPACT_PAD_TOP := 6.0
const PAD_BOTTOM := 10.0
const COMPACT_PAD_BOTTOM := 6.0
const TITLE_GAP := 8.0
const SCORE_GAP := 6.0
const ABBR_GAP := 12.0
const ROWS_GAP := 8.0
const CONSEQ_GAP := 4.0


static func title_role(compact: bool) -> StringName:
	return COMPACT_TITLE_ROLE if compact else TITLE_ROLE


static func line_role(compact: bool) -> StringName:
	return COMPACT_LINE_ROLE if compact else LINE_ROLE


static func conseq_role(compact: bool) -> StringName:
	return COMPACT_CONSEQ_ROLE if compact else CONSEQ_ROLE


static func _font(role: StringName) -> Font:
	return UiTypography.font(role)


static func _box(role: StringName) -> float:
	return ChromeRhythm.box_h(_font(role), role, &"hud")


static func _asc(role: StringName) -> float:
	return ChromeRhythm.ascent(_font(role), role, &"hud")


static func row_step(compact: bool) -> float:
	return _box(line_role(compact))


static func conseq_extra(compact: bool) -> float:
	return _box(conseq_role(compact)) + CONSEQ_GAP


static func offsets(compact: bool, rows: int, consequence: bool) -> Dictionary:
	var pad_top: float = COMPACT_PAD_TOP if compact else PAD_TOP
	var pad_bottom: float = COMPACT_PAD_BOTTOM if compact else PAD_BOTTOM
	var title: StringName = title_role(compact)
	var line: StringName = line_role(compact)
	var conseq: StringName = conseq_role(compact)
	var cursor: float = pad_top
	var title_y: float = cursor + _asc(title)
	cursor += _box(title) + TITLE_GAP
	var score_y: float = cursor + _asc(SCORE_ROLE)
	cursor += _box(SCORE_ROLE) + SCORE_GAP
	var abbr_y: float = cursor + _asc(ABBR_ROLE)
	cursor += _box(ABBR_ROLE) + ABBR_GAP
	var step: float = row_step(compact)
	var rows_y: float = cursor + _asc(line)
	cursor += float(rows) * step + ROWS_GAP
	var conseq_y := 0.0
	if consequence:
		conseq_y = cursor + _asc(conseq)
		cursor += _box(conseq) + CONSEQ_GAP
	var sub_y: float = cursor + _asc(SUB_ROLE)
	cursor += _box(SUB_ROLE) + pad_bottom
	return {
		"title_y": title_y,
		"score_y": score_y,
		"abbr_y": abbr_y,
		"rows_y": rows_y,
		"conseq_y": conseq_y,
		"sub_y": sub_y,
		"step": step,
		"height": cursor,
	}


static func base_height(compact: bool) -> float:
	return float(offsets(compact, 0, false)["height"])


static func band(vp: Vector2) -> Rect2:
	var top: float = HudLayout.scoreboard_rect(vp).end.y + GAP
	var bottom: float = HudLayout.commentary_rect(vp).position.y - GAP
	return Rect2(HudLayout.PANEL_MARGIN, top, vp.x - 2.0 * HudLayout.PANEL_MARGIN,
		maxf(bottom - top, 0.0))


static func metrics(vp: Vector2, home_goals: int = 0, away_goals: int = 0,
		has_consequence: bool = false) -> Dictionary:
	var compact := HudLayout.is_compact(vp)
	var base: float = base_height(compact)
	var step: float = row_step(compact)
	var per_row := COMPACT_PER_ROW if compact else 1
	var cap := COMPACT_MAX_ROWS if compact else MAX_ROWS
	var band := band(vp)
	var room: bool = band.size.y >= base
	var capacity := 0
	if room:
		capacity = clampi(int(floor((band.size.y - base) / step)), 0, cap)
	var needed := 0
	if compact:
		needed = int(ceil(float(maxi(home_goals + away_goals, 0)) / float(per_row)))
	else:
		needed = maxi(home_goals, away_goals)
	var rows: int = mini(maxi(needed, 0), capacity) if room else 0
	var extra: float = conseq_extra(compact)
	var show_conseq: bool = has_consequence and room \
		and base + step * float(rows) + extra <= band.size.y
	var h: float = base + step * float(rows) + (extra if show_conseq else 0.0)
	var w: float = minf(W, vp.x - 2.0 * HudLayout.PANEL_MARGIN)
	var x: float = vp.x * 0.5 - w * 0.5
	if compact:
		x = HudLayout.PANEL_MARGIN
		w = minf(HudLayout.scoreboard_rect(vp).size.x, vp.x - 2.0 * HudLayout.PANEL_MARGIN)
	var y: float = vp.y * 0.5 - h * 0.5
	var squeezed := false
	if band.size.y >= h:
		y = clampf(y, band.position.y, band.end.y - h)
	elif band.size.y > 0.0:
		h = band.size.y
		y = band.position.y
		squeezed = true
		rows = 0
		show_conseq = false
	var off: Dictionary = offsets(compact, rows, show_conseq)
	var title_y: float = float(off["title_y"])
	var score_y: float = float(off["score_y"])
	var sub_y: float = float(off["sub_y"])
	if squeezed:
		title_y = h * 0.34
		score_y = h * 0.82
		sub_y = h + 12.0
	return {
		"rect": Rect2(x, y, w, h),
		"rows": rows,
		"capacity": capacity,
		"per_row": per_row,
		"compact": compact,
		"title_y": title_y,
		"title_role": title_role(compact),
		"score_y": score_y,
		"score_role": SCORE_ROLE,
		"abbr_y": float(off["abbr_y"]),
		"abbr_role": ABBR_ROLE,
		"rows_y": float(off["rows_y"]),
		"step": step,
		"line_role": line_role(compact),
		"sub_y": sub_y,
		"sub_role": SUB_ROLE,
		"consequence": show_conseq,
		"conseq_y": float(off["conseq_y"]),
		"conseq_role": conseq_role(compact),
	}
