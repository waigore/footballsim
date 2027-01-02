class_name HudRosterBand
extends RefCounted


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
			p.text_px(c, Vector2(sp.x - nw * 0.5, sp.y + ns * 0.36), num, ns, ncol, f_bold, 2, Color(0, 0, 0, 0.35))

		if show_names and near and pl.id != model.focus_id:
			var fs: int = clampi(int(zoom / s * 1.02), 9, 15)
			var sw: float = f_bold.get_string_size(pl.surname_text(), HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var ny: float = sp.y + r + fs * 0.95
			var name_box := Rect2(sp.x - sw * 0.5, ny - fs * 0.78, sw, fs * 1.05)
			if not label_blocked(name_box, block):
				p.text_px(c, Vector2(sp.x - sw * 0.5, ny), pl.surname_text(), fs, Color(0.97, 0.99, 0.99, 0.92), f_bold, 4, Color(0.00, 0.02, 0.02, 0.85))

func stats(p: HudPaint, c: CanvasItem, engine, f_bold: Font, f_med: Font, scroll: int = 0) -> void:
	var box := HudStatsPage.rect(p.vp)
	var w := box.size.x
	var x := box.position.x
	var y := box.position.y
	var head_px: int = UiTypography.hud_size(&"label")
	var head_w: float = f_bold.get_string_size("MATCH STATS", HORIZONTAL_ALIGNMENT_LEFT, -1, head_px).x
	var abbr0 := str(engine.teams[0]["data"]["abbr"])
	var abbr1 := str(engine.teams[1]["data"]["abbr"])
	var abbr_w: float = f_bold.get_string_size(abbr0, HORIZONTAL_ALIGNMENT_LEFT, -1, head_px).x
	var col_home := maxf(x + w * 0.40, x + 14.0 + head_w + 10.0 + abbr_w * 0.5)
	var col_away := x + w * 0.72
	p.panel(c, UiChrome.C_PANEL, box, 10, Color(1, 1, 1, 0.07))
	p.text(c, Vector2(x + 14, y + 21), "MATCH STATS", &"label", UiChrome.C_DIM, f_bold)

	p.text_c(c, col_home, y + 21, abbr0, &"label", engine.teams[0]["data"]["color"].lightened(0.35), f_bold)
	p.text_c(c, col_away, y + 21, abbr1, &"label", engine.teams[1]["data"]["color"].lightened(0.35), f_bold)
	c.draw_line(Vector2(x + 14, y + 28), Vector2(x + w - 14, y + 28), Color(1, 1, 1, 0.07), 1)
	var rows := stat_rows(engine)
	var window := HudStatsPage.window(p.vp, scroll)
	var shown: Array = rows.slice(window.x, window.y)
	var step := HudStatsPage.step(p.vp)
	var yy := y + 45.0
	for row in shown:
		p.text(c, Vector2(x + 14, yy), str(row[0]), &"caption", UiChrome.C_DIM, f_med)
		p.text_c(c, col_home, yy, str(row[1]), &"body", UiChrome.C_TEXT, f_bold)
		p.text_c(c, col_away, yy, str(row[2]), &"body", UiChrome.C_TEXT, f_bold)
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
	var label_y: float = rule_y + HudStatsPage.MOMENTUM_LABEL_Y
	p.text(c, Vector2(box.position.x + 14, label_y), "MOMENTUM", &"caption", UiChrome.C_DIM, f_bold)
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
	p.text_r(c, box.end.x - 14, label_y, label, &"caption", col, font)


static func status_baselines(vp: Vector2) -> Array:
	var y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 72.0
	if HudLayout.is_compact(vp):
		return [y - 24.0]
	var lead: float = HudLayout.line_h(&"label") + 2.0
	return [y + 16.0, y + 16.0 + lead]


static func _status_rect(vp: Vector2, font: Font, text: String, baseline: float) -> Rect2:
	var px: int = UiTypography.hud_size(&"label")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	return Rect2(vp.x - 24.0 - w, baseline - font.get_ascent(px), w,
		font.get_ascent(px) + font.get_descent(px))


static func compact_status_baseline(vp: Vector2, font: Font, text: String) -> float:
	var px: int = UiTypography.hud_size(&"label")
	var base: float = float(status_baselines(vp)[0])
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
	if not _status_rect(vp, font, text, base).intersects(pill):
		return base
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
	if p.compact():
		p.text_r(c, p.vp.x - 24.0, compact_status_baseline(p.vp, f_bold, label), label, &"label",
			col, f_bold)
		return
	p.text_r(c, p.vp.x - 24.0, float(baselines[0]), label, &"label", col, f_bold)
	p.text_r(c, p.vp.x - 24.0, float(baselines[1]),
		"HOVER A PLAYER  ·  CLICK TO TRACK THEIR MATCH", &"caption", UiChrome.C_DIM, f_med)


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


func tooltip(p: HudPaint, c: CanvasItem, engine: MatchEngine, model: HudMatchContext, f_bold: Font, f_med: Font) -> void:
	if model.hover_id < 0 or model.focus_id == model.hover_id:
		return
	var pl = engine.by_id.get(model.hover_id, null)
	if pl == null:
		return
	var w := 258.0
	var h := 128.0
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
	p.text(c, Vector2(x + 14, y + 26), pl.name, &"subhead", UiChrome.C_TEXT, f_bold)
	p.text(c, Vector2(x + 14, y + 42), "%s  ·  %s  ·  #%d" % [team["name"].to_upper(), pl.pos_label, pl.number], &"caption", UiChrome.C_DIM, f_med)
	p.text_r(c, x + w - 14, y + 28, str(pl.attr["ovr"]), &"title", UiChrome.C_GOLD, f_bold)
	var attrs := [["PAC", "pac"], ["SHO", "sho"], ["PAS", "pas"], ["DRI", "dri"], ["DEF", "def"], ["PHY", "phy"]]
	if pl.is_gk:
		attrs = [["DIV", "div"], ["HAN", "han"], ["REF", "ref"]]
	var ax := x + 14.0
	var ay := y + 62.0
	for a in attrs:
		var val: float = float(pl.gk[a[1]]) if pl.is_gk else float(pl.attr[a[1]])
		p.text(c, Vector2(ax, ay), a[0], &"caption", UiChrome.C_DIM, f_bold)
		c.draw_rect(Rect2(ax, ay + 5, 30, 4), Color(1, 1, 1, 0.08))
		c.draw_rect(Rect2(ax, ay + 5, 30 * val / 100.0, 4), team["color"].lightened(0.15))
		p.text(c, Vector2(ax, ay + 20), str(int(val)), &"caption", UiChrome.C_TEXT, f_bold)
		ax += 39.0
	p.text(c, Vector2(x + 14, y + 100), "PASSES", &"caption", UiChrome.C_DIM, f_bold)
	p.text(c, Vector2(x + 62, y + 100), "%d/%d" % [pl.stats["passes_ok"], pl.stats["passes"]], &"caption", UiChrome.C_TEXT, f_med)
	p.text(c, Vector2(x + 120, y + 100), "SHOTS", &"caption", UiChrome.C_DIM, f_bold)
	p.text(c, Vector2(x + 162, y + 100), str(pl.stats["shots"]), &"caption", UiChrome.C_TEXT, f_med)
	p.text(c, Vector2(x + 14, y + 118), "TAP TO TRACK THIS PLAYER" if touch else "CLICK TO TRACK THIS PLAYER", &"caption", UiChrome.C_GOLD, f_med)
