class_name HudDugout
extends RefCounted


const PAD := 14.0
const HEAD_H := 30.0
const FOOT_H := 18.0
const LINE_H := 14.0
const COL_GAP := 16.0
const TEXT_PX := 11
const TITLE_PX := 13
const HEAD_PX := 10

var open := false
var scroll := 0
var box := Rect2()

var panel_col := UiChrome.C_PANEL
var gold := Color.WHITE
var ink := Color.WHITE
var dim := Color.GRAY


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


static func rect(vp: Vector2, touch := false) -> Rect2:
	var band := HudLayout.pitch_band(vp, touch)
	if HudLayout.is_compact(vp):
		var toggle := HudLayout.hud_toggle_rect(vp, touch)
		var left := maxf(band.position.x, toggle.end.x + 8.0)
		var top := maxf(band.position.y, HudStatsPage.rect(vp).end.y + 4.0)
		var bottom: float = minf(band.end.y, HudLayout.commentary_rect(vp).position.y - 4.0)
		if bottom - top < 96.0:
			bottom = band.end.y
		var r := Rect2(left, top, maxf(vp.x - HudLayout.PANEL_MARGIN - left, 180.0),
			maxf(bottom - top, 40.0))
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, touch)
		if r.intersects(pill):
			r.size.x = maxf(0.0, pill.position.x - 8.0 - r.position.x)
		return r
	var w: float = minf(760.0, maxf(band.size.x * 0.62, 520.0))
	var h: float = minf(band.size.y, 392.0)
	return Rect2(band.position.x + (band.size.x - w) * 0.5,
		band.position.y + 4.0, w, h)


static func board_lines(engine: MatchEngine, t: int) -> Array:
	if engine == null or engine.manager == null:
		return []
	var tactics: Tactics = engine.manager.tactics_for(t)
	var style: Dictionary = engine.style_of(t)
	var team: Dictionary = engine.teams[t]
	var shifts: Array = []
	for raw in tactics.describe().slice(2):
		var text := str(raw)
		if text in [Tactics.press_trigger_label("high"), Tactics.marking_label("man")]:
			continue
		shifts.append(text)
	return [
		"MANAGER  %s" % engine.manager.manager_name(t),
		"SHAPE    %s · %s" % [tactics.formation, str(tactics.mentality).replace("_", " ")],
		"DEFEND   %s · %s" % [
			Tactics.marking_label(tactics.active_marking()).to_upper(),
			Tactics.press_trigger_label(tactics.active_press_trigger()).to_upper()],
		"SHIFTS   %s" % (" · ".join(PackedStringArray(shifts)) if not shifts.is_empty() else "none"),
		"LINE %.2f  PRESS %.2f  TEMPO %.2f  WIDTH %.2f" % [
			float(style.get("line", 0.5)), float(style.get("press", 0.5)),
			float(style.get("tempo", 0.5)), float(style.get("width", 0.5))],
		"CHANGES %d/%d   SUBS %d/%d   WINDOWS %d/%d" % [
			int(engine.manager.changes[t]), MatchManager.TACTICS_CAP,
			int(team.get("subs_made", 0)), int(team.get("sub_limit", MatchEngine.SUB_LIMIT)),
			int(team.get("windows_used", 0)),
			int(team.get("window_limit", MatchEngine.SUB_WINDOWS))],
	]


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


func _compact_rows(engine: MatchEngine) -> Array:
	var out: Array = []
	for t in range(2):
		var short: String = str(engine.teams[t]["data"]["short"])
		out.append("__HEAD__%s" % short)
		out.append_array(board_lines(engine, t))
	out.append("__HEAD__MANAGER CALLS")
	out.append_array(feed_rows(engine))
	return out


func _desktop_capacity() -> int:
	var board_h: float = 6.0 * LINE_H + 8.0
	var feed_top: float = HEAD_H + board_h + 22.0
	return maxi(1, int(floor((box.size.y - feed_top - FOOT_H) / LINE_H)))


func _compact_capacity() -> int:
	return maxi(1, int(floor((box.size.y - HEAD_H - FOOT_H) / LINE_H)))


func _content_rows(engine: MatchEngine, vp: Vector2) -> int:
	if HudLayout.is_compact(vp):
		return _compact_rows(engine).size()
	return feed_rows(engine).size()


func scroll_by(delta: int, engine: MatchEngine, vp: Vector2) -> void:
	var capacity := _compact_capacity() if HudLayout.is_compact(vp) else _desktop_capacity()
	var most: int = maxi(0, _content_rows(engine, vp) - capacity)
	scroll = clampi(scroll + delta, 0, most)


