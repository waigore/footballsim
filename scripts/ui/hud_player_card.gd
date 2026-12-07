class_name HudPlayerCard
extends RefCounted


const W := HudPlayerCardGeometry.W
const H := HudPlayerCardGeometry.H

var panel_col := Color.BLACK
var gold := Color.WHITE
var ink := Color.WHITE
var dim := Color.GRAY
var touch := false
var mode := "SIMPLIFIED"
var stats_open := true
var chevrons_drawn := 0
var label_weight := 8
var _bg := StyleBoxFlat.new()
var _btn := StyleBoxFlat.new()
var _chip := StyleBoxFlat.new()
var _sheets := {}

func _init(panel: Color, accent: Color, text_col: Color, muted: Color) -> void:
	panel_col = panel
	gold = accent
	ink = text_col
	dim = muted
	_bg.bg_color = panel
	_bg.set_corner_radius_all(12)
	_bg.set_border_width_all(1)
	_bg.border_color = Color(1, 1, 1, 0.10)
	_btn.bg_color = Color(0.075, 0.105, 0.125, 0.98)
	_btn.set_corner_radius_all(5)
	_btn.set_border_width_all(1)
	_btn.border_color = Color(0.96, 0.78, 0.30, 0.45)
	_chip.bg_color = Color(1, 1, 1, 0.05)
	_chip.set_corner_radius_all(5)
	_chip.set_border_width_all(1)
	_chip.border_color = Color(1, 1, 1, 0.10)

func player(engine, game):
	if game.focus_id < 0 or engine == null:
		return null
	return engine.by_id.get(game.focus_id, null)


func rect_for(vp: Vector2) -> Rect2:
	"""The card's own box: a strip on a phone, the stats column on a desktop."""
	return HudPlayerCardGeometry.rect_for(vp)


func stats_door(vp: Vector2) -> Rect2:
	return HudPlayerCardGeometry.stats_door(vp)


func profile_rect(vp: Vector2) -> Rect2:
	return HudPlayerCardGeometry.profile_rect(vp)


func attrs_rect(vp: Vector2) -> Rect2:
	"""The full-sheet door on a phone / the SIMPLE–FULL pair on a desktop card."""
	return HudPlayerCardGeometry.attrs_rect(vp)


func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, engine, game) -> void:
	var p = player(engine, game)
	if p == null:
		return
	if HudLayout.is_compact(vp):
		var team: Dictionary = engine.teams[p.team]["data"]
		HudPlayerStripPage.draw_strip(c, vp, f_bold, p, team, stats_open, gold, ink, dim,
			label_weight, _bg, _chip, _count_chevron)
	else:
		_draw_column(c, vp, f_bold, f_med, p, engine)


func _subs(p: Object) -> Dictionary:
	var key := str(p.key)
	if key == "":
		return {}
	if not _sheets.has(key):
		_sheets[key] = WikiModel.repo().player(key)
	var row: Dictionary = _sheets[key]
	return row.get("subs", {})


func _draw_column(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, p, engine) -> void:
	var w := W
	var h := H
	var x: float = vp.x - 12.0 - w
	var y := HudPlayerCardGeometry.TOP
	var team: Dictionary = engine.teams[p.team]["data"]
	c.draw_style_box(_bg, Rect2(x, y, w, h))
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 4), team["color"])
	_label(c, Vector2(x + 14, y + 27), "#%d" % p.number, 16, gold, f_bold)
	_label(c, Vector2(x + 44, y + 28), p.name.to_upper(), 17, ink, f_bold)
	_label(c, Vector2(x + 14, y + 47), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label],
		9, dim, f_med)
	_label_right(c, x + w - 14, y + 29, str(p.attr["ovr"]), 24, ink, f_bold)
	_label_right(c, x + w - 14, y + 45, "OVR", 8, dim, f_bold)
	_label(c, Vector2(x + 14, y + 68.0), "ATTRIBUTES", 9, dim, f_bold)
	var ay: float = y + 78.0
	ay = _draw_column_attrs(c, x, w, ay, f_bold, p, team)
	HudPlayerStripPage.draw_attrs_door(c, attrs_rect(vp), f_bold, false, mode, gold, dim)
	var sy := HudPlayerCardGeometry.stats_y(mode)
	c.draw_line(Vector2(x + 16, sy), Vector2(x + w - 16, sy), Color(1, 1, 1, 0.07), 1)
	_label(c, Vector2(x + 14, sy + 12), "MATCH STATS", 9, dim, f_bold)
	_draw_stats_toggle(c, stats_door(vp), f_bold)
	var rows := 0
	if stats_open:
		HudPlayerStripPage.stat_cells(c, x + 14.0, sy + 22.0, (w - 28.0) / 3.0, 3, p, f_bold,
			ink, dim)
		rows = int(ceil(8.0 / 3.0))
	ay = HudPlayerCardGeometry.column_involvement_top(sy, rows)
	_draw_involvements(c, x, ay, y + h, rows, f_bold, f_med, p)
	_draw_profile(c, profile_rect(vp), f_bold)


