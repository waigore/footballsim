class_name LeagueFormColumns
extends RefCounted


const LAST := LeagueFormGuide.LAST

const FORM_COLS := [
	{"key": "position", "label": "#", "num": false},
	{"key": "club", "label": "CLUB", "num": false},
	{"key": "form", "label": "FORM", "num": false, "sort": false},
	{"key": "points", "label": "PTS", "num": true},
]

const FORM_CAPTION := "LAST 5 · OLDEST FIRST"

const PIP := 18.0
const GAP := 4.0
const PTS_W := 26.0
const INSET := 12.0
const TAIL := 10.0
const CAPTION_H := 14.0
const MARK_INK := Color(0.06, 0.06, 0.05)
const EMPTY := "—"


static func caption_h() -> float:
	return maxf(CAPTION_H, LeagueTableHead.line_h(TableBoard.CAPTION_SIZE))


static func lane(limit: int = LAST) -> float:
	return float(limit) * PIP + float(limit - 1) * GAP


static func min_row(limit: int = LAST) -> float:
	return LeagueColumns.CLUB_INDENT + LeagueColumns.MIN_CLUB_W + INSET + lane(limit) \
		+ INSET + PTS_W + TAIL


static func places(row: Rect2, limit: int = LAST) -> Dictionary:
	var right := row.end.x - TAIL
	var form_right := right - PTS_W - INSET
	var form_left := form_right - lane(limit)
	var club_x := row.position.x + LeagueColumns.CLUB_INDENT
	return {
		"pos_x": row.position.x + LeagueColumns.POS_INDENT,
		"club_x": club_x,
		"club_w": maxf(form_left - INSET - club_x, LeagueColumns.MIN_CLUB_W),
		"cols": [
			{"key": "form", "label": "FORM", "right": form_right, "w": lane(limit),
				"form": true, "sort": false},
			{"key": "points", "label": "PTS", "right": right, "w": PTS_W},
		],
	}


static func mark_color(mark: String) -> Color:
	if mark == LeagueFormGuide.WIN:
		return UiChrome.C_LIVE
	if mark == LeagueFormGuide.DRAW:
		return UiChrome.C_SOFT
	return UiChrome.C_DANGER

