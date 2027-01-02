class_name LeagueReportCompact
extends RefCounted


const GUTTER := 16.0
const COMPACT_H := 30.0
const COMPACT_GAP := 4.0
const MIN_COL := 460.0
const GRID_EDGE := 24.0
const NAME_INSET := 12.0
const NAME_SIZE := ReportChrome.RESULT_SIZE
const SCORE_W := 54.0
const NAME_GAP := 8.0
const KICK_INSET := 8.0


static func name_px() -> int:
	return UiTypography.size(NAME_SIZE)


static func row_h(touch: bool = false) -> float:
	var fit: float = maxf(ChromeRhythm.box_h(UiTheme.bold(), NAME_SIZE),
		float(name_px()) * 1.4) + ChromeRhythm.INSET_Y * 2.0
	return UiChrome.tap_h(maxf(COMPACT_H, fit), touch)


static func grid(vp: Vector2, touch: bool = false) -> Dictionary:
	var room: float = vp.x - GRID_EDGE * 2.0
	var cols := 2 if room - GUTTER >= MIN_COL * 2.0 else 1
	var w: float = (room - GUTTER * float(cols - 1)) / float(cols)
	var xs: Array = []
	for i in range(cols):
		xs.append(GRID_EDGE + (w + GUTTER) * float(i))
	return {"cols": cols, "w": w, "x": xs, "h": row_h(touch), "gap": COMPACT_GAP}


static func bands(rect: Rect2, lead: float = 0.0, trail: float = 0.0) -> Dictionary:
	var mid: float = rect.get_center().x
	var home_x: float = rect.position.x + NAME_INSET + lead
	var away_r: float = rect.end.x - NAME_INSET - trail
	var home_w: float = maxf(mid - NAME_GAP - SCORE_W * 0.5 - home_x, 40.0)
	var away_w: float = maxf(away_r - mid - NAME_GAP - SCORE_W * 0.5, 40.0)
	return {"home_x": home_x, "home_w": home_w, "score_x": mid, "away_r": away_r,
		"away_w": away_w}


static func pair_bands(rect: Rect2, pot_w: float) -> Dictionary:
	var mid: float = rect.get_center().x
	var home_x: float = rect.position.x + NAME_INSET + pot_w
	var away_r: float = rect.end.x - NAME_INSET
	return {"pot_x": rect.position.x + NAME_INSET, "home_x": home_x,
		"home_w": maxf(mid - NAME_GAP - home_x, 60.0), "score_x": mid,
		"away_r": away_r, "away_w": maxf(away_r - mid - NAME_GAP, 60.0)}


static func kick_lead(font: Font, kicks: Array, px: int) -> float:
	var widest := 0.0
	for kick in kicks:
		var text := str(kick)
		if text != "":
			widest = maxf(widest, InterestNames.width(font, text, px))
	if widest <= 0.0:
		return 0.0
	return maxf(KICK_INSET * 2.0 + widest - NAME_INSET, 0.0)


static func cells(rect: Rect2, fixture: Dictionary, bold: Font, lead: float = 0.0,
		trail: float = 0.0) -> Dictionary:
	var place := bands(rect, lead, trail)
	var home: String = LeagueColumns.fit_name(str(fixture.get("home_name", "")), bold, NAME_SIZE,
		float(place["home_w"]))
	var away: String = LeagueColumns.fit_name(str(fixture.get("away_name", "")), bold, NAME_SIZE,
		float(place["away_w"]))
	return {
		"home": {"text": home, "x": float(place["home_x"]), "w": float(place["home_w"]),
			"flag": EntityLabel.club_flag(str(fixture.get("home_club_id", "")))},
		"score": {"text": "%d  –  %d" % [int(fixture.get("home_goals", 0)),
			int(fixture.get("away_goals", 0))], "x": float(place["score_x"])},
		"away": {"text": away, "right": float(place["away_r"]), "w": float(place["away_w"]),
			"flag": EntityLabel.club_flag(str(fixture.get("away_club_id", "")))},
	}


static func block_fixture(report: Dictionary) -> Dictionary:
	var fx: Dictionary = (report.get("fixture", {}) as Dictionary).duplicate()
	fx["events"] = report.get("events", [])
	return fx


static func append_rows(items: Array, rows: Array, flags: Dictionary, vp: Vector2,
		touch: bool, start_y: float) -> float:
	var y := start_y
	var last_comp := ""
	var last_day := ""
	var place := grid(vp, touch)
	var cols := int(place["cols"])
	var line_h := float(place["h"])
	var col := 0
	var row_top := y
	var tallest := 0.0
	var days := {}
	for report in rows:
		days[str((report.get("fixture", {}) as Dictionary).get("kickoff", ""))] = true
	var span := days.size() > 1
	for report in rows:
		var fx := block_fixture(report)
		var comp := str(fx.get("competition_id", ""))
		var day := str(fx.get("kickoff", ""))
		if (bool(flags["mixed"]) and comp != last_comp) or (span and day != last_day):
			if col > 0:
				y = row_top + tallest + float(place["gap"])
				col = 0
				tallest = 0.0
			last_comp = comp
			last_day = day
			var door := str(fx.get("comp_door", ""))
			var head_h: float = ReportBoard.head_band_h()
			if door != "" and touch:
				head_h = maxf(head_h, UiChrome.TAP_H)
			items.append({"id": door, "kind": "league_head", "competition": comp,
				"clickable": door != "",
				"matchday": int(fx.get("matchday", 1)), "day": day if span else "",
				"rect": Rect2(24.0, y, vp.x - 48.0, head_h)})
			y += head_h
			row_top = y
		if col == 0:
			row_top = y
		var tagged := str(fx.get("storyline_tag", "")) != ""
		var has_sub := tagged or str(fx.get("storyline_cue_compact", "")) != ""
		var extra := 0.0
		if has_sub:
			var sub_y := StoryCue.subline_y(line_h, line_h, true, UiTheme.bold(), name_px())
			extra = maxf(0.0, sub_y + StoryPill.height_for() + StoryCue.BOTTOM_PAD - line_h)
		var h := line_h + extra
		var row := Rect2(float((place["x"] as Array)[col]), y, float(place["w"]), h)
		items.append({"id": "match:" + str(fx.get("id", "")), "kind": "result",
			"compact": true, "report": report, "rect": row, "base_h": line_h})
		tallest = maxf(tallest, h)
		col += 1
		if col >= cols:
			y = row_top + tallest + float(place["gap"])
			col = 0
			tallest = 0.0
	if col > 0:
		y = row_top + tallest + float(place["gap"])
	return y
