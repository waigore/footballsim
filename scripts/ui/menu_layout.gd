class_name MenuLayout
extends RefCounted

const TITLE_AIR := 9.0
const TITLE_GAP := 8.0

const DOOR_MIN := 44.0
const DOOR_SLACK := 0.05
const DOOR_FLOOR := 36.0
const DOOR_MAX := 56.0
const DOOR_GAP_MAX := 12.0
const COL_GAP := 12.0
const COL_MIN := 200.0
const COL_MAX := 300.0
const TITLE_ROOM := 120.0

const TAGLINE_DROP := 25.0
const TAGLINE_SIZE := &"meta"
const TAGLINE_AIR := 2.0
const RULE_DROP := 36.0
const RULE_W := 88.0
const TAGLINE := "PREMIER LEAGUE MATCH SIMULATOR"
const TAGLINE_FOOT := RULE_DROP + 3.0

const TITLE_ROLE := &"hero"
const TITLE_ROLES: Array = [&"hero", &"headline", &"title", &"section", &"subhead", &"lead"]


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
	var mx: float = clampf(vp.x * 0.07, 24.0, 96.0)
	var ids := door_ids(has_match_now, has_season_now)
	var bottom_pad: float = 18.0 if compact else 60.0
	var cols := columns(vp, ids.size(), bottom_pad, mx, floor_y)
	var n: float = ceilf(float(ids.size()) / float(cols))
	var w: float = minf(340.0, vp.x - 2.0 * mx) if cols == 1 \
		else minf(COL_MAX, (vp.x - 2.0 * mx - COL_GAP) * 0.5)

	var top: float = clampf(minf(vp.y * (0.40 if compact else 0.50),
		floor_y - bottom_pad - DOOR_MIN * n), 8.0, maxf(floor_y, 8.0))
	var avail: float = maxf(floor_y - top - bottom_pad, 0.0)

	var min_h: float = DOOR_MIN + DOOR_SLACK
	var gap: float = clampf((avail - min_h * n) / maxf(n - 1.0, 1.0), 0.0, DOOR_GAP_MAX)
	var h: float = clampf((avail - gap * (n - 1.0)) / n, min_h, DOOR_MAX)
	var squeezed := false
	if h * n + gap * maxf(n - 1.0, 0.0) > avail:
		gap = 0.0
		if avail / n >= DOOR_MIN:
			h = min_h
		else:
			h = clampf(avail / n, DOOR_FLOOR, DOOR_MAX)
			squeezed = true
	gap = maxf(gap, DOOR_SLACK)
	var span_h: float = h * n + gap * maxf(n - 1.0, 0.0)
	if span_h > avail:
		top = maxf(floor_y - bottom_pad - span_h, 0.0)
	var doors: Array = []
	for i in range(ids.size()):
		var col := float(i % cols)
		var row := floorf(float(i) / float(cols))
		doors.append({"id": ids[i],
			"rect": Rect2(mx + col * (w + COL_GAP), top + row * (h + gap), w, h)})
	var span: float = w if cols == 1 else 2.0 * w + COL_GAP
	return {"doors": doors, "title": title_pose(vp, top, compact, font),
		"bar_shown": bar_shown, "squeezed": squeezed,
		"bar_column": Rect2(mx, 0.0, span, 0.0)}


static func columns(vp: Vector2, count: int, bottom_pad: float, mx: float,
		floor_y: float) -> int:
	if floor_y - bottom_pad - DOOR_MIN * float(count) >= TITLE_ROOM:
		return 1
	if vp.x - 2.0 * mx < 2.0 * COL_MIN + COL_GAP:
		return 1
	return 2


static func title_pose(vp: Vector2, doors_top: float, compact: bool,
		font: Font = null) -> Dictionary:
	var short: bool = vp.y < 400.0
	var natural_y: float = vp.y * (0.22 if short else (0.28 if compact else 0.335))

	var bold: Font = font if font != null else UiChrome.fonts()["bold"]
	var room: float = vp.x - 2.0 * clampf(vp.x * 0.07, 24.0, 96.0)
	for candidate in TITLE_ROLES:
		var role: StringName = candidate
		var size: int = UiTypography.size(role)
		if UiChrome.wordmark_width(role, bold) > room:
			continue
		var wants: Array = [false] if short else [true, false]
		var drop := tagline_drop(role, bold)
		for tagline in wants:
			var foot: float = drop + TAGLINE_FOOT - TAGLINE_DROP if bool(tagline) else 0.0
			var y: float = minf(natural_y, doors_top - TITLE_GAP - foot)
			if y - float(size) >= TITLE_AIR:
				return {"size": size, "y": y, "tagline": bool(tagline), "drop": drop,
					"rule": drop + RULE_DROP - TAGLINE_DROP, "foot": foot}
	return {"size": 0, "y": natural_y, "tagline": false, "drop": TAGLINE_DROP,
		"rule": RULE_DROP, "foot": 0.0}


static func tagline_drop(size: Variant, font: Font) -> float:
	return maxf(TAGLINE_DROP,
		ChromeRhythm.descent(font, size) + TAGLINE_AIR
		+ ChromeRhythm.ascent(font, TAGLINE_SIZE))


static func door_rects(vp: Vector2, has_match_now: bool, has_season_now: bool = false) -> Array:
	return layout(vp, has_match_now, has_season_now)["doors"]
