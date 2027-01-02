class_name HudBannersBand
extends RefCounted


var touch := false


var chrome_hidden := false

func events(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, f_med: Font) -> void:
	if engine.phase == "goal":
		_goal(p, c, engine, f_bold, f_med)
	if engine.phase in ["half_time", "full_time", "et_break", "shootout"]:
		_break(p, c, engine, model, f_bold, f_med)

func _goal(p: HudPaint, c: CanvasItem, engine, f_bold: Font, f_med: Font) -> void:
	var gk: Dictionary = engine.last_goal
	if gk.is_empty():
		return
	var t: int = int(gk.get("team", 0))
	var bw: float = minf(720.0, p.vp.x - 48.0)
	var bh := 128.0
	var x := p.vp.x * 0.5 - bw * 0.5
	var y := p.vp.y * 0.5 - bh * 0.5 - 40
	p.panel(c, Color(0.02, 0.03, 0.04, 0.92), Rect2(x, y, bw, bh), 14, Color(1, 1, 1, 0.12))
	c.draw_rect(Rect2(x + 1, y + 1, 8, bh - 2), engine.teams[t]["data"]["color"])
	var gx: float = x + minf(200.0, bw * 0.28)
	p.text(c, Vector2(x + 32, y + 64), "GOAL", &"hero", Color(1, 1, 1), f_bold)
	var scorer_line := str(gk.get("scorer", ""))
	if bool(gk.get("own_goal", false)):
		scorer_line += " (OG)"
	p.text(c, Vector2(gx, y + 48), scorer_line, &"title", Color(1, 1, 1), f_bold)
	var team_name: String = engine.teams[t]["data"]["name"].to_upper()
	p.text(c, Vector2(gx, y + 72), "%s  ·  %d'" % [team_name, int(gk.get("minute", 0))], &"meta", Color(0.8, 0.85, 0.88), f_med)
	p.text(c, Vector2(gx, y + 98), "%s %d  –  %d %s" % [engine.teams[0]["data"]["abbr"], engine.score[0], engine.score[1], engine.teams[1]["data"]["abbr"]], &"lead", UiChrome.C_GOLD, f_bold)

func _break(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, f_med: Font) -> void:
	var sheet: Array = engine.goal_sheet
	var home_goals := 0
	var away_goals := 0
	for g in sheet:
		if int(g.get("team", 0)) == 0:
			home_goals += 1
		else:
			away_goals += 1


	var pens_vec: Vector2i = engine.shootout_pens()
	var state := {"home_goals": int(engine.score[0]), "away_goals": int(engine.score[1]),
		"pens_home": int(pens_vec.x), "pens_away": int(pens_vec.y),
		"shootout_done": int(pens_vec.x) >= 0,
		"abandoned": str(engine.abandon_reason) != "" or bool(engine.abandoned)}
	var consequence := CommentaryContext.break_line(model.narrative, str(engine.phase), state)
	var m: Dictionary = HudBreakPage.metrics(p.vp, home_goals, away_goals, consequence != "")
	var r: Rect2 = m["rect"]
	p.panel(c, Color(0.02, 0.03, 0.04, 0.94), r, 14, Color(1, 1, 1, 0.12))
	var cx: float = r.position.x + r.size.x * 0.5
	var title := break_title(str(engine.phase), str(engine.abandon_reason))
	p.text_c(c, cx, r.position.y + float(m["title_y"]), title, m["title_size"], UiChrome.C_GOLD, f_bold)
	var shown: Array = engine.shootout_score if engine.phase == "shootout" else engine.score
	p.text_c(c, cx, r.position.y + float(m["score_y"]), "%d  –  %d" % [shown[0], shown[1]], m["score_size"], UiChrome.C_TEXT, f_bold)
	var compact := bool(m["compact"])
	if not compact and r.size.y >= HudBreakPage.BASE_H:
		p.text_c(c, cx, r.position.y + float(m["abbr_y"]), "%s  ·  %s" % [engine.teams[0]["data"]["abbr"], engine.teams[1]["data"]["abbr"]], m["abbr_size"], UiChrome.C_DIM, f_med)

	if engine.phase != "shootout":
		_goals(p, c, engine, r, m, f_med)

	if bool(m.get("consequence", false)):
		var fitted := LeagueColumns.fit_name(consequence, f_bold, m["conseq_size"],
			r.size.x - 32.0, &"hud")
		p.text_c(c, cx, r.position.y + float(m["conseq_y"]), fitted,
			m["conseq_size"], UiChrome.C_GOLD, f_bold)


	var held: bool = engine.phase == "full_time" and model.result_hold
	var sub := break_hint(str(engine.phase), touch, chrome_hidden, held)
	var pens := pens_line(engine)
	if engine.phase == "full_time" and pens != "":
		sub = "%s  ·  %s" % [pens, sub]
	if float(m["sub_y"]) <= r.size.y - 4.0:
		p.text_c(c, cx, r.position.y + float(m["sub_y"]), sub, m["sub_size"], UiChrome.C_DIM, f_med)
	if break_restarts(str(engine.phase), touch, chrome_hidden, held):
		p.add_button("restart", r, sub, "")


