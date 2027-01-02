class_name HudBannersBand
extends RefCounted


const GOAL_ROLE := &"title"
const GOAL_COMPACT_ROLE := &"section"
const SCORER_ROLE := &"lead"
const SCORE_LINE_ROLE := &"body"
const META_ROLE := &"caption"
const INTRO_EYEBROW_ROLE := &"label"
const INTRO_NAME_ROLE := &"title"
const INTRO_NAME_COMPACT_ROLE := &"section"
const INTRO_V_ROLE := &"subhead"
const INTRO_ROW_ROLE := &"caption"
const INTRO_STAKES_ROLE := &"label"
const PAUSED_ROLE := &"section"
const PAUSED_DOOR_ROLE := &"lead"
const PAUSED_HINT_ROLE := &"caption"
const GOAL_PAD := 12.0
const LINE_AIR := 2.0
const INTRO_PAD_TOP := 10.0
const INTRO_PAD_BOTTOM := 10.0
const INTRO_GAP_EYEBROW := 6.0
const INTRO_GAP_NAME := 4.0
const INTRO_GAP_ROW := 6.0
const PAUSED_PAD_TOP := 8.0
const PAUSED_PAD_BOTTOM := 8.0
const PAUSED_AIR := 2.0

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
	var compact: bool = HudLayout.is_compact(p.vp)
	var title_role: StringName = GOAL_COMPACT_ROLE if compact else GOAL_ROLE
	var bw: float = minf(720.0, p.vp.x - 48.0)
	var title_px: int = UiTypography.hud_size(title_role)
	var title_w: float = f_bold.get_string_size("GOAL", HORIZONTAL_ALIGNMENT_LEFT, -1, title_px).x
	var gx: float = 32.0 + title_w + 24.0
	var pad: float = GOAL_PAD
	var right: float = pad
	var scorer_y: float = right + ChromeRhythm.ascent(f_bold, SCORER_ROLE, &"hud")
	right = scorer_y + ChromeRhythm.descent(f_bold, SCORER_ROLE, &"hud") + LINE_AIR
	var meta_y: float = right + ChromeRhythm.ascent(f_med, META_ROLE, &"hud")
	right = meta_y + ChromeRhythm.descent(f_med, META_ROLE, &"hud") + LINE_AIR
	var score_y: float = right + ChromeRhythm.ascent(f_bold, SCORE_LINE_ROLE, &"hud")
	right = score_y + ChromeRhythm.descent(f_bold, SCORE_LINE_ROLE, &"hud")
	var title_y: float = pad + ChromeRhythm.ascent(f_bold, title_role, &"hud")
	var bottom: float = maxf(title_y + ChromeRhythm.descent(f_bold, title_role, &"hud"), right)
	var bh: float = bottom + pad
	var x := p.vp.x * 0.5 - bw * 0.5
	var y := p.vp.y * 0.5 - bh * 0.5 - 40
	p.panel(c, Color(0.02, 0.03, 0.04, 0.92), Rect2(x, y, bw, bh), 14, Color(1, 1, 1, 0.12))
	c.draw_rect(Rect2(x + 1, y + 1, 8, bh - 2), engine.teams[t]["data"]["color"])
	var gx_abs: float = x + minf(gx, bw * 0.62)
	p.text(c, Vector2(x + 32, y + title_y), "GOAL", title_role, Color(1, 1, 1), f_bold)
	var scorer_line := str(gk.get("scorer", ""))
	if bool(gk.get("own_goal", false)):
		scorer_line += " (OG)"
	p.text(c, Vector2(gx_abs, y + scorer_y), scorer_line, SCORER_ROLE, Color(1, 1, 1), f_bold)
	var team_name: String = engine.teams[t]["data"]["name"].to_upper()
	p.text(c, Vector2(gx_abs, y + meta_y), "%s  ·  %d'" % [team_name, int(gk.get("minute", 0))],
		META_ROLE, Color(0.8, 0.85, 0.88), f_med)
	p.text(c, Vector2(gx_abs, y + score_y), "%s %d  –  %d %s" % [engine.teams[0]["data"]["abbr"], engine.score[0], engine.score[1], engine.teams[1]["data"]["abbr"]], SCORE_LINE_ROLE, UiChrome.C_GOLD, f_bold)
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
	p.text_c(c, cx, r.position.y + float(m["title_y"]), title, StringName(m["title_role"]),
		UiChrome.C_GOLD, f_bold)
	var shown: Array = engine.shootout_score if engine.phase == "shootout" else engine.score
	p.text_c(c, cx, r.position.y + float(m["score_y"]), "%d  –  %d" % [shown[0], shown[1]],
		StringName(m["score_role"]), UiChrome.C_TEXT, f_bold)
	var compact := bool(m["compact"])
	if not compact and r.size.y >= HudBreakPage.base_height(false):
		p.text_c(c, cx, r.position.y + float(m["abbr_y"]), "%s  ·  %s" % [engine.teams[0]["data"]["abbr"], engine.teams[1]["data"]["abbr"]], StringName(m["abbr_role"]), UiChrome.C_DIM, f_med)

	if engine.phase != "shootout":
		_goals(p, c, engine, r, m, f_med)

	if bool(m.get("consequence", false)):
		var conseq_role: StringName = StringName(m["conseq_role"])
		var conseq_px: int = UiTypography.hud_size(conseq_role)
		var fitted := _fit(consequence, f_bold, conseq_role, r.size.x - 32.0)
		p.text_c(c, cx, r.position.y + float(m["conseq_y"]), fitted, conseq_role,
			UiChrome.C_GOLD, f_bold)


	var held: bool = engine.phase == "full_time" and model.result_hold
	var sub := break_hint(str(engine.phase), touch, chrome_hidden, held)
	var pens := pens_line(engine)
	if engine.phase == "full_time" and pens != "":
		sub = "%s  ·  %s" % [pens, sub]
	if float(m["sub_y"]) <= r.size.y - 4.0:
		p.text_c(c, cx, r.position.y + float(m["sub_y"]), sub, StringName(m["sub_role"]),
			UiChrome.C_DIM, f_med)
	if break_restarts(str(engine.phase), touch, chrome_hidden, held):
		p.add_button("restart", r, sub, "")


