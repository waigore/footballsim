class_name HudCommentary
extends RefCounted


const HEADING_ROLE := &"lead"
const LINE_ROLE := &"body"
const READY_ROLE := &"body"
const META_ROLE := &"caption"
const LINE_AIR := 2.0

var text := ""
var label := ""
var minute := 0
var hold := 0.0
var ev_id := -1
var last_clock := -1.0

var panel_col := Color.BLACK
var gold := Color.WHITE
var text_col := Color.WHITE
var dim := Color.GRAY
var _box := StyleBoxFlat.new()

func _init(panel: Color, accent: Color, ink: Color, muted: Color) -> void:
	panel_col = panel
	gold = accent
	text_col = ink
	dim = muted
	_box.bg_color = panel
	_box.set_corner_radius_all(10)
	_box.set_border_width_all(1)
	_box.border_color = Color(1, 1, 1, 0.07)


func tick(d: float, engine, game) -> void:
	if engine == null or game == null:
		return
	if game.paused:
		return
	var evs: Array = engine.events
	if evs.is_empty():

		text = ""
		label = ""
		ev_id = -1
		last_clock = -1.0
		return
	hold = maxf(0.0, hold - d)
	var now: float = float(engine.clock)
	var rewound: bool = now < last_clock - 0.75
	last_clock = now
	var ev: Dictionary = evs[evs.size() - 1]
	var eid: int = int(ev.get("id", -1))
	if eid != ev_id or rewound:
		ev_id = eid
		label = str(ev.get("type", "")).to_upper().replace("_", " ")
		text = str(ev.get("text", ""))
		minute = int(ev.get("minute", 0))
		hold = _freshness(label)
		if game.mode != "full" and game.fast_mode:
			hold *= 0.55
	if hold <= 0.0 or text == "":


		if str(engine.phase) == "full_time":
			return
		label = "LIVE"
		text = CommentaryLiveEngine.live(engine)
		minute = int(engine.minute_of(engine.clock))


func _freshness(kind: String) -> float:
	var h := 3.2
	match kind:
		"GOAL":
			h = 5.5
		"SAVE", "SHOT", "HEADER", "BLOCK", "PENALTY", "PENALTY TAKEN":
			h = 4.2
		"CARD", "FOUL", "OFFSIDE", "HANDBALL", "INJURY":
			h = 3.6
		"TACTICS", "SUBSTITUTION":
			h = 5.0
		"CLEARANCE", "CROSS":
			h = 2.6
	return h


static func fit_text(s: String, font: Font, max_width: float,
		role: Variant = &"body") -> String:
	if s == "" or font == null or max_width <= 0.0:
		return s
	if ChromeRhythm.width(font, s, role, &"hud") <= max_width:
		return s
	var n := s.length()
	while n > 1:
		var cut := s.substr(0, n).strip_edges()
		var probe := cut + "…"
		if ChromeRhythm.width(font, probe, role, &"hud") <= max_width:
			var space := cut.rfind(" ")
			if space > 0 and space >= cut.length() - 18:
				probe = cut.substr(0, space).strip_edges() + "…"
			return probe
		n -= 1
	return "…"


func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, game) -> void:
	var box := HudLayout.commentary_rect(vp)
	var w := box.size.x
	var h := box.size.y
	var x := box.position.x
	var y := box.position.y
	c.draw_style_box(_box, Rect2(x, y, w, h))
	c.draw_rect(Rect2(x + 1, y + 8, 3, maxf(h - 16, 0.0)), gold)
	if text == "":
		var home: Dictionary = game.engine.teams[0]["data"]
		var away: Dictionary = game.engine.teams[1]["data"]
		var first: Dictionary = _ready_baselines(y, h, f_bold, f_med)
		_text(c, Vector2(x + 16, float(first["top"])),
			"%s IS READY" % game.engine.venue().to_upper(), READY_ROLE, text_col, f_bold)
		_text(c, Vector2(x + 16, float(first["bottom"])),
			"%s v %s" % [home["name"], away["name"]], META_ROLE, dim, f_med)
		return
	var tag: String = label
	if game.in_highlight:
		tag = "◀ " + tag
	var col := gold if label == "GOAL" else text_col
	var lines: Dictionary = _event_baselines(y, h, f_med)
	_text(c, Vector2(x + 16, float(lines["heading"])), "%d'  %s" % [minute, tag], HEADING_ROLE,
		gold, f_bold)
	_text(c, Vector2(x + 16, float(lines["body"])),
		fit_text(text, f_med, w - 32.0, LINE_ROLE), LINE_ROLE, col, f_med)


static func _event_baselines(y: float, h: float, f_med: Font) -> Dictionary:
	var font: Font = UiTypography.font(&"lead")
	var content: float = ChromeRhythm.box_h(font, HEADING_ROLE, &"hud") + LINE_AIR \
		+ ChromeRhythm.box_h(font, LINE_ROLE, &"hud")
	var top: float = y + maxf((h - content) * 0.5, 0.0)
	var heading: float = top + ChromeRhythm.ascent(font, HEADING_ROLE, &"hud")
	var body: float = heading + ChromeRhythm.descent(font, HEADING_ROLE, &"hud") + LINE_AIR \
		+ ChromeRhythm.ascent(font, LINE_ROLE, &"hud")
	return {"heading": heading, "body": minf(body, y + h - 1.0)}


static func _ready_baselines(y: float, h: float, f_bold: Font, f_med: Font) -> Dictionary:
	var first_font: Font = UiTypography.font(&"body")
	var second_font: Font = UiTypography.font(&"caption")
	var content: float = ChromeRhythm.box_h(first_font, READY_ROLE, &"hud") + LINE_AIR \
		+ ChromeRhythm.box_h(second_font, META_ROLE, &"hud")
	var top: float = y + maxf((h - content) * 0.5, 0.0)
	var first: float = top + ChromeRhythm.ascent(first_font, READY_ROLE, &"hud")
	var second: float = first + ChromeRhythm.descent(first_font, READY_ROLE, &"hud") + LINE_AIR \
		+ ChromeRhythm.ascent(second_font, META_ROLE, &"hud")
	return {"top": first, "bottom": minf(second, y + h - 1.0)}


func _text(c: CanvasItem, pos: Vector2, s: String, role: StringName, color: Color, font: Font) -> void:
	var px: int = UiTypography.hud_size(role)
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)
	UiTypography.record(&"hud", role, px, Rect2(pos.x, pos.y - font.get_ascent(px),
		font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, font.get_height(px)))
