class_name HudBreakPage
extends RefCounted


const W := 460.0
const GAP := 10.0
const BASE_H := 190.0
const LINE_H := 15.0
const ROWS_Y := 150.0
const SUB_Y := 168.0
const MAX_ROWS := 8
const COMPACT_BASE_H := 132.0
const COMPACT_LINE_H := 13.0
const COMPACT_ROWS_Y := 88.0
const COMPACT_SUB_Y := 116.0
const COMPACT_PER_ROW := 2
const COMPACT_MAX_ROWS := 4


static func band(vp: Vector2) -> Rect2:
	var top: float = HudLayout.scoreboard_rect(vp).end.y + GAP
	var bottom: float = HudLayout.commentary_rect(vp).position.y - GAP
	return Rect2(HudLayout.PANEL_MARGIN, top, vp.x - 2.0 * HudLayout.PANEL_MARGIN,
		maxf(bottom - top, 0.0))


static func metrics(vp: Vector2, home_goals: int = 0, away_goals: int = 0,
		has_consequence: bool = false) -> Dictionary:
	var compact := HudLayout.is_compact(vp)
	var base: float = COMPACT_BASE_H if compact else BASE_H
	var step: float = COMPACT_LINE_H if compact else LINE_H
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
	var extra: float = 18.0 if compact else 22.0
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
	var title_y: float = 30.0 if compact else 48.0
	var title_size: int = 20 if compact else 30
	var score_y: float = 70.0 if compact else 104.0
	var score_size: int = 34 if compact else 48
	var conseq_y := 0.0
	var conseq_size: int = 10 if compact else 12
	var sub_y: float = (COMPACT_SUB_Y if compact else SUB_Y) + step * float(rows)
	if squeezed:
		title_size = 14
		title_y = h * 0.34
		score_size = int(clampf(h * 0.46, 18.0, 34.0))
		score_y = h * 0.82
		sub_y = h + 12.0
	elif show_conseq:
		if compact:
			conseq_y = 114.0 + step * float(rows)
			sub_y = 134.0 + step * float(rows)
		else:
			conseq_y = 164.0 + step * float(rows)
			sub_y = 190.0 + step * float(rows)
	return {
		"rect": Rect2(x, y, w, h),
		"rows": rows,
		"capacity": capacity,
		"per_row": per_row,
		"compact": compact,
		"title_y": title_y,
		"title_size": title_size,
		"score_y": score_y,
		"score_size": score_size,
		"abbr_y": 132.0,
		"abbr_size": 11,
		"rows_y": COMPACT_ROWS_Y if compact else ROWS_Y,
		"step": step,
		"line_size": 10 if compact else 12,
		"sub_y": sub_y,
		"sub_size": 9 if compact else 10,
		"consequence": show_conseq,
		"conseq_y": conseq_y,
		"conseq_size": conseq_size,
	}
