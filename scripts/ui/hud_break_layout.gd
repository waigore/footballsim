class_name HudBreakLayout
extends RefCounted


const BREAK_W := 460.0

const BREAK_GAP := 10.0
const BREAK_BASE_H := 190.0
const BREAK_LINE_H := 15.0
const BREAK_ROWS_Y := 150.0
const BREAK_SUB_Y := 168.0

const BREAK_MAX_ROWS := 8


const BREAK_COMPACT_BASE_H := 132.0
const BREAK_COMPACT_LINE_H := 13.0
const BREAK_COMPACT_ROWS_Y := 88.0
const BREAK_COMPACT_SUB_Y := 116.0
const BREAK_COMPACT_PER_ROW := 2
const BREAK_COMPACT_MAX_ROWS := 4


static func break_band(vp: Vector2) -> Rect2:
	var top: float = HudLayout.scoreboard_rect(vp).end.y + BREAK_GAP
	var bottom: float = HudLayout.commentary_rect(vp).position.y - BREAK_GAP
	return Rect2(HudLayout.PANEL_MARGIN, top, vp.x - 2.0 * HudLayout.PANEL_MARGIN, maxf(bottom - top, 0.0))


static func break_metrics(vp: Vector2, home_goals: int = 0, away_goals: int = 0) -> Dictionary:
	var compact := HudLayout.is_compact(vp)
	var base: float = BREAK_COMPACT_BASE_H if compact else BREAK_BASE_H
	var step: float = BREAK_COMPACT_LINE_H if compact else BREAK_LINE_H
	var per_row := BREAK_COMPACT_PER_ROW if compact else 1
	var cap := BREAK_COMPACT_MAX_ROWS if compact else BREAK_MAX_ROWS
	var band := break_band(vp)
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


	var w: float = minf(BREAK_W, vp.x - 2.0 * HudLayout.PANEL_MARGIN)
	var x: float = vp.x * 0.5 - w * 0.5
	if compact:
		x = HudLayout.PANEL_MARGIN
		w = minf(HudLayout.scoreboard_rect(vp).size.x, vp.x - 2.0 * HudLayout.PANEL_MARGIN)
	var h: float = base + step * float(rows)


	var y: float = vp.y * 0.5 - h * 0.5
	var squeezed := false
	if band.size.y >= h:
		y = clampf(y, band.position.y, band.end.y - h)
	elif band.size.y > 0.0:
		h = band.size.y
		y = band.position.y
		squeezed = true
		rows = 0
	var title_y: float = 30.0 if compact else 48.0
	var title_size: int = 20 if compact else 30
	var score_y: float = 70.0 if compact else 104.0
	var score_size: int = 34 if compact else 48
	var sub_y: float = (BREAK_COMPACT_SUB_Y if compact else BREAK_SUB_Y) + step * float(rows)
	if squeezed:

		title_size = 14
		title_y = h * 0.34
		score_size = int(clampf(h * 0.46, 18.0, 34.0))
		score_y = h * 0.82
		sub_y = h + 12.0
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
		"rows_y": BREAK_COMPACT_ROWS_Y if compact else BREAK_ROWS_Y,
		"step": step,
		"line_size": 10 if compact else 12,
		"sub_y": (BREAK_COMPACT_SUB_Y if compact else BREAK_SUB_Y) + step * float(rows),
		"sub_size": 9 if compact else 10,
	}
