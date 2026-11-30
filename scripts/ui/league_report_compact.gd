class_name LeagueReportCompact
extends RefCounted


const GUTTER := 16.0
const COMPACT_H := 30.0
const COMPACT_GAP := 4.0
const MIN_COL := 460.0
const GRID_EDGE := 24.0
const NAME_INSET := 12.0
const SCORE_W := 54.0
const NAME_GAP := 8.0


static func grid(vp: Vector2, touch: bool = false) -> Dictionary:
	var room: float = vp.x - GRID_EDGE * 2.0
	var cols := 2 if room - GUTTER >= MIN_COL * 2.0 else 1
	var w: float = (room - GUTTER * float(cols - 1)) / float(cols)
	var xs: Array = []
	for i in range(cols):
		xs.append(GRID_EDGE + (w + GUTTER) * float(i))
	return {"cols": cols, "w": w, "x": xs, "h": UiChrome.tap_h(COMPACT_H, touch),
		"gap": COMPACT_GAP}


static func bands(rect: Rect2) -> Dictionary:
	var mid: float = rect.get_center().x
	var room: float = rect.size.x * 0.5 - NAME_INSET - SCORE_W * 0.5 - NAME_GAP
	return {"home_x": rect.position.x + NAME_INSET, "home_w": maxf(room, 40.0),
		"score_x": mid, "away_r": rect.end.x - NAME_INSET, "away_w": maxf(room, 40.0)}


static func cells(rect: Rect2, fixture: Dictionary, bold: Font) -> Dictionary:
	var place := bands(rect)
	var home: String = LeagueColumns.fit_name(str(fixture.get("home_name", "")), bold, 12,
		float(place["home_w"]))
	var away: String = LeagueColumns.fit_name(str(fixture.get("away_name", "")), bold, 12,
		float(place["away_w"]))
	var score := "%d  –  %d" % [int(fixture.get("home_goals", 0)),
		int(fixture.get("away_goals", 0))]
	var pens := LeagueCupView.score_suffix(fixture)
	if pens != "":
		score += "  " + pens
	return {
		"home": {"text": home, "x": float(place["home_x"]), "w": float(place["home_w"])},
		"score": {"text": score, "x": float(place["score_x"])},
		"away": {"text": away, "right": float(place["away_r"]), "w": float(place["away_w"])},
	}


static func block_fixture(report: Dictionary) -> Dictionary:
	var fx: Dictionary = (report.get("fixture", {}) as Dictionary).duplicate()
	fx["events"] = report.get("events", [])
	return fx


static func append_rows(items: Array, rows: Array, flags: Dictionary, vp: Vector2,
		touch: bool, start_y: float) -> float:
	var y := start_y
	var last_comp := ""
	var place := grid(vp, touch)
	var cols := int(place["cols"])
	var line_h := float(place["h"])
	var step := line_h + float(place["gap"])
	var col := 0
	for report in rows:
		var fx := block_fixture(report)
		var comp := str(fx.get("competition_id", ""))
		if bool(flags["mixed"]) and comp != last_comp:
			if col > 0:
				y += step
				col = 0
			last_comp = comp
			items.append({"id": "", "kind": "league_head", "competition": comp,
				"matchday": int(fx.get("matchday", 1)),
				"rect": Rect2(24.0, y, vp.x - 48.0, 16.0)})
			y += 18.0
		var row := Rect2(float((place["x"] as Array)[col]), y, float(place["w"]), line_h)
		items.append({"id": "match:" + str(fx.get("id", "")), "kind": "result",
			"compact": true, "report": report, "rect": row})
		col += 1
		if col >= cols:
			y += step
			col = 0
	if col > 0:
		y += step
	return y


# gd-tools: no cover start

static func draw(c: CanvasItem, cache: Dictionary, names: InterestNames, rect: Rect2,
		item: Dictionary, fonts: Dictionary, interest: Dictionary) -> void:
	var fx := block_fixture(item["report"])
	var bold: Font = fonts["bold"]
	UiChrome.panel(c, cache, rect, UiChrome.C_PANEL, 5)
	var base: float = rect.position.y + rect.size.y * 0.5 + 4.0
	var place := cells(rect, fx, bold)
	var home_id := str(fx.get("home_club_id", ""))
	var away_id := str(fx.get("away_club_id", ""))
	InterestNames.run(c, names, home_id, str(place["home"]["text"]),
		Vector2(float(place["home"]["x"]), base), 12,
		LeagueInterestMark.ink(interest, home_id), bold)
	UiChrome.text_c(c, float(place["score"]["x"]), base, str(place["score"]["text"]), 12,
		UiChrome.C_TEXT, bold)
	var away_text := str(place["away"]["text"])
	var away_w: float = UiChrome.text_width(bold, away_text, 12)
	InterestNames.run(c, names, away_id, away_text,
		Vector2(float(place["away"]["right"]) - away_w, base), 12,
		LeagueInterestMark.ink(interest, away_id), bold)

# gd-tools: no cover end