static func _fit(s: String, font: Font, role: StringName, room: float) -> String:
	return ChromeRhythm.fit(s, font, role, room, &"hud")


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
	var role: StringName = StringName(m["line_role"])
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
			p.text_c(c, r.position.x + r.size.x * 0.5, y0 + step * float(i), line, role, UiChrome.C_TEXT, f_med)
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
			p.text(c, Vector2(r.position.x + 24.0, y0 + step * float(i)), hl, role, UiChrome.C_TEXT, f_med)
		if i < away.size():
			var al := str(away[i])
			if i == rows - 1 and away.size() > rows:
				al += "  +%d" % (away.size() - rows)
			p.text_r(c, r.end.x - 24.0, y0 + step * float(i), al, role, UiChrome.C_TEXT, f_med)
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


static func _intro_name_role(w: float) -> StringName:
	return INTRO_NAME_COMPACT_ROLE if w < 540.0 else INTRO_NAME_ROLE


static func _intro_offsets(w: float, show_stakes: bool) -> Dictionary:
	var name_role: StringName = _intro_name_role(w)
	var bold: Font = UiTypography.font(INTRO_NAME_ROLE)
	var med: Font = UiTypography.font(META_ROLE)
	var cursor: float = INTRO_PAD_TOP
	var eyebrow_y: float = cursor + ChromeRhythm.ascent(bold, INTRO_EYEBROW_ROLE, &"hud")
	cursor += ChromeRhythm.box_h(bold, INTRO_EYEBROW_ROLE, &"hud") + INTRO_GAP_EYEBROW
	var name_y: float = cursor + ChromeRhythm.ascent(bold, name_role, &"hud")
	cursor += ChromeRhythm.box_h(bold, name_role, &"hud") + INTRO_GAP_NAME
	var row_y: float = cursor + ChromeRhythm.ascent(med, INTRO_ROW_ROLE, &"hud")
	cursor += ChromeRhythm.box_h(med, INTRO_ROW_ROLE, &"hud") + INTRO_GAP_ROW
	var stakes_y := 0.0
	if show_stakes:
		stakes_y = cursor + ChromeRhythm.ascent(bold, INTRO_STAKES_ROLE, &"hud")
		cursor += ChromeRhythm.box_h(bold, INTRO_STAKES_ROLE, &"hud")
	return {
		"h": cursor + INTRO_PAD_BOTTOM,
		"eyebrow_y": eyebrow_y,
		"name_y": name_y,
		"row_y": row_y,
		"stakes_y": stakes_y,
		"name_role": name_role,
	}


