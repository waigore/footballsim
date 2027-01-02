class_name HudDugout
extends RefCounted


const PAD := 14.0
const COL_GAP := 16.0
const MAX_W := 760.0
const MIN_W := 520.0
const MAX_H := 392.0
const STACK_W := 520.0
const STACK_LEAD := 10.0
const TITLE_ROLE := &"label"
const HEAD_ROLE := &"label"
const ROW_ROLE := &"body"
const ROW_DIM_ROLE := &"caption"
const FOOT_ROLE := &"caption"
const TITLE_PAD_TOP := 9.0
const HEAD_GAP := 7.0
const FOOT_PAD := 6.0
const HINT_EMPTY := "No manager calls yet."
const HINT_REACT := "Managers react from %d' to goals, red cards, tired legs and half-time; subs from %d'."
const FOOT_DISMISS := "PRESS D OR CLOSE TO DISMISS · HIDE HUD ALSO CLOSES"
const FOOT_SCROLL := "SWIPE OR SCROLL · MORE BELOW"

var open := false
var scroll := 0
var box := Rect2()

var panel_col := UiChrome.C_PANEL
var gold := Color.WHITE
var ink := Color.WHITE
var dim := Color.GRAY


static func metrics() -> Dictionary:
	var title_font: Font = UiTypography.font(TITLE_ROLE)
	var title_base: float = TITLE_PAD_TOP \
		+ ChromeRhythm.ascent(title_font, TITLE_ROLE, &"hud")
	var row_font: Font = UiTypography.font(ROW_ROLE)
	var row_box: float = ChromeRhythm.box_h(row_font, ROW_ROLE, &"hud")
	var row_asc: float = ChromeRhythm.ascent(row_font, ROW_ROLE, &"hud")
	var head_font: Font = UiTypography.font(HEAD_ROLE)
	var head_asc: float = ChromeRhythm.ascent(head_font, HEAD_ROLE, &"hud")
	var head_desc: float = ChromeRhythm.descent(head_font, HEAD_ROLE, &"hud")
	var foot_font: Font = UiTypography.font(FOOT_ROLE)
	var head_base: float = 2.0 + head_asc
	var feed_head: float = 2.0 + head_asc - 8.0
	return {
		"title_base": title_base,
		"head_h": title_base + ChromeRhythm.descent(title_font, TITLE_ROLE, &"hud") + HEAD_GAP,
		"line_h": row_box,
		"foot_block": ChromeRhythm.box_h(foot_font, FOOT_ROLE, &"hud") + FOOT_PAD,
		"foot_base": ChromeRhythm.descent(foot_font, FOOT_ROLE, &"hud") + FOOT_PAD,
		"head_base": head_base,
		"board_top": head_base + head_desc + row_asc,
		"feed_head": feed_head,
		"feed_top": feed_head + head_desc + 2.0 + row_asc,
	}


func _init(accent: Color, text_col: Color, muted: Color) -> void:
	gold = accent
	ink = text_col
	dim = muted


func toggle() -> void:
	open = not open
	scroll = 0


func show() -> void:
	open = true
	scroll = 0


func dismiss() -> void:
	open = false
	scroll = 0


func visible() -> bool:
	return open


static func rect(vp: Vector2, touch := false, content_h := -1.0) -> Rect2:
	var band := HudLayout.pitch_band(vp, touch)
	if HudLayout.is_compact(vp):
		var toggle := HudLayout.hud_toggle_rect(vp, touch)
		var left := maxf(band.position.x, toggle.end.x + 8.0)
		var top := maxf(band.position.y, HudStatsPage.rect(vp).end.y + 4.0)
		var bottom: float = minf(band.end.y, HudLayout.commentary_rect(vp).position.y - 4.0)
		var m: Dictionary = metrics()
		var min_h: float = float(m["head_h"]) + float(m["line_h"]) + float(m["foot_block"])
		if bottom - top < min_h:
			bottom = band.end.y
		var r := Rect2(left, top, maxf(vp.x - HudLayout.PANEL_MARGIN - left, 180.0),
			maxf(bottom - top, 40.0))
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, touch)
		if r.intersects(pill):
			r.size.x = maxf(0.0, pill.position.x - 8.0 - r.position.x)
		return r
	var w: float = minf(band.size.x, minf(MAX_W, maxf(band.size.x * 0.62, MIN_W)))
	var h: float = minf(band.size.y, MAX_H)
	if content_h > 0.0:
		h = minf(band.size.y, minf(MAX_H, content_h))
	return Rect2(band.position.x + (band.size.x - w) * 0.5,
		band.position.y + 4.0, w, h)


