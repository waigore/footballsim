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


static func _fit(band: Rect2, base: float, step: float, compact: bool, home_goals: int,
		away_goals: int, has_consequence: bool) -> Dictionary:
	var per_row := COMPACT_PER_ROW if compact else 1
	var cap := COMPACT_MAX_ROWS if compact else MAX_ROWS
	var room: bool = band.size.y >= base
	var capacity := 0
	if room:
		capacity = clampi(int(floor((band.size.y - base) / step)), 0, cap)
	var needed := maxi(home_goals, away_goals)
	if compact:
		needed = int(ceil(float(maxi(home_goals + away_goals, 0)) / float(per_row)))
	var rows: int = mini(maxi(needed, 0), capacity) if room else 0
	var extra: float = 18.0 if compact else 22.0
	var consequence: bool = has_consequence and room \
		and base + step * float(rows) + extra <= band.size.y
	return {"rows": rows, "capacity": capacity, "extra": extra, "consequence": consequence}


static func _stack(compact: bool, squeezed: bool, consequence: bool, rows: int, h: float,
		step: float) -> Dictionary:
	var title_y: float = 30.0 if compact else 48.0
	var title_size: Variant = &"section" if compact else &"title"
	var score_y: float = 70.0 if compact else 104.0
	var score_size: Variant = &"display" if compact else &"hero"
	var conseq_y := 0.0
	var abbr_y: float = 132.0
	var rows_y: float = COMPACT_ROWS_Y if compact else ROWS_Y
	var sub_base: float = COMPACT_SUB_Y if compact else SUB_Y
	if compact:
		rows_y = maxf(rows_y, score_y + HudLayout.descent(score_size)
			+ HudLayout.px(&"caption") + 1.0)
	else:
		rows_y = maxf(rows_y, abbr_y + HudLayout.descent(&"label")
			+ HudLayout.px(&"body") + 1.0)
	var sub_y: float = maxf(sub_base + step * float(rows), rows_y + step * float(rows) + 10.0)
	if squeezed:
		title_size = &"lead"
		title_y = h * 0.34
		score_size = &"display"
		score_y = h * 0.82
		sub_y = h + 12.0
	elif consequence:
		if compact:
			conseq_y = 114.0 + step * float(rows)
			sub_y = 134.0 + step * float(rows)
		else:
			conseq_y = 164.0 + step * float(rows)
			sub_y = 190.0 + step * float(rows)
	return {"title_y": title_y, "title_size": title_size, "score_y": score_y,
		"score_size": score_size, "conseq_y": conseq_y, "abbr_y": abbr_y, "rows_y": rows_y,
		"sub_y": sub_y}


static func metrics(vp: Vector2, home_goals: int = 0, away_goals: int = 0,
		has_consequence: bool = false) -> Dictionary:
	var compact := HudLayout.is_compact(vp)
	var base: float = COMPACT_BASE_H if compact else BASE_H
	var step: float = maxf(COMPACT_LINE_H if compact else LINE_H, HudLayout.line_h(&"body"))
	var band := band(vp)
	var fit := _fit(band, base, step, compact, home_goals, away_goals, has_consequence)
	var rows: int = int(fit["rows"])
	var show_conseq: bool = bool(fit["consequence"])
	var h: float = base + step * float(rows) \
		+ (float(fit["extra"]) if show_conseq else 0.0)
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
	var stack := _stack(compact, squeezed, show_conseq, rows, h, step)
	return {
		"rect": Rect2(x, y, w, h),
		"rows": rows,
		"capacity": int(fit["capacity"]),
		"per_row": COMPACT_PER_ROW if compact else 1,
		"compact": compact,
		"title_y": stack["title_y"],
		"title_size": stack["title_size"],
		"score_y": stack["score_y"],
		"score_size": stack["score_size"],
		"abbr_y": stack["abbr_y"],
		"abbr_size": &"label",
		"rows_y": stack["rows_y"],
		"step": step,
		"line_size": &"caption" if compact else &"body",
		"sub_y": stack["sub_y"],
		"sub_size": &"caption",
		"consequence": show_conseq,
		"conseq_y": stack["conseq_y"],
		"conseq_size": &"meta",
	}