func draw(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font, font_med: Font,
		engine: MatchEngine, touch := false) -> void:
	if not open or engine == null:
		box = Rect2()
		return
	box = rect(vp, touch)
	p.panel(c, panel_col, box, 10, UiChrome.C_BORDER)
	p.panel(c, gold, Rect2(box.position.x + 1, box.position.y + 7, 3, box.size.y - 14), 1, Color(0, 0, 0, 0))
	_text(p, c, Vector2(box.position.x + PAD, box.position.y + 20), "DUGOUT", TITLE_PX, gold,
		font_bold)
	_text_r(p, c, box.end.x - PAD, box.position.y + 20, str(engine.display_clock()), HEAD_PX,
		dim, font_med)
	if HudLayout.is_compact(vp):
		_draw_compact(p, c, vp, font_bold, font_med, engine)
	else:
		_draw_desktop(p, c, vp, font_bold, font_med, engine)
	var foot := "D OR THE BAR CLOSES  ·  HIDE HUD ALSO CLOSES"
	if HudLayout.is_compact(vp) and _content_rows(engine, vp) > _compact_capacity():
		foot = "SWIPE OR SCROLL  ·  MORE BELOW"
	_text(p, c, Vector2(box.position.x + PAD, box.end.y - 6), foot, 9, dim, font_med)


func _draw_desktop(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font,
		font_med: Font, engine: MatchEngine) -> void:
	var col_w: float = (box.size.x - 2.0 * PAD - COL_GAP) * 0.5
	var top: float = box.position.y + HEAD_H
	for t in range(2):
		var x: float = box.position.x + PAD + float(t) * (col_w + COL_GAP)
		var short: String = str(engine.teams[t]["data"]["short"])
		var col: Color = engine.teams[t]["data"]["color"]
		p.panel(c, col, Rect2(x, top + 2.0, 3.0, LINE_H * 6.0 + 2.0), 1, Color(0, 0, 0, 0))
		_text(p, c, Vector2(x + 9.0, top + 12.0), short, HEAD_PX, gold, font_bold)
		var y: float = top + 26.0
		for line in board_lines(engine, t):
			_text(p, c, Vector2(x + 9.0, y), _clip(str(line), font_med, col_w - 12.0), TEXT_PX,
				ink if str(line).begins_with("DEFEND") else dim, font_med)
			y += LINE_H
	var feed_top: float = top + 6.0 * LINE_H + 30.0
	p.panel(c, Color(1, 1, 1, 0.12), Rect2(box.position.x + PAD, feed_top - 8.0,
		box.size.x - 2.0 * PAD, 1.0), 0, Color(0, 0, 0, 0))
	_text(p, c, Vector2(box.position.x + PAD, feed_top + 2.0), "MANAGER CALLS", HEAD_PX, gold,
		font_bold)
	var rows: Array = feed_rows(engine)
	var capacity := _desktop_capacity()
	var first: int = clampi(scroll, 0, maxi(0, rows.size() - capacity))
	var y: float = feed_top + 20.0
	for i in range(first, mini(first + capacity, rows.size())):
		_text(p, c, Vector2(box.position.x + PAD, y), _clip(str(rows[i]), font_med,
			box.size.x - 2.0 * PAD), TEXT_PX, feed_row_color(i, ink, dim), font_med)
		y += LINE_H
	if rows.is_empty():
		_text(p, c, Vector2(box.position.x + PAD, y), "No calls yet.", TEXT_PX, dim, font_med)


func _draw_compact(p: HudPaint, c: CanvasItem, vp: Vector2, font_bold: Font,
		font_med: Font, engine: MatchEngine) -> void:
	var rows: Array = _compact_rows(engine)
	var feed_start: int = rows.size() - feed_rows(engine).size()
	var capacity := _compact_capacity()
	var first: int = clampi(scroll, 0, maxi(0, rows.size() - capacity))
	var y: float = box.position.y + HEAD_H + 10.0
	for i in range(first, mini(first + capacity, rows.size())):
		var text := str(rows[i])
		if text.begins_with("__HEAD__"):
			_text(p, c, Vector2(box.position.x + PAD, y), text.substr(8), HEAD_PX, gold,
				font_bold)
		else:
			var row_color := ink
			if i >= feed_start:
				row_color = feed_row_color(i - feed_start, ink, dim)
			_text(p, c, Vector2(box.position.x + PAD, y), _clip(text, font_med,
				box.size.x - 2.0 * PAD), TEXT_PX, row_color, font_med)
		y += LINE_H


func _clip(text: String, font: Font, width: float) -> String:
	if font == null or width <= 0.0:
		return text
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TEXT_PX).x <= width:
		return text
	var out := text
	while out.length() > 1 and font.get_string_size(out + "…", HORIZONTAL_ALIGNMENT_LEFT,
			-1, TEXT_PX).x > width:
		out = out.substr(0, out.length() - 1)
	return out + "…"


func _text(p: HudPaint, c: CanvasItem, pos: Vector2, s: String, size: int, color: Color,
		font: Font) -> void:
	p.text(c, pos, s, size, color, font)


func _text_r(p: HudPaint, c: CanvasItem, right_x: float, y: float, s: String, size: int,
		color: Color, font: Font) -> void:
	p.text_r(c, right_x, y, s, size, color, font)