static func break_title(phase: String, reason: String = "") -> String:
	if phase == "half_time":
		return "HALF TIME"
	if phase == "et_break":
		return "EXTRA TIME"
	if phase == "shootout":
		return "PENALTIES"
	if reason != "":
		return "ABANDONED"
	return "FULL TIME"


static func pens_line(engine) -> String:
	var tally: Array = engine.shootout_score
	if tally.size() < 2 or int(tally[0]) == int(tally[1]):
		return ""
	return "PENS %d – %d" % [int(tally[0]), int(tally[1])]


static func break_hint(phase: String, touch: bool, hidden: bool, held: bool) -> String:
	if phase == "half_time":
		return "SECOND HALF STARTS SHORTLY"
	if phase == "et_break":
		return "EXTRA TIME STARTS SHORTLY"
	if phase == "shootout":
		return "PENALTIES DECIDE IT"
	if held:
		if touch:
			return "TAP TO RETURN TO THE SEASON"
		return "PRESS SPACE TO RETURN TO THE SEASON"
	if not touch:
		return "PRESS R TO PLAY AGAIN"
	if hidden:
		return "TAP THE CARD TO PLAY AGAIN"
	return "TAP PLAY AGAIN"


static func break_restarts(phase: String, touch: bool, hidden: bool, held: bool) -> bool:
	return phase == "full_time" and touch and hidden and not held


func _goals(p: HudPaint, c: CanvasItem, engine, r: Rect2, m: Dictionary, f_med: Font) -> void:
	var rows: int = int(m["rows"])
	if rows <= 0:
		return
	var size: Variant = m["line_size"]
	var y0: float = r.position.y + float(m["rows_y"])
	var step: float = float(m["step"])
	if bool(m["compact"]):
		var entries: Array = []
		for g in engine.goal_sheet:
			entries.append(_entry(engine, g, true))
		var shown: int = mini(rows * int(m["per_row"]), entries.size())
		var overflow := overflow_label(engine, shown)
		for i in range(rows):
			var from: int = i * int(m["per_row"])
			var to: int = mini(from + int(m["per_row"]), shown)
			if from >= to:
				break
			var line := "  ·  ".join(entries.slice(from, to))
			if i == rows - 1 and overflow != "":
				line += "  " + overflow
			p.text_c(c, r.position.x + r.size.x * 0.5, y0 + step * float(i), line, size, UiChrome.C_TEXT, f_med)
		return
	var home: Array = []
	var away: Array = []
	for g in engine.goal_sheet:
		var entry := _entry(engine, g, false)
		if int(g.get("team", 0)) == 0:
			home.append(entry)
		else:
			away.append(entry)
	for i in range(rows):
		if i < home.size():
			var hl := str(home[i])
			if i == rows - 1 and home.size() > rows:
				hl += "  +%d" % (home.size() - rows)
			p.text(c, Vector2(r.position.x + 24.0, y0 + step * float(i)), hl, size, UiChrome.C_TEXT, f_med)
		if i < away.size():
			var al := str(away[i])
			if i == rows - 1 and away.size() > rows:
				al += "  +%d" % (away.size() - rows)
			p.text_r(c, r.end.x - 24.0, y0 + step * float(i), al, size, UiChrome.C_TEXT, f_med)

static func overflow_label(engine: MatchEngine, shown: int) -> String:
	var counts: Array = [0, 0]
	var hidden := 0
	for i in range(engine.goal_sheet.size()):
		if i < shown:
			continue
		var t: int = clampi(int((engine.goal_sheet[i] as Dictionary).get("team", 0)), 0, 1)
		counts[t] = int(counts[t]) + 1
		hidden += 1
	if hidden == 0:
		return ""
	var parts: Array = []
	for t in range(2):
		if int(counts[t]) > 0:
			parts.append("+%d %s" % [int(counts[t]), str(engine.teams[t]["data"]["abbr"])])
	return "  ".join(PackedStringArray(parts))


