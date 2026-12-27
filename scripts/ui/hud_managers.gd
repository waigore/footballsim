class_name HudManagers
extends RefCounted


const HOLD_TACTICS := 7.5
const HOLD_SUB := 6.0
const HOLD_INJURY := 8.0
const WIDTH := 332.0
const TOP := 140.0
const PAD := 16.0
const HEAD_H := 70.0
const LINE_H := 16.0
const FOOT_GAP := 8.0
const PILL_GAP := 8.0
const COMPACT_GAP := 4.0
const COMPACT_HEAD_H := 40.0
const COMPACT_EMPTY_H := 38.0
const COMPACT_LINE_H := 14.0
const TEXT_PX := 12

var card: Dictionary = {}
var hold := 0.0
var ev_id := -1
var box := Rect2()

var panel_col := Color.BLACK
var gold := Color.WHITE
var ink := Color.WHITE
var dim := Color.GRAY
var _bg := StyleBoxFlat.new()

func _init(panel: Color, accent: Color, text_col: Color, muted: Color) -> void:
	panel_col = panel
	gold = accent
	ink = text_col
	dim = muted
	_bg.bg_color = panel
	_bg.set_corner_radius_all(10)
	_bg.set_border_width_all(1)
	_bg.border_color = Color(1, 1, 1, 0.10)

func tick(d: float, engine, game) -> void:
	if engine == null or game == null:
		return
	if not game.paused and hold > 0.0:
		hold = maxf(0.0, hold - d)
	if hold <= 0.0 and not card.is_empty():
		card = {}
	var evs: Array = engine.events
	if evs.is_empty():
		return
	var fresh: Array = []
	for ev in evs:
		if int(ev.get("id", -1)) > ev_id:
			fresh.append(ev)
	var grouping := false
	for ev in fresh:
		ev_id = maxi(ev_id, int(ev.get("id", -1)))
		var kind: String = str(ev.get("type", ""))
		if kind == "substitution" and grouping and not card.is_empty() \
				and _same_group(card, ev):
			_append_change(ev)
			hold = HOLD_SUB
			continue
		grouping = false
		if kind != "tactics" and kind != "substitution" and kind != "injury":
			continue
		card = (ev as Dictionary).duplicate(true)
		if kind == "substitution":
			card["changes"] = [_change_row(card)]
			grouping = true
			hold = HOLD_SUB
		elif kind == "tactics":
			hold = HOLD_TACTICS
		else:
			hold = HOLD_INJURY

static func _same_group(a: Dictionary, b: Dictionary) -> bool:
	if int(a.get("team", 0)) != int(b.get("team", 0)):
		return false
	if str(a.get("reason", "")) == "injury" or str(b.get("reason", "")) == "injury":
		return false
	if int(a.get("batch_size", 1)) >= 2 or int(b.get("batch_size", 1)) >= 2:
		return true
	return int(a.get("minute", 0)) == int(b.get("minute", 0)) \
		and int(a.get("window", 0)) == int(b.get("window", 0)) \
		and bool(a.get("at_half_time", false)) == bool(b.get("at_half_time", false))

static func _change_row(ev: Dictionary) -> String:
	var on_name := str(ev.get("on_name", ev.get("player", "")))
	var off_name := str(ev.get("off_name", ""))
	if off_name == "":
		return str(ev.get("text", ""))
	return "%s on for %s" % [on_name, off_name]

func _append_change(ev: Dictionary) -> void:
	var changes: Array = card.get("changes", [])
	changes.append(_change_row(ev))
	card["changes"] = changes
	card["text"] = str(ev.get("text", card.get("text", "")))

func visible() -> bool:
	return not card.is_empty()

func dismiss() -> void:
	hold = 0.0
	card = {}


func button_at(p: Vector2) -> bool:
	return visible() and box.has_point(p)

