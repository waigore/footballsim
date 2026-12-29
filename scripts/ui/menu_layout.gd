class_name MenuLayout
extends RefCounted

const TITLE_AIR := 9.0
const TITLE_GAP := 8.0

const DOOR_MIN := 44.0
const DOOR_SLACK := 0.05
const DOOR_FLOOR := 36.0
const DOOR_MAX := 56.0
const DOOR_GAP_MAX := 12.0
const MIN_COL_W := 300.0
const MAX_COLS := 3

const TAGLINE_DROP := 25.0
const TAGLINE_SIZE := 13
const TAGLINE_AIR := 2.0
const RULE_DROP := 36.0
const RULE_W := 88.0
const TAGLINE := "PREMIER LEAGUE MATCH SIMULATOR"
const TAGLINE_FOOT := RULE_DROP + 3.0

const SIZES := [96, 72, 64, 56, 48, 40, 32]


static func door_ids(has_match_now: bool, has_season_now: bool = false) -> Array:
	var ids: Array = []
	if has_match_now:
		ids.append("resume")
	if has_season_now:
		ids.append("resume_season")
	ids.append("start")
	ids.append("new_league")
	ids.append("load_league")
	ids.append("custom_clubs")
	ids.append("custom_competitions")
	ids.append("settings")
	ids.append("quit")
	return ids


static func primary_id(has_match_now: bool, has_season_now: bool = false) -> String:
	if has_match_now:
		return "resume"
	if has_season_now:
		return "resume_season"
	return "start"


static func door_hints(has_match_now: bool, has_season_now: bool = false) -> Dictionary:
	var hints := {"start": "T", "new_league": "N", "load_league": "L", "custom_clubs": "C",
		"custom_competitions": "K", "settings": "S", "quit": "ESC"}
	if has_match_now:
		hints["resume"] = "ENTER"
		if has_season_now:
			hints["resume_season"] = "R"
	elif has_season_now:
		hints["resume_season"] = "ENTER"
	else:
		hints["start"] = "ENTER"
		hints["resume"] = ""
	return hints


static func door_label(id: String) -> String:
	if id == "resume":
		return "RESUME MATCH"
	if id == "resume_season":
		return "RESUME SEASON"
	if id == "new_league":
		return "NEW LEAGUE"
	if id == "load_league":
		return "LOAD LEAGUE"
	if id == "custom_clubs":
		return "CUSTOM CLUBS"
	if id == "custom_competitions":
		return "CUSTOM COMPETITIONS"
	if id == "settings":
		return "SETTINGS"
	if id == "quit":
		return "QUIT"
	return "START SIM"


static func layout(vp: Vector2, has_match_now: bool, has_season_now: bool = false,
		font: Font = null, bar_ready: bool = false) -> Dictionary:
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	if not bar_ready:
		return _fit(vp, has_match_now, has_season_now, font, floor_y, false)
	var content: float = StatusBarLayout.content_bottom(vp, DisplayCaps.safe_bottom(vp),
		UiTheme.medium(), true)
	var tall := _fit(vp, has_match_now, has_season_now, font, content, true)
	var title_ok: bool = int((tall["title"] as Dictionary).get("size", 0)) > 0
	if title_ok and not bool(tall["squeezed"]):
		return tall
	return _fit(vp, has_match_now, has_season_now, font, floor_y, false)