static func _entry(engine, g: Dictionary, with_club: bool) -> String:
	var name := str(g.get("scorer", "")).to_upper()
	if name == "":
		name = "UNKNOWN"
	if bool(g.get("own_goal", false)):
		name += " (OG)"
	var minute := int(g.get("minute", 0))
	if with_club:
		var t: int = clampi(int(g.get("team", 0)), 0, 1)
		return "%s %d'  %s" % [str(engine.teams[t]["data"]["abbr"]), minute, name]
	return "%d'  %s" % [minute, name]


static func intro_metrics(w: float) -> Dictionary:
	var name_role: StringName = &"section" if w < 540.0 else &"title"
	var eyebrow_y := 24.0
	var names_y: float = maxf(54.0, eyebrow_y + HudLayout.descent(&"label")
		+ 2.0 + HudLayout.px(name_role))
	var rows_y: float = maxf(76.0, names_y + HudLayout.descent(name_role)
		+ 2.0 + HudLayout.px(&"caption"))
	var stakes_y: float = maxf(102.0, rows_y + HudLayout.descent(&"caption")
		+ 2.0 + HudLayout.px(&"body"))
	var plain_h: float = maxf(96.0, rows_y + HudLayout.line_h(&"caption"))
	var stakes_h: float = maxf(118.0, stakes_y + HudLayout.line_h(&"body"))
	return {"name_role": name_role, "eyebrow": eyebrow_y, "names": names_y, "rows": rows_y,
		"stakes": stakes_y, "plain_h": plain_h, "stakes_h": stakes_h}


static func intro_layout(vp: Vector2, touch: bool, match_time: float, stakes: String,
		skip_armed: bool, replay_banner: float, in_highlight: bool,
		phase: String) -> Dictionary:
	var alpha: float = clampf(1.0 - (match_time - 5.5) / 2.0, 0.0, 1.0)
	var band_top: float = HudLayout.scoreboard_rect(vp).end.y + 34.0
	var band_bottom: float = HudLayout.hud_toggle_rect(vp, touch).position.y - 8.0
	var band_h: float = maxf(band_bottom - band_top, 0.0)
	var w: float = minf(690.0, vp.x - 48.0)
	var metrics := intro_metrics(w)
	var stakes_h: float = float(metrics["stakes_h"])
	var plain_h: float = float(metrics["plain_h"])
	var show_stakes: bool = stakes != "" and band_h >= stakes_h
	var h: float = stakes_h if show_stakes else plain_h
	var y: float = clampf(vp.y - 300.0, band_top, maxf(band_top, band_bottom - h))
	var blocked: bool = skip_armed or replay_banner > 0.0 or in_highlight \
		or phase in ["full_time", "half_time", "et_break", "shootout", "goal"]
	var show: bool = not blocked and alpha > 0.01
	return {
		"show": show, "alpha": alpha, "h": h, "y": y, "show_stakes": show_stakes,
		"x": 24.0 - (1.0 - alpha) * 30.0, "w": w,
		"band_top": band_top, "band_bottom": band_bottom,
	}