func _lines(engine) -> Array:
	var out := []
	var kind: String = str(card.get("type", ""))
	if kind == "tactics":
		var changes: Array = card.get("changes", [])
		for i in range(mini(3, changes.size())):
			out.append(str(changes[i]))
		out.append("now %s · %s" % [str(card.get("formation", "")), str(card.get("mentality", "")).replace("_", " ")])
	elif kind == "injury":
		out.append(str(card.get("text", "")))
		out.append("%d on the pitch · %s" % [int(card.get("headcount", 0)),
			_reason_label(str(card.get("reason", "")))])
	else:
		var team: int = int(card.get("team", 0))
		var sub_limit: int = int(engine.teams[team].get("sub_limit", MatchEngine.SUB_LIMIT))
		var windows: int = int(engine.teams[team].get("window_limit", MatchEngine.SUB_WINDOWS))
		var where := ""
		if bool(card.get("at_half_time", false)):
			where = " · at the extra-time break" if str(card.get("reason", "")) == "extra_time" else " · at the interval"
		var rows: Array = card.get("changes", [])
		if rows.size() >= 2:
			for row in rows:
				out.append(str(row))
		else:
			out.append(str(card.get("text", "")))
		out.append("%d/%d subs · window %d/%d%s" % [
			int(engine.teams[team]["subs_made"]), sub_limit,
			int(card.get("window", 0)), windows, where])
	return out


func _reason_label(reason: String) -> String:
	match reason:
		"no_change":
			return "no change left"
		"no_window":
			return "no stoppage left"
		"no_bench":
			return "no eligible substitute left"
	return "injury"


static func tactics_reason_cue(reason: String) -> String:
	match reason:
		"goal_for":
			return "AFTER GOAL"
		"goal_against":
			return "CONCEDED"
		"red_against":
			return "DOWN TO TEN"
		"red_for":
			return "EXTRA MAN"
		"chasing":
			return "CHASING"
		"fatigue":
			return "TIRED LEGS"
		"half_time":
			return "HALF-TIME"
		"et_break":
			return "EXTRA TIME"
		"opponent_change":
			return "COUNTERING"
	return ""


func _heading() -> String:
	var kind := str(card.get("type", ""))
	if kind == "tactics":
		var cue := tactics_reason_cue(str(card.get("reason", "")))
		return cue if cue != "" else "TACTICS"
	if kind == "injury":
		return "INJURY"
	if str(card.get("reason", "")) == "injury":
		return "INJURY CHANGE"
	if kind == "substitution":
		var count := int(card.get("batch_size", 1))
		var rows: Array = card.get("changes", [])
		if rows.size() > count:
			count = rows.size()
		if count == 2:
			return "DOUBLE CHANGE"
		if count >= 3:
			return "TRIPLE CHANGE"
	return "CHANGE"


static func wrap_text(text: String, font: Font, width: float, px: int) -> Array:
	var out: Array = []
	if text == "":
		return out
	if font == null or width <= 0.0:
		out.append(text)
		return out
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= width:
			line = trial
			continue
		if line != "":
			out.append(line)
		line = word
	if line != "":
		out.append(line)
	return out

static func _slot_rows(slot: Rect2) -> int:
	if slot.size.y < COMPACT_EMPTY_H:
		return -1
	return maxi(0, int(floor((slot.size.y - COMPACT_HEAD_H) / COMPACT_LINE_H)))

static func compact_slot(vp: Vector2) -> Rect2:
	var banner: Rect2 = HudLayout.sim_chip_rect(vp, true)
	var toggle: Rect2 = HudLayout.hud_toggle_rect(vp, true)
	var bottom: float = minf(HudLayout.commentary_rect(vp).position.y,
		HudControlsPage.rect(vp, true).position.y) - COMPACT_GAP
	var left_x: float = toggle.end.x + PILL_GAP
	var below_y: float = banner.end.y + PILL_GAP
	var below := Rect2(left_x, below_y,
		minf(WIDTH, maxf(0.0, vp.x - HudLayout.PANEL_MARGIN - left_x)),
		maxf(0.0, bottom - below_y))
	var right_x: float = banner.end.x + PILL_GAP
	var right_y: float = HudStatsPage.rect(vp).end.y + COMPACT_GAP
	var beside := Rect2(right_x, right_y,
		minf(WIDTH, maxf(0.0, vp.x - HudLayout.PANEL_MARGIN - right_x)),
		maxf(0.0, bottom - right_y))
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
	beside = _clear_pill(beside, pill)
	below = _clear_pill(below, pill)
	return beside if _slot_rows(beside) > _slot_rows(below) else below

static func _clear_pill(slot: Rect2, pill: Rect2) -> Rect2:
	if not slot.intersects(pill):
		return slot
	slot.size.x = maxf(0.0, pill.position.x - PILL_GAP - slot.position.x)
	return slot

static func compact_height(rows: int) -> float:
	if rows <= 0:
		return COMPACT_EMPTY_H
	return COMPACT_HEAD_H + float(rows) * COMPACT_LINE_H