static func is_primary(line: String) -> bool:
	return line.begins_with("MANAGER") or line.begins_with("SHAPE")


static func is_single_column(vp: Vector2) -> bool:
	return HudLayout.is_compact(vp) or vp.x < STACK_W


static func empty_hint() -> Array:
	return [HINT_EMPTY, HINT_REACT % [
		int(MatchManager.EARLIEST / 60.0), int(MatchManagerSubs.EARLIEST / 60.0)]]


static func board_lines(engine: MatchEngine, t: int) -> Array:
	if engine == null or engine.manager == null:
		return []
	var tactics: Tactics = engine.manager.tactics_for(t)
	var style: Dictionary = engine.style_of(t)
	var team: Dictionary = engine.teams[t]
	var rows: Array = [
		"MANAGER  %s" % engine.manager.manager_name(t),
		"SHAPE    %s · %s" % [tactics.formation, str(tactics.mentality).replace("_", " ")],
		"DEFEND   %s · %s" % [
			Tactics.marking_label(tactics.active_marking()).to_upper(),
			Tactics.press_trigger_label(tactics.active_press_trigger()).to_upper()],
	]
	var shifts: Array = []
	for raw in tactics.describe().slice(2):
		var text := str(raw)
		if text in [Tactics.press_trigger_label("high"), Tactics.marking_label("man")]:
			continue
		shifts.append(text)
	if not shifts.is_empty():
		rows.append("SHIFTS   %s" % " · ".join(PackedStringArray(shifts)))
	rows.append("LINE %s · PRESS %s" % [
		StyleProfileCopy.tag("style_line", float(style.get("line", 0.5))),
		StyleProfileCopy.tag("style_press", float(style.get("press", 0.5)))])
	rows.append("TEMPO %s · WIDTH %s" % [
		StyleProfileCopy.tag("style_tempo", float(style.get("tempo", 0.5))),
		StyleProfileCopy.tag("style_width", float(style.get("width", 0.5)))])
	rows.append("TACTICS %d/%d   SUBS %d/%d   WINDOWS %d/%d" % [
		int(engine.manager.changes[t]), MatchManager.TACTICS_CAP,
		int(team.get("subs_made", 0)), int(team.get("sub_limit", MatchEngine.SUB_LIMIT)),
		int(team.get("windows_used", 0)),
		int(team.get("window_limit", MatchEngine.SUB_WINDOWS))])
	return rows


static func feed_rows(engine: MatchEngine) -> Array:
	var out: Array = []
	if engine == null or engine.manager == null:
		return out
	var decisions: Array = engine.manager.decisions
	for i in range(decisions.size() - 1, -1, -1):
		var row: Dictionary = decisions[i]
		var t: int = clampi(int(row.get("team", 0)), 0, 1)
		var short: String = str(engine.teams[t]["data"]["short"])
		var reason := str(row.get("reason", "")).replace("_", " ")
		var tail := str(row.get("text", ""))
		if reason != "":
			tail = "%s · %s" % [reason, tail]
		out.append("%d'  %s  %s  %s" % [int(row.get("minute", 0)), short,
			str(row.get("manager", "")), tail])
	return out


static func feed_row_color(index: int, primary: Color, muted: Color) -> Color:
	return primary if index == 0 else muted


func content_height(engine: MatchEngine, vp: Vector2) -> float:
	var m := metrics()
	if engine == null:
		return float(m["head_h"]) + float(m["foot_block"])
	var feed_slots: int = maxi(2, feed_rows(engine).size())
	if is_single_column(vp):
		var rows: int = 2 + board_lines(engine, 0).size() + board_lines(engine, 1).size() + 1
		return float(m["head_h"]) + STACK_LEAD + float(rows + feed_slots) * float(m["line_h"]) \
			+ float(m["foot_block"])
	var board_rows: int = maxi(board_lines(engine, 0).size(), board_lines(engine, 1).size())
	return float(m["head_h"]) + float(m["board_top"]) + float(board_rows) * float(m["line_h"]) \
		+ float(m["feed_top"]) + float(feed_slots) * float(m["line_h"]) + float(m["foot_block"])


