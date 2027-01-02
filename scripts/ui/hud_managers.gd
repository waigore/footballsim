class_name HudManagers
extends RefCounted


const HOLD_TACTICS := 7.5
const HOLD_SUB := 6.0
const HOLD_INJURY := 8.0
const PAD := HudManagersLayout.PAD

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
			card["changes"] = [HudManagersCopy.change_row(card)]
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

func _append_change(ev: Dictionary) -> void:
	var changes: Array = card.get("changes", [])
	changes.append(HudManagersCopy.change_row(ev))
	card["changes"] = changes
	card["text"] = str(ev.get("text", card.get("text", "")))

func visible() -> bool:
	return not card.is_empty()

func dismiss() -> void:
	hold = 0.0
	card = {}


func button_at(p: Vector2) -> bool:
	return visible() and box.has_point(p)

func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, engine) -> void:
	if not visible() or engine == null:
		box = Rect2()
		return
	var rows: Array = HudManagersCopy.wrapped_rows(card, engine, f_med, vp)
	box = HudManagersLayout.card_rect(rows.size(), vp)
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
	var kind: String = HudManagersCopy.heading(card)
	var subject := str(card.get("manager", ""))
	if subject == "" and str(card.get("type", "")) == "injury":
		subject = str(engine.teams[team]["data"]["name"])
	if HudLayout.is_compact(vp):
		_label(c, Vector2(box.position.x + PAD,
			box.position.y + HudManagersLayout.compact_header_baseline()),
			"%s  ·  %d'  ·  %s" % [short, minute, kind], HudManagersLayout.HEADER_ROLE,
			gold, f_bold)
		_label(c, Vector2(box.position.x + PAD,
			box.position.y + HudManagersLayout.compact_name_baseline()),
			subject.to_upper(), HudManagersLayout.NAME_ROLE, ink, f_bold)
		var y := box.position.y + HudManagersLayout.compact_rows_offset()
		for i in range(rows.size()):
			_label(c, Vector2(box.position.x + PAD, y), str(rows[i]),
				HudManagersLayout.ROW_ROLE,
				ink if i < rows.size() - 1 else dim, f_med)
			y += HudManagersLayout.line_h()
		_label(c, Vector2(box.position.x + PAD, box.position.y + h - 4),
			"TAP FOR DUGOUT", HudManagersLayout.HINT_ROLE, dim, f_med)
		return
	_label(c, Vector2(box.position.x + PAD, box.position.y + HudManagersLayout.header_baseline()),
		"%s  ·  %d'  ·  %s" % [short, minute, kind], HudManagersLayout.HEADER_ROLE, gold,
		f_bold)
	_label(c, Vector2(box.position.x + PAD, box.position.y + HudManagersLayout.name_baseline()),
		subject.to_upper(), HudManagersLayout.NAME_ROLE, ink, f_bold)
	var y := box.position.y + HudManagersLayout.rows_offset()
	for i in range(rows.size()):
		_label(c, Vector2(box.position.x + PAD, y), str(rows[i]),
			HudManagersLayout.ROW_ROLE,
			ink if i < rows.size() - 1 else dim, f_med)
		y += HudManagersLayout.line_h()
	_label(c, Vector2(box.position.x + PAD, box.position.y + h - 8), "TAP FOR DUGOUT",
		HudManagersLayout.HINT_ROLE, dim, f_med)


func _label(c: CanvasItem, pos: Vector2, s: String, role: StringName, color: Color,
		font: Font) -> void:
	var px: int = UiTypography.hud_size(role)
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	UiTypography.record(&"hud", role, px, Rect2(pos.x, pos.y - font.get_ascent(px),
		font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_height(px)))