static func origin(vp: Vector2) -> Vector2:
	if HudLayout.is_compact(vp):
		return compact_slot(vp).position
	return Vector2(HudLayout.PANEL_MARGIN, TOP)

static func width_for(vp: Vector2) -> float:
	if HudLayout.is_compact(vp):
		return compact_slot(vp).size.x
	return minf(WIDTH, vp.x - origin(vp).x - HudLayout.PANEL_MARGIN)

static func card_rect(rows: int, vp: Vector2) -> Rect2:
	var at := origin(vp)
	if HudLayout.is_compact(vp):
		if compact_slot(vp).size.y < COMPACT_EMPTY_H:
			return Rect2()
		return Rect2(at.x, at.y, width_for(vp), compact_height(rows))
	return Rect2(at.x, at.y, width_for(vp), HEAD_H + float(rows) * LINE_H)

func wrapped_rows(engine: MatchEngine, font: Font, vp: Vector2) -> Array:
	var w := width_for(vp)
	var rows: Array = []
	for raw in _lines(engine):
		rows.append_array(wrap_text(str(raw), font, w - 40.0, TEXT_PX))
	return fit(rows, vp)

func fit(rows: Array, vp: Vector2) -> Array:
	if HudLayout.is_compact(vp):
		var most: int = _slot_rows(compact_slot(vp))
		if most <= 0:
			return []
		if rows.size() <= most:
			return rows
		var cut: Array = rows.slice(0, most - 1)
		cut.append("…")
		return cut
	var room: float = HudControlsPage.rect(vp).position.y - FOOT_GAP - TOP - HEAD_H
	var most: int = maxi(1, int(room / LINE_H))
	if rows.size() <= most:
		return rows
	var cut: Array = rows.slice(0, maxi(0, most - 1))
	cut.append("…")
	return cut

func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, engine) -> void:
	if not visible() or engine == null:
		box = Rect2()
		return
	var rows: Array = wrapped_rows(engine, f_med, vp)
	box = card_rect(rows.size(), vp)
	if box.size.x <= 0.0 or box.size.y <= 0.0:
		box = Rect2()
		return
	var h := box.size.y
	var team: int = int(card.get("team", 0))
	var team_col: Color = engine.teams[team]["data"]["color"]
	c.draw_style_box(_bg, box)
	c.draw_rect(Rect2(box.position.x + 1, box.position.y + 8, 3, box.size.y - 16), team_col)
	var short: String = str(engine.teams[team]["data"]["short"])
	var minute: int = int(card.get("minute", 0))
	var kind: String = _heading()
	var subject := str(card.get("manager", ""))
	if subject == "" and str(card.get("type", "")) == "injury":
		subject = str(engine.teams[team]["data"]["name"])
	if HudLayout.is_compact(vp):
		_label(c, Vector2(box.position.x + PAD, box.position.y + 13), "%s  ·  %d'  ·  %s" % [short, minute, kind], 9, gold, f_bold)
		_label(c, Vector2(box.position.x + PAD, box.position.y + 26), subject.to_upper(), 12, ink, f_bold)
		var y := box.position.y + 40.0
		for i in range(rows.size()):
			_label(c, Vector2(box.position.x + PAD, y), str(rows[i]), 11,
				ink if i < rows.size() - 1 else dim, f_med)
			y += COMPACT_LINE_H
		_label(c, Vector2(box.position.x + PAD, box.position.y + h - 4), "TAP FOR DUGOUT", 8, dim, f_med)
		return
	_label(c, Vector2(box.position.x + PAD, box.position.y + 20), "%s  ·  %d'  ·  %s" % [short, minute, kind], 10, gold, f_bold)
	_label(c, Vector2(box.position.x + PAD, box.position.y + 38), subject.to_upper(), 15, ink, f_bold)
	var y := box.position.y + 56.0
	for i in range(rows.size()):
		_label(c, Vector2(box.position.x + PAD, y), str(rows[i]), TEXT_PX,
			ink if i < rows.size() - 1 else dim, f_med)
		y += LINE_H
	_label(c, Vector2(box.position.x + PAD, box.position.y + h - 8), "TAP FOR DUGOUT", 9, dim, f_med)

func _label(c: CanvasItem, pos: Vector2, s: String, size: int, color: Color, font: Font) -> void:
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