func _compact_rows(engine: MatchEngine) -> Array:
	var out: Array = []
	for t in range(2):
		var short: String = str(engine.teams[t]["data"]["short"])
		out.append("__HEAD__%s" % short)
		out.append_array(board_lines(engine, t))
	out.append("__HEAD__MANAGER CALLS")
	var feed: Array = feed_rows(engine)
	if feed.is_empty():
		out.append_array(empty_hint())
	else:
		out.append_array(feed)
	return out


func _desktop_capacity(engine: MatchEngine) -> int:
	var m := metrics()
	var board_rows: int = maxi(board_lines(engine, 0).size(), board_lines(engine, 1).size())
	var line: float = float(m["line_h"])
	return maxi(1, int(floor((box.size.y - float(m["head_h"])
		- float(board_rows) * line - float(m["board_top"]) - float(m["feed_top"])
		- float(m["foot_block"])) / line)))


func _compact_capacity() -> int:
	var m := metrics()
	var line: float = float(m["line_h"])
	return maxi(1, int(floor((box.size.y - float(m["head_h"]) - STACK_LEAD
		- float(m["foot_block"])) / line)))


func _content_rows(engine: MatchEngine, vp: Vector2) -> int:
	if is_single_column(vp):
		return _compact_rows(engine).size()
	return feed_rows(engine).size()


func footer_line(engine: MatchEngine, vp: Vector2) -> String:
	var capacity: int = _compact_capacity() if is_single_column(vp) else _desktop_capacity(engine)
	return FOOT_SCROLL if _content_rows(engine, vp) > capacity else FOOT_DISMISS


func scroll_by(delta: int, engine: MatchEngine, vp: Vector2) -> void:
	var capacity: int = _compact_capacity() if is_single_column(vp) else _desktop_capacity(engine)
	var most: int = maxi(0, _content_rows(engine, vp) - capacity)
	scroll = clampi(scroll + delta, 0, most)


func draw(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font, font_med: Font,
		engine: MatchEngine, touch := false) -> void:
	if not open or engine == null:
		box = Rect2()
		return
	box = rect(vp, touch, content_height(engine, vp))
	p.panel(c, panel_col, box, 10, UiChrome.C_BORDER)
	p.panel(c, gold, Rect2(box.position.x + 1, box.position.y + 7, 3, box.size.y - 14), 1, Color(0, 0, 0, 0))
	var m := metrics()
	p.text(c, Vector2(box.position.x + PAD, box.position.y + float(m["title_base"])), "DUGOUT",
		TITLE_ROLE, gold, font_bold)
	p.text_r(c, box.end.x - PAD, box.position.y + float(m["title_base"]),
		str(engine.display_clock()), HEAD_ROLE, dim, font_med)
	if is_single_column(vp):
		_draw_compact(p, c, vp, font_bold, font_med, engine)
	else:
		_draw_desktop(p, c, vp, font_bold, font_med, engine)
	p.text(c, Vector2(box.position.x + PAD, box.end.y - float(m["foot_base"])),
		footer_line(engine, vp), FOOT_ROLE, dim, font_med)