func intro(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext,
		f_bold: Font, f_med: Font) -> void:
	var stakes := CommentaryContext.stakes_subtitle(model.narrative)
	var lay: Dictionary = intro_layout(p.vp, touch, model.match_time, stakes,
		model.skip_armed, model.replay_banner, model.in_highlight, str(engine.phase))
	if not bool(lay["show"]):
		return
	var a := float(lay["alpha"])
	var w := float(lay["w"])
	var h := float(lay["h"])
	var x := float(lay["x"])
	var y := float(lay["y"])
	p.panel(c, Color(0.03, 0.05, 0.06, 0.94 * a), Rect2(x, y, w, h), 10,
		Color(1, 1, 1, 0.10 * a))
	var home: Dictionary = engine.teams[0]["data"]
	var away: Dictionary = engine.teams[1]["data"]
	c.draw_rect(Rect2(x + 1, y + 1, 6, h - 2), _alpha(home["color"], a))
	c.draw_rect(Rect2(x + w - 7, y + 1, 6, h - 2), _alpha(away["color"], a))
	var eyebrow := LeagueColumns.fit_name("FOOTBALL SIM  ·  %s  ·  %s  ·  %s" % [
		HudTopBand.billing_name(model.billing, engine), engine.venue().to_upper(),
		engine.venue_city().to_upper()], f_bold, &"label", w - 44.0, &"hud")
	var metrics := intro_metrics(w)
	var name_role: StringName = metrics["name_role"]
	p.text(c, Vector2(x + 22, y + float(metrics["eyebrow"])), eyebrow, &"label",
		_alpha(UiChrome.C_GOLD, a), f_bold)
	var name_y: float = y + float(metrics["names"])
	var name_room: float = maxf(w * 0.5 - 42.0, 0.0)
	var home_name := LeagueColumns.fit_name(str(home["name"]).to_upper(), f_bold,
		name_role, name_room, &"hud")
	var away_name := LeagueColumns.fit_name(str(away["name"]).to_upper(), f_bold,
		name_role, name_room, &"hud")
	p.text(c, Vector2(x + 22, name_y), home_name, name_role,
		_alpha(UiChrome.C_TEXT, a), f_bold)
	p.text_c(c, x + w * 0.5, name_y, "v", &"subhead", _alpha(UiChrome.C_DIM, a), f_med)
	p.text_r(c, x + w - 22, name_y, away_name, name_role,
		_alpha(UiChrome.C_TEXT, a), f_bold)
	var rows_y: float = y + float(metrics["rows"])
	var home_row := LeagueColumns.fit_name("%s  ·  %s" % [home["formation"],
		str(home["manager"]).to_upper()], f_med, &"caption", name_room, &"hud")
	var away_row := LeagueColumns.fit_name("%s  ·  %s" % [away["formation"],
		str(away["manager"]).to_upper()], f_med, &"caption", name_room, &"hud")
	p.text(c, Vector2(x + 22, rows_y), home_row, &"caption", _alpha(UiChrome.C_DIM, a), f_med)
	p.text_r(c, x + w - 22, rows_y, away_row, &"caption", _alpha(UiChrome.C_DIM, a), f_med)
	if bool(lay["show_stakes"]):
		var sub := LeagueColumns.fit_name(stakes, f_bold, &"body", w - 44.0, &"hud")
		p.text_c(c, x + w * 0.5, y + float(metrics["stakes"]), sub, &"body",
			_alpha(UiChrome.C_GOLD, a), f_bold)

func paused(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, f_med: Font) -> void:
	if not model.paused:
		return
	var docked: bool = chrome_hidden and engine.phase not in ["half_time", "full_time", "goal"]
	var w := 260.0
	var hint := "PRESS SPACE TO RESUME"
	if touch:
		hint = "TAP RESUME TO CARRY ON"
	if docked:
		w = 300.0
	var h := 54.0
	var x := p.vp.x * 0.5 - w * 0.5
	var y := p.vp.y * 0.5 - h * 0.5
	if engine.phase in ["goal", "half_time", "et_break", "shootout"]:
		y = 116.0
	var section_px: float = HudLayout.px(&"section")
	var caption_px: float = HudLayout.px(&"caption")
	var section_base: float = y + 5.0 + section_px
	var hint_base: float = section_base + HudLayout.descent(&"section") + 2.0 + caption_px
	if not docked:
		h = maxf(h, (hint_base - y) + HudLayout.descent(&"caption") + 3.0)
		if engine.phase not in ["goal", "half_time", "et_break", "shootout"]:
			y = p.vp.y * 0.5 - h * 0.5
		section_base = y + 5.0 + section_px
		hint_base = section_base + HudLayout.descent(&"section") + 2.0 + caption_px
	var r := Rect2(x, y, w, h)
	p.panel(c, Color(0.02, 0.03, 0.04, 0.88), r, 12, Color(0.96, 0.78, 0.30, 0.55))
	if docked:
		p.text(c, Vector2(x + 26, y + 33), "PAUSED", &"section", UiChrome.C_GOLD, f_bold)
		var door := Rect2(x + w - 140.0, y + 13.0, 116.0, 28.0)
		p.panel(c, Color(0.96, 0.78, 0.30, 0.16), door, 8, Color(0.96, 0.78, 0.30, 0.80))
		var resume_y: float = door.position.y + door.size.y * 0.5 \
			+ HudLayout.px(&"lead") * 0.36
		p.text_c(c, door.position.x + door.size.x * 0.5, resume_y, "RESUME", &"lead", UiChrome.C_GOLD, f_bold)
		p.add_button("pause", r, "RESUME", hint)
		return
	p.text_c(c, p.vp.x * 0.5, section_base, "PAUSED", &"section", UiChrome.C_GOLD, f_bold)
	p.text_c(c, p.vp.x * 0.5, hint_base, hint, &"caption", UiChrome.C_DIM, f_med)

func vignette(p: HudPaint, c: CanvasItem) -> void:

	c.draw_rect(Rect2(0, 0, p.vp.x, 3), Color(0, 0, 0, 0.35))
	c.draw_rect(Rect2(0, p.vp.y - 3, p.vp.x, 3), Color(0, 0, 0, 0.35))

static func _alpha(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, a)
