class_name LeagueColumns
extends RefCounted


const COMPACT_COLS := [
	{"key": "position", "label": "#", "num": false},
	{"key": "club", "label": "CLUB", "num": false},
	{"key": "played", "label": "P", "num": true},
	{"key": "won", "label": "W", "num": true},
	{"key": "drawn", "label": "D", "num": true},
	{"key": "lost", "label": "L", "num": true},
	{"key": "gf", "label": "GF", "num": true},
	{"key": "ga", "label": "GA", "num": true},
	{"key": "gd", "label": "GD", "num": true},
	{"key": "points", "label": "PTS", "num": true},
]


const FULL_COLS := [
	{"key": "position", "label": "#", "num": false},
	{"key": "club", "label": "CLUB", "num": false},
	{"key": "played", "label": "P", "num": true, "group": "OVERALL"},
	{"key": "won", "label": "W", "num": true, "group": "OVERALL"},
	{"key": "drawn", "label": "D", "num": true, "group": "OVERALL"},
	{"key": "lost", "label": "L", "num": true, "group": "OVERALL"},
	{"key": "gf", "label": "GF", "num": true, "group": "OVERALL"},
	{"key": "ga", "label": "GA", "num": true, "group": "OVERALL"},
	{"key": "gd", "label": "GD", "num": true, "group": "OVERALL"},
	{"key": "points", "label": "PTS", "num": true, "group": "OVERALL"},
	{"key": "home_played", "label": "P", "num": true, "group": "HOME"},
	{"key": "home_won", "label": "W", "num": true, "group": "HOME"},
	{"key": "home_drawn", "label": "D", "num": true, "group": "HOME"},
	{"key": "home_lost", "label": "L", "num": true, "group": "HOME"},
	{"key": "home_gf", "label": "GF", "num": true, "group": "HOME"},
	{"key": "home_ga", "label": "GA", "num": true, "group": "HOME"},
	{"key": "away_played", "label": "P", "num": true, "group": "AWAY"},
	{"key": "away_won", "label": "W", "num": true, "group": "AWAY"},
	{"key": "away_drawn", "label": "D", "num": true, "group": "AWAY"},
	{"key": "away_lost", "label": "L", "num": true, "group": "AWAY"},
	{"key": "away_gf", "label": "GF", "num": true, "group": "AWAY"},
	{"key": "away_ga", "label": "GA", "num": true, "group": "AWAY"},
]


const POS_INDENT := 10.0
const CLUB_INDENT := 32.0

const NUM_W := 26.0
const NUM_GAP := 10.0

const FULL_NUM_W := 28.0
const FULL_NUM_GAP := 2.0

const FULL_PITCH_FLOOR := FULL_NUM_W + FULL_NUM_GAP

const FULL_CLUB_PAD := 32.0
const FULL_CLUB_CAP := 0.30

const CLUB_LABEL_SIZE := &"label"

const ZEBRA_ALPHA := 0.035


const MIN_NUM_W := 18.0
const MIN_GAP := 4.0

const TAIL := 10.0


const MIN_CLUB_W := 100.0


const CLUB_SHARE := 0.42
const MAX_CLUB_W := 460.0


static func numbers(cols: Array) -> Array:
	var out: Array = []
	for col in cols:
		if bool(col["num"]):
			out.append(col)
	return out


static func min_row(cols: Array, club_min: float = MIN_CLUB_W) -> float:
	var n := float(maxi(numbers(cols).size(), 1))
	return CLUB_INDENT + club_min + n * (MIN_NUM_W + MIN_GAP) + TAIL