func _draw_desktop(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font,
		font_med: Font, engine: MatchEngine) -> void:
	var m := metrics()
	var line_step: float = float(m["line_h"])
	var col_w: float = (box.size.x - 2.0 * PAD - COL_GAP) * 0.5
	var top: float = box.position.y + float(m["head_h"])
	var cols: Array = []
	var board_rows: int = 0
	for t in range(2):
		var rows: Array = board_lines(engine, t)
		cols.append(rows)
		board_rows = maxi(board_rows, rows.size())
	if board_rows >= 7:
		for t in range(2):
			if (cols[t] as Array).size() < board_rows:
				(cols[t] as Array).insert(3, "")
	for t in range(2):
		var x: float = box.position.x + PAD + float(t) * (col_w + COL_GAP)
		var short: String = str(engine.teams[t]["data"]["short"])
		var col: Color = engine.teams[t]["data"]["color"]
		p.panel(c, col, Rect2(x, top + 2.0, 3.0, float(board_rows) * line_step + 2.0), 1, Color(0, 0, 0, 0))
		p.text(c, Vector2(x + 9.0, top + float(m["head_base"])), short, HEAD_ROLE, gold, font_bold)
		var y: float = top + float(m["board_top"])
		for raw in cols[t]:
			var line := str(raw)
			if line != "":
				var role: StringName = ROW_ROLE if is_primary(line) else ROW_DIM_ROLE
				p.text(c, Vector2(x + 9.0, y), _clip(line, font_med, col_w - 12.0, role),
					role, ink if is_primary(line) else dim, font_med)
			y += line_step
	var feed_top: float = top + float(m["board_top"]) + float(board_rows) * line_step
	p.panel(c, Color(1, 1, 1, 0.12), Rect2(box.position.x + PAD, feed_top - 8.0,
		box.size.x - 2.0 * PAD, 1.0), 0, Color(0, 0, 0, 0))
	p.text(c, Vector2(box.position.x + PAD, feed_top + float(m["feed_head"])),
		"MANAGER CALLS", HEAD_ROLE, gold, font_bold)
	var rows: Array = feed_rows(engine)
	var y2: float = feed_top + float(m["feed_top"])
	if rows.is_empty():
		for hint in empty_hint():
			p.text(c, Vector2(box.position.x + PAD, y2), _clip(str(hint), font_med,
				box.size.x - 2.0 * PAD, ROW_DIM_ROLE), ROW_DIM_ROLE, dim, font_med)
			y2 += line_step
		return
	var capacity := _desktop_capacity(engine)
	var first: int = clampi(scroll, 0, maxi(0, rows.size() - capacity))
	for i in range(first, mini(first + capacity, rows.size())):
		var feed_role: StringName = ROW_ROLE if i == 0 else ROW_DIM_ROLE
		p.text(c, Vector2(box.position.x + PAD, y2), _clip(str(rows[i]), font_med,
			box.size.x - 2.0 * PAD, feed_role), feed_role,
			feed_row_color(i, ink, dim), font_med)
		y2 += line_step


func _draw_compact(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font,
		font_med: Font, engine: MatchEngine) -> void:
	var rows: Array = _compact_rows(engine)
	var feed: Array = feed_rows(engine)
	var tail: int = 2 if feed.is_empty() else feed.size()
	var feed_start: int = rows.size() - tail
	var capacity := _compact_capacity()
	var first: int = clampi(scroll, 0, maxi(0, rows.size() - capacity))
	var y: float = box.position.y + float(metrics()["head_h"]) + STACK_LEAD \
		+ ChromeRhythm.ascent(font_med, ROW_ROLE, &"hud")
	for i in range(first, mini(first + capacity, rows.size())):
		var text := str(rows[i])
		if text.begins_with("__HEAD__"):
			p.text(c, Vector2(box.position.x + PAD, y), text.substr(8), HEAD_ROLE, gold,
				font_bold)
		else:
			var row_color := dim
			var row_role: StringName = ROW_DIM_ROLE
			if i >= feed_start:
				row_color = dim if feed.is_empty() else feed_row_color(i - feed_start, ink, dim)
				if not feed.is_empty() and i == feed_start:
					row_role = ROW_ROLE
			elif is_primary(text):
				row_color = ink
				row_role = ROW_ROLE
			p.text(c, Vector2(box.position.x + PAD, y), _clip(text, font_med,
				box.size.x - 2.0 * PAD, row_role), row_role, row_color, font_med)
		y += float(metrics()["line_h"])


func _clip(text: String, font: Font, width: float, role: StringName = ROW_ROLE) -> String:
	if font == null or width <= 0.0:
		return text
	var px: int = UiTypography.hud_size(role)
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT,
			-1, px).x > width:
		out = out.substr(0, out.length() - 1)
	return out + "…"
