class_name HudRosterBand
extends RefCounted


const STAT_HEAD_ROLE := &"label"
const STAT_TEAM_ROLE := &"meta"
const STAT_LABEL_ROLE := &"caption"
const STAT_VALUE_ROLE := &"lead"
const MOMENTUM_ROLE := &"caption"
const STATUS_ROLE := &"label"
const STATUS_HINT_ROLE := &"caption"
const TOOLTIP_NAME_ROLE := &"subhead"
const TOOLTIP_META_ROLE := &"caption"
const TOOLTIP_OVR_ROLE := &"title"
const TOOLTIP_LABEL_ROLE := &"caption"
const TOOLTIP_VALUE_ROLE := &"caption"
const TOOLTIP_HINT_ROLE := &"caption"
const TOOLTIP_W := 258.0
const TOOLTIP_PAD := 14.0
const TOOLTIP_META_GAP := 2.0
const TOOLTIP_SECTION_GAP := 8.0
const TOOLTIP_COL_W := 39.0

var ui_scale := 1.0
var touch := false
var mouse := Vector2.ZERO


func w2s(p: HudPaint, c: CanvasItem, pos: Vector2) -> Vector2:
	return c.get_viewport().get_canvas_transform() * pos / maxf(ui_scale, 0.001)

static func label_blocked(box: Rect2, block: Rect2) -> bool:
	return block.has_area() and box.intersects(block)