static func _fit(vp: Vector2, has_match_now: bool, has_season_now: bool, font: Font,
		floor_y: float, bar_shown: bool) -> Dictionary:
	var compact: bool = vp.y < 620.0
	var mx: float = ResponsiveGrid.MARGIN
	var ids := door_ids(has_match_now, has_season_now)
	var bottom_pad: float = 18.0 if compact else 60.0
	var usable: float = ResponsiveGrid.usable_width(vp)
	var grid := ResponsiveGrid.layout(vp, MIN_COL_W, MAX_COLS)
	var cols: int = int(grid["cols"])
	var max_cols: int = MAX_COLS
	if floor_y - bottom_pad < DOOR_MIN * float(ids.size()) and usable >= 412.0:
		max_cols = 2
	cols = mini(cols, max_cols)
	var w: float = float(grid["cell_w"])
	var n := 1.0
	var top := 8.0
	var gap := 0.0
	var h := DOOR_MIN
	var squeezed := false
	for try_cols in range(cols, max_cols + 1):
		var count := float(try_cols)
		w = (usable - ResponsiveGrid.GUTTER * (count - 1.0)) / count
		n = ceilf(float(ids.size()) / count)
		top = clampf(minf(vp.y * (0.40 if compact else 0.50),
			floor_y - bottom_pad - DOOR_MIN * n), 8.0, maxf(floor_y, 8.0))
		var avail: float = maxf(floor_y - top - bottom_pad, 0.0)
		var min_h: float = DOOR_MIN + DOOR_SLACK
		gap = clampf((avail - min_h * n) / maxf(n - 1.0, 1.0), 0.0, DOOR_GAP_MAX)
		h = clampf((avail - gap * (n - 1.0)) / n, min_h, DOOR_MAX)
		squeezed = false
		if h * n + gap * maxf(n - 1.0, 0.0) > avail:
			gap = 0.0
			if avail / n >= DOOR_MIN:
				h = min_h
			else:
				h = clampf(avail / n, DOOR_FLOOR, DOOR_MAX)
				squeezed = true
		cols = try_cols
		if h >= DOOR_MIN or try_cols >= max_cols:
			break
	gap = maxf(gap, DOOR_SLACK)
	var span_h: float = h * n + gap * maxf(n - 1.0, 0.0)
	if top + span_h > floor_y - bottom_pad:
		top = maxf(floor_y - bottom_pad - span_h, 0.0)
	var doors: Array = []
	for i in range(ids.size()):
		var col: int = i % cols
		var row: float = floorf(float(i) / float(cols))
		doors.append({"id": ids[i],
			"rect": Rect2(mx + float(col) * (w + ResponsiveGrid.GUTTER),
				top + row * (h + gap), w, h)})
	var span: float = usable
	return {"doors": doors, "title": title_pose(vp, top, compact, font),
		"bar_shown": bar_shown, "squeezed": squeezed,
		"cols": cols, "cell_w": w,
		"bar_column": Rect2(mx, 0.0, span, 0.0)}


static func title_pose(vp: Vector2, doors_top: float, compact: bool,
		font: Font = null) -> Dictionary:
	var short: bool = vp.y < 400.0
	var natural_y: float = vp.y * (0.22 if short else (0.28 if compact else 0.335))
	var ideal: int = 48 if short else (64 if compact else 96)

	var bold: Font = font if font != null else UiChrome.fonts()["bold"]
	var room: float = ResponsiveGrid.usable_width(vp)
	for candidate in SIZES:
		var size := int(candidate)
		if size > ideal or UiChrome.wordmark_width(size, bold) > room:
			continue
		var wants: Array = [false] if short else [true, false]
		var drop := tagline_drop(size, bold)
		for tagline in wants:
			var foot: float = drop + TAGLINE_FOOT - TAGLINE_DROP if bool(tagline) else 0.0
			var y: float = minf(natural_y, doors_top - TITLE_GAP - foot)
			if y - float(size) >= TITLE_AIR:
				return {"size": size, "y": y, "tagline": bool(tagline), "drop": drop,
					"rule": drop + RULE_DROP - TAGLINE_DROP, "foot": foot}
	return {"size": 0, "y": natural_y, "tagline": false, "drop": TAGLINE_DROP,
		"rule": RULE_DROP, "foot": 0.0}


static func tagline_drop(size: int, font: Font) -> float:
	return maxf(TAGLINE_DROP,
		font.get_descent(size) + TAGLINE_AIR + font.get_ascent(TAGLINE_SIZE))


static func door_rects(vp: Vector2, has_match_now: bool, has_season_now: bool = false) -> Array:
	return layout(vp, has_match_now, has_season_now)["doors"]