func _draw_column_attrs(c: CanvasItem, x: float, w: float, ay: float, f_bold: Font,
		p: Object, team: Dictionary) -> float:
	if mode == "FULL":
		HudPlayerStripPage.draw_sheet(c, Rect2(x + 14.0, ay, w - 28.0, 9.0 * 11.0), f_bold, p,
			_subs(p), HudPlayerCardGeometry.SHEET_COLS, HudPlayerCardGeometry.SHEET_ROW_H,
			8, 10, ink, dim)
		return ay + 9.0 * 11.0 + 6.0
	for a in HudPlayerStripPage.attrs(p):
		var val: float = HudPlayerStripPage.value(p, str(a[1]))
		_label(c, Vector2(x + 14, ay + 10), str(a[0]), 9, dim, f_bold)
		c.draw_rect(Rect2(x + 46, ay + 2, 168, 6), Color(1, 1, 1, 0.07))
		c.draw_rect(Rect2(x + 46, ay + 2, 168 * val / 100.0, 6), team["color"].lerp(Color.WHITE, 0.10))
		_label_right(c, x + w - 14, ay + 10, str(int(val)), 10, ink, f_bold)
		ay += 15.0
	return ay + 8.0


func _draw_profile(c: CanvasItem, r: Rect2, font: Font) -> void:
	c.draw_style_box(_btn, r)
	var label := "PROFILE  ›"
	var size_px := 8 if r.size.y < 18.0 else 10
	_label_centred(c, r, label, size_px, gold, font)


func _draw_stats_toggle(c: CanvasItem, r: Rect2, font: Font) -> void:
	c.draw_rect(r, Color(1, 1, 1, 0.04), true)
	c.draw_rect(r, gold if stats_open else Color(1, 1, 1, 0.10), false, 1.0)
	var label := "HIDE" if stats_open else "SHOW"
	_label(c, Vector2(r.position.x + 6, r.position.y + r.size.y * 0.5 + 3.0), label, 8, gold, font)
	_stats_chevron(c, Vector2(r.end.x - 10.0, r.position.y + r.size.y * 0.5), stats_open, gold)


func _draw_involvements(c: CanvasItem, x: float, ay: float, bottom: float, rows: int,
		f_bold: Font, f_med: Font, p: Object) -> void:
	_label(c, Vector2(x + 14, ay), "MATCH INVOLVEMENTS", 9, dim, f_bold)
	ay += 8.0
	var list: Array = p.involvements
	var start := maxi(0, list.size() - (9 - rows))
	for i in range(start, list.size()):
		var inv: Dictionary = list[i]
		var ty: float = ay + 16.0 + float(i - start) * 17.0
		_label(c, Vector2(x + 14, ty), "%d'" % int(inv["minute"]), 9, gold, f_bold)
		var txt: String = str(inv["text"])
		if txt.length() > 32:
			txt = txt.substr(0, 31) + "…"
		_label(c, Vector2(x + 40, ty), txt, 9, Color(0.84, 0.89, 0.91), f_med)
	var hint := "TAP THE PITCH TO CLEAR" if touch else "CLICK PLAYER AGAIN TO CLEAR"
	_label(c, Vector2(x + 14, bottom - 12), hint, 8, dim, f_med)


func _count_chevron() -> void:
	chevrons_drawn += 1


func _stats_chevron(c: CanvasItem, at: Vector2, open: bool, col: Color) -> void:
	HudPlayerStripPage.chevron(c, _count_chevron, at, open, col)


func rating(p: Object) -> float:
	return HudPlayerStripPage.rating(p)

func _attrs(p: Object) -> Array:
	return HudPlayerStripPage.attrs(p)

func _label_centred(c: CanvasItem, r: Rect2, s: String, size: int, color: Color, font: Font) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(font, Vector2(r.position.x + (r.size.x - w) * 0.5,
		r.position.y + r.size.y * 0.5 + float(size) * 0.36), s, HORIZONTAL_ALIGNMENT_LEFT, -1,
		size, color)

func _label(c: CanvasItem, pos: Vector2, s: String, size: int, color: Color,
		font: Font) -> void:
	HudPlayerStripPage.draw_label(c, pos, s, size, color, font)

func _label_right(c: CanvasItem, right_x: float, y: float, s: String, size: int,
		color: Color, font: Font) -> void:
	HudPlayerStripPage.draw_label_right(c, right_x, y, s, size, color, font)