static func of(row: Rect2, cols: Array, club_min: float = MIN_CLUB_W,
		club_share: float = CLUB_SHARE) -> Dictionary:
	var boxes := numbers(cols)
	var club_x := row.position.x + CLUB_INDENT
	var right := row.end.x - TAIL
	var n := float(maxi(boxes.size(), 1))
	var room := right - club_x
	var floor_pitch := MIN_NUM_W + MIN_GAP
	var club_w := clampf(room * club_share, club_min, MAX_CLUB_W)
	club_w = minf(club_w, maxf(room - n * floor_pitch, club_min))
	var pitch := maxf((room - club_w) / n, floor_pitch)
	var gap := clampf(pitch - NUM_W, MIN_GAP, NUM_GAP)
	var w := pitch - gap
	var rail: Array = []
	for i in range(boxes.size()):
		var col: Dictionary = boxes[i]
		rail.append({
			"key": str(col["key"]), "label": str(col["label"]),
			"right": right - float(boxes.size() - 1 - i) * pitch, "w": w,
		})
	return {
		"pos_x": row.position.x + POS_INDENT,
		"club_x": club_x,
		"club_w": club_w,
		"cols": rail,
	}


static func numeric(cols: Array) -> int:
	return numbers(cols).size()


static func full_min_row(club_min: float) -> float:
	return CLUB_INDENT + club_min + float(numeric(FULL_COLS)) * (FULL_NUM_W + FULL_NUM_GAP)


static func widest_club(rows: Array) -> float:
	var font := UiTheme.bold()
	if font == null:
		return 0.0
	var widest := 0.0
	for row in rows:
		var label := club_label(row as Dictionary)
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1,
			UiTypography.size(CLUB_LABEL_SIZE)).x
		widest = maxf(widest, w)
	return widest


static func full_of(row: Rect2, club_min: float, widest := 0.0) -> Dictionary:
	var pos_x := row.position.x + POS_INDENT
	var club_x := row.position.x + CLUB_INDENT
	var right := row.end.x
	var n := float(maxi(numeric(FULL_COLS), 1))
	var room := right - club_x
	var club_w := clampf(widest + FULL_CLUB_PAD, club_min, row.size.x * FULL_CLUB_CAP)
	club_w = snappedf(minf(club_w, maxf(room - n * FULL_PITCH_FLOOR, club_min)), 0.25)
	var pitch := snappedf(maxf((room - club_w) / n, FULL_PITCH_FLOOR), 0.25)
	var w := pitch - FULL_NUM_GAP
	var out := {"pos_x": pos_x, "club_x": club_x, "club_w": club_w, "cols": []}
	var x := club_x + club_w
	for col in FULL_COLS:
		if bool(col["num"]):
			out["cols"].append({"key": str(col["key"]), "label": str(col["label"]),
				"right": x + w, "w": w, "group": str(col.get("group", ""))})
			x += pitch
	return out


static func club_label(row: Dictionary) -> String:
	var name := str(row.get("club_name", "")).strip_edges()
	if name == "":
		name = str(row.get("club_abbr", ""))
	if bool(row.get("filial", false)):
		if LeagueTiers.country_of(str(row.get("competition_id", ""))) == "Italy":
			return name + " · U23"
		return name + " · FILIAL"
	return name


static func text(row: Dictionary, key: String) -> String:
	if key == "gd":
		return "%+d" % (int(row.get("gf", 0)) - int(row.get("ga", 0)))
	return "%d" % int(row.get(key, 0))


static func fit_name(s: String, font: Font, size: Variant, max_w: float,
		surface: StringName = &"chrome") -> String:
	if font == null or max_w <= 0.0:
		return s
	var px := UiTypography.resolve(size, surface)
	if font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
		return s
	var cut := s
	while cut.length() > 1:
		cut = cut.substr(0, cut.length() - 1).strip_edges()
		var probe := cut + "…"
		if font.get_string_size(probe, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= max_w:
			return probe
	return "…"


static func fit_caption(s: String, font: Font, size: Variant, room: float,
		surface: StringName = &"chrome") -> String:
	if s == "" or room <= 0.0:
		return ""
	return fit_name(s, font, size, room, surface)