static func intro_height(w: float, show_stakes: bool) -> float:
	return float(_intro_offsets(w, show_stakes)["h"])


static func intro_layout(vp: Vector2, touch: bool, match_time: float, stakes: String,
		skip_armed: bool, replay_banner: float, in_highlight: bool,
		phase: String) -> Dictionary:
	var alpha: float = clampf(1.0 - (match_time - 5.5) / 2.0, 0.0, 1.0)
	var band_top: float = HudLayout.scoreboard_rect(vp).end.y + 34.0
	var band_bottom: float = HudLayout.hud_toggle_rect(vp, touch).position.y - 8.0
	var band_h: float = maxf(band_bottom - band_top, 0.0)
	var w: float = minf(690.0, vp.x - 48.0)
	var pull_h: float = intro_height(w, stakes != "")
	var loose_h: float = intro_height(w, false)
	var show_stakes: bool = stakes != "" and band_h >= pull_h
	var h: float = pull_h if show_stakes else loose_h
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
	var show_stakes := bool(lay["show_stakes"])
	var off: Dictionary = _intro_offsets(w, show_stakes)
	p.panel(c, Color(0.03, 0.05, 0.06, 0.94 * a), Rect2(x, y, w, h), 10,
		Color(1, 1, 1, 0.10 * a))
	var home: Dictionary = engine.teams[0]["data"]
	var away: Dictionary = engine.teams[1]["data"]
	c.draw_rect(Rect2(x + 1, y + 1, 6, h - 2), _alpha(home["color"], a))
	c.draw_rect(Rect2(x + w - 7, y + 1, 6, h - 2), _alpha(away["color"], a))
	var eyebrow := _fit("FOOTBALL SIM  ·  %s  ·  %s  ·  %s" % [
		HudTopBand.billing_name(model.billing, engine), engine.venue().to_upper(),
		engine.venue_city().to_upper()], f_bold, INTRO_EYEBROW_ROLE, w - 44.0)
	p.text(c, Vector2(x + 22, y + float(off["eyebrow_y"])), eyebrow, INTRO_EYEBROW_ROLE,
		_alpha(UiChrome.C_GOLD, a), f_bold)
	var name_role: StringName = StringName(off["name_role"])
	var name_room: float = maxf(w * 0.5 - 42.0, 0.0)
	var home_name := _fit(str(home["name"]).to_upper(), f_bold, name_role, name_room)
	var away_name := _fit(str(away["name"]).to_upper(), f_bold, name_role, name_room)
	p.text(c, Vector2(x + 22, y + float(off["name_y"])), home_name, name_role,
		_alpha(UiChrome.C_TEXT, a), f_bold)
	p.text_c(c, x + w * 0.5, y + float(off["name_y"]), "v", INTRO_V_ROLE,
		_alpha(UiChrome.C_DIM, a), f_med)
	p.text_r(c, x + w - 22, y + float(off["name_y"]), away_name, name_role,
		_alpha(UiChrome.C_TEXT, a), f_bold)
	var home_row := _fit("%s  ·  %s" % [home["formation"],
		str(home["manager"]).to_upper()], f_med, INTRO_ROW_ROLE, name_room)
	var away_row := _fit("%s  ·  %s" % [away["formation"],
		str(away["manager"]).to_upper()], f_med, INTRO_ROW_ROLE, name_room)
	p.text(c, Vector2(x + 22, y + float(off["row_y"])), home_row, INTRO_ROW_ROLE,
		_alpha(UiChrome.C_DIM, a), f_med)
	p.text_r(c, x + w - 22, y + float(off["row_y"]), away_row, INTRO_ROW_ROLE,
		_alpha(UiChrome.C_DIM, a), f_med)
	if show_stakes:
		var sub := _fit(stakes, f_bold, INTRO_STAKES_ROLE, w - 44.0)
		p.text_c(c, x + w * 0.5, y + float(off["stakes_y"]), sub, INTRO_STAKES_ROLE,
			_alpha(UiChrome.C_GOLD, a), f_bold)