func world_labels(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, block := Rect2()) -> void:
	var canvas := c.get_viewport().get_canvas_transform()
	var zoom: float = canvas.get_scale().x
	var s: float = maxf(ui_scale, 0.001)
	var show_names: bool = model.names_visible and (not p.compact() or zoom > 14.0)
	var ball_pos: Vector2 = engine.ball.pos
	var r: float = 0.86 * zoom * model.token_scale / s
	var ns: int = clampi(int(r * 0.95), 10, 24)


	var draw_num: bool = not p.compact() or r >= 6.0
	var was_quiet: bool = p.ink.quiet
	p.ink.quiet = true
	for pl in engine.players:
		if pl.sent_off:
			continue
		var near: bool = pl.pos.distance_to(ball_pos) < 26.0 or pl.id == model.focus_id or pl.id == model.hover_id
		var sp: Vector2 = w2s(p, c, pl.pos - Vector2(0, pl.z * 0.55))
		if sp.x < -40 or sp.x > p.vp.x + 40 or sp.y < -40 or sp.y > p.vp.y + 40:
			continue

		if not draw_num:
			continue
		var num := str(pl.number)
		var nw: float = f_bold.get_string_size(num, HORIZONTAL_ALIGNMENT_LEFT, -1, ns).x
		var ncol: Color = Color(1, 1, 1, 0.96) if pl.team == 0 else Color(0.08, 0.12, 0.16, 0.96)
		var kit: Dictionary = engine.teams[pl.team].get("kit", {})
		if pl.is_gk:
			ncol = Kits.ink(engine.teams[pl.team]["data"]["gk_color"])
		elif not kit.is_empty():
			ncol = Kits.ink(kit.get("shirt", engine.teams[pl.team]["data"]["color"]))
		var num_box := Rect2(sp.x - nw * 0.5, sp.y - ns * 0.75, nw, ns * 1.11)
		if not label_blocked(num_box, block):
			p.text(c, Vector2(sp.x - nw * 0.5, sp.y + ns * 0.36), num, ns, ncol, f_bold, 2, Color(0, 0, 0, 0.35))

		if show_names and near and pl.id != model.focus_id:
			var fs: int = clampi(int(zoom / s * 1.02), 9, 15)
			var sw: float = f_bold.get_string_size(pl.surname_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var ny: float = sp.y + r + fs * 0.95
			var name_box := Rect2(sp.x - sw * 0.5, ny - fs * 0.78, sw, fs * 1.05)
			if not label_blocked(name_box, block):
				p.text(c, Vector2(sp.x - sw * 0.5, ny), pl.surname_text(), fs, Color(0.97, 0.99, 0.99, 0.92), f_bold, 4, Color(0.00, 0.02, 0.02, 0.85))
	p.ink.quiet = was_quiet

func stats(p: HudPaint, c: CanvasItem, engine, f_bold: Font, f_med: Font, scroll: int = 0) -> void:
	var box := HudStatsPage.rect(p.vp)
	var w := box.size.x
	var x := box.position.x
	var y := box.position.y
	var rows := stat_rows(engine)
	var label_w: float = ChromeRhythm.width(f_bold, "MATCH STATS", STAT_HEAD_ROLE, &"hud")
	for row in rows:
		label_w = maxf(label_w, ChromeRhythm.width(f_med, str(row[0]), STAT_LABEL_ROLE, &"hud"))
	var val_w: float = maxf(
		ChromeRhythm.width(f_bold, str(engine.teams[0]["data"]["abbr"]), STAT_TEAM_ROLE, &"hud"),
		ChromeRhythm.width(f_bold, str(engine.teams[1]["data"]["abbr"]), STAT_TEAM_ROLE, &"hud"))
	for row in rows:
		val_w = maxf(val_w, ChromeRhythm.width(f_bold, str(row[1]), STAT_VALUE_ROLE, &"hud"))
		val_w = maxf(val_w, ChromeRhythm.width(f_bold, str(row[2]), STAT_VALUE_ROLE, &"hud"))
	var col_gap := 10.0
	var col_home: float = maxf(x + w * 0.40, x + 14.0 + label_w + col_gap + val_w * 0.5)
	var col_away: float = maxf(x + w * 0.72, col_home + val_w + col_gap)
	col_away = minf(col_away, x + w - 14.0 - val_w * 0.5)
	if col_away - col_home < val_w + 2.0:
		col_home = maxf(x + 14.0 + label_w + col_gap + val_w * 0.5,
			col_away - val_w - 2.0)
	p.panel(c, UiChrome.C_PANEL, box, 10, Color(1, 1, 1, 0.07))
	var head_y: float = y + HudStatsPage.header_baseline(0.0)
	p.text(c, Vector2(x + 14, head_y), "MATCH STATS", STAT_HEAD_ROLE, UiChrome.C_DIM, f_bold)

	p.text_c(c, col_home, head_y, engine.teams[0]["data"]["abbr"], STAT_TEAM_ROLE,
		engine.teams[0]["data"]["color"].lightened(0.35), f_bold)
	p.text_c(c, col_away, head_y, engine.teams[1]["data"]["abbr"], STAT_TEAM_ROLE,
		engine.teams[1]["data"]["color"].lightened(0.35), f_bold)
	var rule_y: float = y + HudStatsPage.rule_y(0.0)
	c.draw_line(Vector2(x + 14, rule_y), Vector2(x + w - 14, rule_y), Color(1, 1, 1, 0.07), 1)
	var window := HudStatsPage.window(p.vp, scroll)
	var shown: Array = rows.slice(window.x, window.y)
	var step := HudStatsPage.step(p.vp)
	var yy := y + HudStatsPage.rows_offset()
	for row in shown:
		p.text(c, Vector2(x + 14, yy), str(row[0]), STAT_LABEL_ROLE, UiChrome.C_DIM, f_med)
		p.text_c(c, col_home, yy, str(row[1]), STAT_VALUE_ROLE, UiChrome.C_TEXT, f_bold)
		p.text_c(c, col_away, yy, str(row[2]), STAT_VALUE_ROLE, UiChrome.C_TEXT, f_bold)
		c.draw_line(Vector2(x + 14, yy + 5), Vector2(x + w - 14, yy + 5), Color(1, 1, 1, 0.05), 1)
		yy += step
	if HudStatsPage.scroll_max(p.vp) > 0:
		stepper(p, c, window, f_bold)
	momentum(p, c, engine, f_bold, f_med)


static func stat_rows(engine: MatchEngine) -> Array:
	var s0: Dictionary = engine.stats[0]
	var s1: Dictionary = engine.stats[1]
	return [
		["SHOTS", str(s0["shots"]), str(s1["shots"])],
		["ON TARGET", str(s0["on_target"]), str(s1["on_target"])],
		["xG", "%.2f" % s0["xg"], "%.2f" % s1["xg"]],
		["CORNERS", str(s0["corners"]), str(s1["corners"])],
		["FOULS", str(s0["fouls"]), str(s1["fouls"])],
		["PASSES", "%d/%d" % [s0["passes_ok"], s0["passes"]], "%d/%d" % [s1["passes_ok"], s1["passes"]]],
	]


func stepper(p: HudPaint, c: CanvasItem, window: Vector2i, f_bold: Font) -> void:
	var rail := HudStatsPage.rail_rect(p.vp)
	var halves: Array = HudStatsPage.stepper_rects(p.vp)
	p.panel(c, Color(0.02, 0.04, 0.05, 0.88), rail, 6, Color(1, 1, 1, 0.12))
	var mid: float = rail.position.y + rail.size.y * 0.5
	c.draw_line(Vector2(rail.position.x + 4.0, mid), Vector2(rail.end.x - 4.0, mid), Color(1, 1, 1, 0.08), 1)
	var up_ready: bool = window.x > 0
	var down_ready: bool = window.y < HudStatsPage.ROWS
	_chevron(p, c, halves[0], -1, up_ready)
	_chevron(p, c, halves[1], 1, down_ready)
	p.add_button("stats:up", halves[0], "STATS UP", "")
	p.add_button("stats:down", halves[1], "STATS DOWN", "")


func _chevron(p: HudPaint, c: CanvasItem, r: Rect2, dir: int, ready: bool) -> void:
	var pointer: Vector2 = mouse / maxf(ui_scale, 0.001)
	var hot: bool = ready and r.has_point(pointer)
	var col: Color = UiChrome.C_TEXT if hot else (UiChrome.C_GOLD if ready else Color(1, 1, 1, 0.20))
	if hot:
		p.panel(c, Color(0.96, 0.78, 0.30, 0.14), r.grow(-1.0), 4, Color(0.96, 0.78, 0.30, 0.35))
	var cx: float = r.position.x + r.size.x * 0.5
	var cy: float = r.position.y + r.size.y * 0.5
	var half := 4.5
	var depth := 3.4 * float(dir)
	var tri := PackedVector2Array([
		Vector2(cx - half, cy - depth), Vector2(cx + half, cy - depth), Vector2(cx, cy + depth),
	])
	c.draw_colored_polygon(tri, col)


func momentum(p: HudPaint, c: CanvasItem, engine, f_bold: Font, f_med: Font) -> void:
	var box := HudStatsPage.rect(p.vp)
	var track := HudStatsPage.momentum_rect(p.vp)
	var rule_y := HudStatsPage.momentum_rule_y(p.vp)
	c.draw_line(Vector2(box.position.x + 14, rule_y), Vector2(box.end.x - 14, rule_y), Color(1, 1, 1, 0.07), 1)
	var label_y: float = HudStatsPage.momentum_label_y(p.vp)
	p.text(c, Vector2(box.position.x + 14, label_y), "MOMENTUM", MOMENTUM_ROLE, UiChrome.C_DIM, f_bold)
	var lvl: Vector2 = engine.momentum_level()
	var mid: float = track.position.x + track.size.x * 0.5
	var half: float = track.size.x * 0.5 - 1.0
	c.draw_rect(track, Color(1, 1, 1, 0.07))
	var c0: Color = engine.teams[0]["data"]["color"].lightened(0.25)
	var c1: Color = engine.teams[1]["data"]["color"].lightened(0.25)
	var w0: float = half * clampf(lvl.x, 0.0, 1.0)
	var w1: float = half * clampf(lvl.y, 0.0, 1.0)
	c.draw_rect(Rect2(mid - w0, track.position.y, w0, track.size.y), c0)
	c.draw_rect(Rect2(mid + 1.0, track.position.y, w1, track.size.y), c1)
	c.draw_rect(Rect2(mid - 1.0, track.position.y - 1.0, 2.0, track.size.y + 2.0), Color(1, 1, 1, 0.45))


	var lead: int = MatchStats.momentum_leader(lvl)
	var phrase: String = MatchStats.momentum_phrase(maxf(lvl.x, lvl.y))
	var label := "EVEN"
	var col := UiChrome.C_DIM
	var font: Font = f_med
	if lead >= 0 and phrase != "":
		label = "%s  %s" % [engine.teams[lead]["data"]["abbr"], phrase]


		col = engine.teams[lead]["data"]["color"].lightened(0.35)
		font = f_bold
	p.text_r(c, box.end.x - 14, label_y, label, MOMENTUM_ROLE, col, font)


static func status_baselines(vp: Vector2) -> Array:
	var bottom: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var font: Font = UiTypography.font(STATUS_ROLE)
	var hint_font: Font = UiTypography.font(STATUS_HINT_ROLE)
	var status_asc: float = ChromeRhythm.ascent(font, STATUS_ROLE, &"hud")
	var hint_asc: float = ChromeRhythm.ascent(hint_font, STATUS_HINT_ROLE, &"hud")
	var status_desc: float = ChromeRhythm.descent(font, STATUS_ROLE, &"hud")
	if HudLayout.is_compact(vp):
		return [bottom - 96.0]
	var second: float = bottom - 40.0
	var first: float = second - status_desc - 2.0 - hint_asc
	return [first, second]


static func _status_size(role: StringName) -> int:
	return UiTypography.hud_size(role)


static func _status_rect(vp: Vector2, font: Font, text: String, baseline: float) -> Rect2:
	var px: int = _status_size(STATUS_ROLE)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return Rect2(vp.x - 24.0 - w, baseline - font.get_ascent(px), w,
		font.get_ascent(px) + font.get_descent(px))


static func compact_status_baseline(vp: Vector2, font: Font, text: String) -> float:
	var base: float = float(status_baselines(vp)[0])
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
	if not _status_rect(vp, font, text, base).intersects(pill):
		return base
	var px: int = _status_size(STATUS_ROLE)
	var height: float = font.get_ascent(px) + font.get_descent(px)
	var bar_top: float = HudControlsPage.rect(vp, true).position.y
	var gap: float = minf(4.0, maxf(bar_top - pill.end.y - height, 0.0) * 0.5)
	return pill.end.y + gap + font.get_ascent(px)


static func compact_status_rect(vp: Vector2, font: Font, text: String) -> Rect2:
	return _status_rect(vp, font, text, compact_status_baseline(vp, font, text))


func status(p: HudPaint, c: CanvasItem, model: HudMatchContext, speed_label: String, f_bold: Font, f_med: Font, phase: String = "") -> void:
	var baselines: Array = status_baselines(p.vp)
	var label := state_label(model, speed_label, phase)
	var col := UiChrome.C_DIM
	if model.paused:
		col = UiChrome.C_GOLD
	elif is_over(phase):
		col = UiChrome.C_DIM
	elif model.skip_armed:
		col = UiChrome.C_LIVE
	elif model.mode != "full" and model.fast:
		col = Color(0.55, 0.82, 0.86)
	elif model.mode != "full":
		col = Color(0.62, 0.88, 0.66)
	if p.compact() or touch:
		var base: float
		if p.compact():
			base = compact_status_baseline(p.vp, f_bold, label)
		else:
			var bar: Rect2 = HudControlsPage.rect(p.vp, true)
			base = bar.position.y - 8.0 \
				- ChromeRhythm.descent(f_bold, STATUS_ROLE, &"hud")
		p.text_r(c, p.vp.x - 24.0, base, label, STATUS_ROLE, col, f_bold)
		return
	p.text_r(c, p.vp.x - 24.0, float(baselines[0]), label, STATUS_ROLE, col, f_bold)
	p.text_r(c, p.vp.x - 24.0, float(baselines[1]),
		"HOVER A PLAYER  ·  CLICK TO TRACK THEIR MATCH", STATUS_HINT_ROLE, UiChrome.C_DIM,
		f_med)


static func is_over(phase: String) -> bool:
	return phase == "full_time"


static func state_label(model: HudMatchContext, speed_label: String, phase: String = "") -> String:
	if model.paused:
		return "PAUSED"
	if is_over(phase):
		return "FULL TIME  ·  MATCH OVER"
	if model.skip_armed:
		return skip_label(model.engine)
	if model.mode != "full" and model.fast:
		return "%s  ·  SIMMING 24x" % Prefs.mode_label(model.mode)
	if model.mode != "full":
		return "%s  ·  LIVE" % Prefs.mode_label(model.mode)
	return "FULL MATCH  ·  %s" % speed_label


static func skip_label(engine: MatchEngine) -> String:
	var target := "HALF TIME" if engine == null or int(engine.half) <= 1 else "FULL TIME"
	return "SKIPPING  ·  TO %s" % target


static func tooltip_metrics() -> Dictionary:
	var name_font: Font = UiTypography.font(TOOLTIP_NAME_ROLE)
	var meta_font: Font = UiTypography.font(TOOLTIP_META_ROLE)
	var name_y: float = TOOLTIP_PAD * 0.5 + 2.0 \
		+ ChromeRhythm.ascent(name_font, TOOLTIP_NAME_ROLE, &"hud")
	var meta_y: float = name_y + ChromeRhythm.descent(name_font, TOOLTIP_NAME_ROLE, &"hud") \
		+ TOOLTIP_META_GAP + ChromeRhythm.ascent(meta_font, TOOLTIP_META_ROLE, &"hud")
	var meta_bottom: float = meta_y + ChromeRhythm.descent(meta_font, TOOLTIP_META_ROLE, &"hud")
	var label_y: float = meta_bottom + TOOLTIP_SECTION_GAP \
		+ ChromeRhythm.ascent(meta_font, TOOLTIP_LABEL_ROLE, &"hud")
	var bar_y: float = label_y + ChromeRhythm.descent(meta_font, TOOLTIP_LABEL_ROLE, &"hud") + 2.0
	var value_y: float = bar_y + 4.0 + 2.0 \
		+ ChromeRhythm.ascent(meta_font, TOOLTIP_VALUE_ROLE, &"hud")
	var value_bottom: float = value_y + ChromeRhythm.descent(meta_font, TOOLTIP_VALUE_ROLE, &"hud")
	var stats_y: float = value_bottom + TOOLTIP_SECTION_GAP \
		+ ChromeRhythm.ascent(meta_font, TOOLTIP_LABEL_ROLE, &"hud")
	var stats_bottom: float = stats_y + ChromeRhythm.descent(meta_font, TOOLTIP_META_ROLE, &"hud")
	var hint_y: float = stats_bottom + TOOLTIP_SECTION_GAP \
		+ ChromeRhythm.ascent(meta_font, TOOLTIP_HINT_ROLE, &"hud")
	var hint_bottom: float = hint_y + ChromeRhythm.descent(meta_font, TOOLTIP_HINT_ROLE, &"hud")
	return {
		"name_y": name_y, "meta_y": meta_y, "label_y": label_y, "bar_y": bar_y,
		"value_y": value_y, "stats_y": stats_y, "hint_y": hint_y,
		"height": hint_bottom + TOOLTIP_SECTION_GAP,
	}


func tooltip(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, f_med: Font) -> void:
	if model.hover_id < 0 or model.focus_id == model.hover_id:
		return
	var pl = engine.by_id.get(model.hover_id, null)
	if pl == null:
		return
	var m: Dictionary = tooltip_metrics()
	var w := TOOLTIP_W
	var h: float = float(m["height"])
	var floor_y: float = ChromeRhythm.usable_bottom(p.vp, DisplayCaps.safe_bottom(p.vp))
	var x: float = mouse.x + 18.0
	var y: float = mouse.y + 16.0
	if x + w > p.vp.x - 8:
		x = mouse.x - w - 18.0
	if y + h > floor_y - 8.0:
		y = mouse.y - h - 16.0
	y = clampf(y, 8.0, maxf(floor_y - 8.0 - h, 8.0))
	p.panel(c, Color(0.03, 0.05, 0.06, 0.97), Rect2(x, y, w, h), 10, Color(1, 1, 1, 0.14))
	var team: Dictionary = engine.teams[pl.team]["data"]
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 3), team["color"])
	p.text(c, Vector2(x + 14, y + float(m["name_y"])), pl.name, TOOLTIP_NAME_ROLE,
		UiChrome.C_TEXT, f_bold)
	p.text(c, Vector2(x + 14, y + float(m["meta_y"])),
		"%s  ·  %s  ·  #%d" % [team["name"].to_upper(), pl.pos_label, pl.number],
		TOOLTIP_META_ROLE, UiChrome.C_DIM, f_med)
	p.text_r(c, x + w - 14, y + float(m["name_y"]), str(pl.attr["ovr"]), TOOLTIP_OVR_ROLE,
		UiChrome.C_GOLD, f_bold)
	var attrs := [["PAC", "pac"], ["SHO", "sho"], ["PAS", "pas"], ["DRI", "dri"], ["DEF", "def"], ["PHY", "phy"]]
	if pl.is_gk:
		attrs = [["DIV", "div"], ["HAN", "han"], ["REF", "ref"]]
	var ax := x + 14.0
	var ay: float = y + float(m["label_y"])
	var bar_y: float = y + float(m["bar_y"])
	var value_y: float = y + float(m["value_y"])
	for a in attrs:
		var val: float = float(pl.gk[a[1]]) if pl.is_gk else float(pl.attr[a[1]])
		p.text(c, Vector2(ax, ay), a[0], TOOLTIP_LABEL_ROLE, UiChrome.C_DIM, f_bold)
		c.draw_rect(Rect2(ax, bar_y, 30, 4), Color(1, 1, 1, 0.08))
		c.draw_rect(Rect2(ax, bar_y, 30 * val / 100.0, 4), team["color"].lightened(0.15))
		p.text(c, Vector2(ax, value_y), str(int(val)), TOOLTIP_VALUE_ROLE, UiChrome.C_TEXT, f_bold)
		ax += TOOLTIP_COL_W
	var stats_y: float = y + float(m["stats_y"])
	p.text(c, Vector2(x + 14, stats_y), "PASSES", TOOLTIP_LABEL_ROLE, UiChrome.C_DIM, f_bold)
	p.text(c, Vector2(x + 62, stats_y), "%d/%d" % [pl.stats["passes_ok"], pl.stats["passes"]],
		TOOLTIP_VALUE_ROLE, UiChrome.C_TEXT, f_med)
	p.text(c, Vector2(x + 120, stats_y), "SHOTS", TOOLTIP_LABEL_ROLE, UiChrome.C_DIM, f_bold)
	p.text(c, Vector2(x + 162, stats_y), str(pl.stats["shots"]), TOOLTIP_VALUE_ROLE,
		UiChrome.C_TEXT, f_med)
	p.text(c, Vector2(x + 14, y + float(m["hint_y"])),
		"TAP TO TRACK THIS PLAYER" if touch else "CLICK TO TRACK THIS PLAYER",
		TOOLTIP_HINT_ROLE, UiChrome.C_GOLD, f_med)