static func paused_height() -> float:
	var font: Font = UiTypography.font(PAUSED_ROLE)
	return PAUSED_PAD_TOP + ChromeRhythm.box_h(font, PAUSED_ROLE, &"hud") + PAUSED_AIR \
		+ ChromeRhythm.box_h(font, PAUSED_HINT_ROLE, &"hud") + PAUSED_PAD_BOTTOM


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
	var h: float = paused_height()
	var x := p.vp.x * 0.5 - w * 0.5
	var y := p.vp.y * 0.5 - h * 0.5
	if engine.phase in ["goal", "half_time", "et_break", "shootout"]:
		y = 116.0
	var r := Rect2(x, y, w, h)
	p.panel(c, Color(0.02, 0.03, 0.04, 0.88), r, 12, Color(0.96, 0.78, 0.30, 0.55))
	var head_y: float = y + PAUSED_PAD_TOP + ChromeRhythm.ascent(f_bold, PAUSED_ROLE, &"hud")
	if docked:
		p.text(c, Vector2(x + 26, head_y), "PAUSED", PAUSED_ROLE, UiChrome.C_GOLD, f_bold)
		var door_h: float = ChromeRhythm.box_h(f_bold, PAUSED_DOOR_ROLE, &"hud") + 10.0
		var door := Rect2(x + w - 140.0, y + (h - door_h) * 0.5, 116.0, door_h)
		p.panel(c, Color(0.96, 0.78, 0.30, 0.16), door, 8, Color(0.96, 0.78, 0.30, 0.80))
		var door_y: float = door.position.y + door.size.y * 0.5 \
			+ (ChromeRhythm.ascent(f_bold, PAUSED_DOOR_ROLE, &"hud") \
				- ChromeRhythm.descent(f_bold, PAUSED_DOOR_ROLE, &"hud")) * 0.5
		p.text_c(c, door.position.x + door.size.x * 0.5, door_y, "RESUME", PAUSED_DOOR_ROLE,
			UiChrome.C_GOLD, f_bold)
		p.add_button("pause", r, "RESUME", hint)
		return
	p.text_c(c, p.vp.x * 0.5, head_y, "PAUSED", PAUSED_ROLE, UiChrome.C_GOLD, f_bold)
	var hint_y: float = head_y + ChromeRhythm.descent(f_bold, PAUSED_ROLE, &"hud") \
		+ PAUSED_AIR + ChromeRhythm.ascent(f_med, PAUSED_HINT_ROLE, &"hud")
	p.text_c(c, p.vp.x * 0.5, hint_y, hint, PAUSED_HINT_ROLE, UiChrome.C_DIM, f_med)
func vignette(p: HudPaint, c: CanvasItem) -> void:

	c.draw_rect(Rect2(0, 0, p.vp.x, 3), Color(0, 0, 0, 0.35))
	c.draw_rect(Rect2(0, p.vp.y - 3, p.vp.x, 3), Color(0, 0, 0, 0.35))
static func _alpha(col: Color, a: float) -> Color:
	return Color(col.r, col.g, col.b, a)
