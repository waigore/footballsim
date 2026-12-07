class_name HudPlayerCard
extends RefCounted


const W := 286.0
const W_TOUCH := 340.0
const H := 452.0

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
var _compact := false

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
	if HudLayout.is_compact(vp):
		var w: float = minf(W_TOUCH, vp.x - 48.0)
		var top: float = HudStatsPage.rect(vp).end.y + 4.0
		var bottom: float = HudLayout.commentary_rect(vp).position.y - 8.0
		var h: float = clampf(bottom - top, 96.0, 132.0)
		return Rect2(vp.x - 12.0 - w, bottom - h, w, h)


	return Rect2(vp.x - 12.0 - W, HudStatsPage.rect(vp).end.y + 20.0, W, H)


func stats_door(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if HudLayout.is_compact(vp):
		return Rect2(box.position.x + 10.0, box.position.y + 88.0, box.size.x - 20.0,
			maxf(box.size.y - 92.0, 20.0))
	var x := vp.x - 12.0 - W
	return Rect2(x + W - 14.0 - 64.0, _column_stats_y() + 1.0, 64.0, 14.0)


func _column_stats_y() -> float:
	var ay := 176.0 + 78.0
	if mode == "FULL":
		ay += 9.0 * 11.0 + 6.0
	else:
		ay += 6.0 * 15.0 + 8.0
	return ay


func _stats_chevron(c: CanvasItem, at: Vector2, open: bool, col: Color) -> void:
	var tri: PackedVector2Array
	if open:
		tri = PackedVector2Array([
			Vector2(at.x - 4.5, at.y - 1.0), Vector2(at.x + 4.5, at.y - 1.0),
			Vector2(at.x, at.y + 4.0),
		])
	else:
		tri = PackedVector2Array([
			Vector2(at.x - 1.0, at.y - 4.0), Vector2(at.x - 1.0, at.y + 4.5),
			Vector2(at.x + 4.0, at.y),
		])
	chevrons_drawn += 1
	c.draw_colored_polygon(tri, col)


func profile_rect(vp: Vector2) -> Rect2:
	var box := rect_for(vp)
	if HudLayout.is_compact(vp):
		return Rect2(box.position.x + box.size.x - 100.0, box.position.y + 47.0, 86.0, 16.0)
	return Rect2(box.position.x + box.size.x - 118.0, box.position.y + box.size.y - 32.0, 104.0, 20.0)


func attrs_rect(vp: Vector2) -> Rect2:
	"""The full-sheet door on a phone / the SIMPLE–FULL pair on a desktop card."""
	var box := rect_for(vp)
	if HudLayout.is_compact(vp):
		return Rect2(box.position.x + 22.0, box.position.y + 47.0, box.size.x - 128.0, 16.0)
	return Rect2(box.position.x + 14.0, box.position.y + box.size.y - 56.0, box.size.x - 28.0, 18.0)


func _half_rect(box: Rect2, half: int) -> Rect2:
	var w: float = (box.size.x - 6.0) * 0.5
	return Rect2(box.position.x + (w + 6.0) * float(half), box.position.y, w, box.size.y)


func _draw_attrs_door(c: CanvasItem, r: Rect2, font: Font) -> void:
	if _compact:
		var size_px := 8 if r.size.y < 18.0 else 9
		c.draw_rect(r, Color(1, 1, 1, 0.04), true)
		c.draw_rect(r, Color(1, 1, 1, 0.10), false, 1.0)
		var text := "FULL SHEET  ›"
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		c.draw_string(font, Vector2(r.position.x + r.size.x - w - 4.0,
			r.position.y + r.size.y * 0.5 + float(size_px) * 0.36), text,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, gold)
		return
	for half in range(2):
		var cell := _half_rect(r, half)
		var mine := (half == 1) == (mode == "FULL")
		c.draw_rect(cell, Color(0.96, 0.78, 0.30, 0.16) if mine else Color(1, 1, 1, 0.04), true)
		c.draw_rect(cell, gold if mine else Color(1, 1, 1, 0.10), false, 1.0)
		var label := "FULL" if half == 1 else "SIMPLE"
		var size_px := 8 if cell.size.y < 18.0 else 9
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		c.draw_string(font, Vector2(cell.position.x + (cell.size.x - w) * 0.5,
			cell.position.y + cell.size.y * 0.5 + float(size_px) * 0.36), label,
			HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, gold if mine else dim)

func _draw_profile(c: CanvasItem, r: Rect2, font: Font) -> void:
	c.draw_style_box(_btn, r)
	var label := "PROFILE  ›"
	var size_px := 8 if r.size.y < 18.0 else 10
	var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
	c.draw_string(font, Vector2(r.position.x + (r.size.x - w) * 0.5, r.position.y + r.size.y * 0.5 + float(size_px) * 0.36), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, gold)

func _draw_stats_toggle(c: CanvasItem, r: Rect2, font: Font) -> void:
	c.draw_rect(r, Color(1, 1, 1, 0.04), true)
	c.draw_rect(r, gold if stats_open else Color(1, 1, 1, 0.10), false, 1.0)
	var label := "HIDE" if stats_open else "SHOW"
	_label(c, Vector2(r.position.x + 6, r.position.y + r.size.y * 0.5 + 3.0), label, 8, gold, font)
	_stats_chevron(c, Vector2(r.end.x - 10.0, r.position.y + r.size.y * 0.5), stats_open, gold)

func draw(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, engine, game) -> void:
	var p = player(engine, game)
	if p == null:
		return
	_compact = HudLayout.is_compact(vp)
	if _compact:
		_draw_compact(c, vp, f_bold, f_med, p, engine)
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


func _draw_sheet(c: CanvasItem, box: Rect2, f_bold: Font, p: Object, cols: int, row_h: float,
		label_size: int, value_size: int) -> void:
	var cells := AttrView.flat(str(p.role), _subs(p))
	if cells.is_empty():
		return
	var cell_w: float = box.size.x / float(cols)
	var rows: int = int(ceil(float(cells.size()) / float(maxi(cols, 1))))
	for i in range(cells.size()):
		var col: int = i % cols
		var row: int = i / cols
		if float(row) >= ceil(float(box.size.y) / row_h):
			return
		var cell: Array = cells[i]
		var x: float = box.position.x + cell_w * float(col)
		var y: float = box.position.y + row_h * float(row) + row_h - 3.0
		_label(c, Vector2(x, y), str(cell[0]), label_size, dim, f_bold)
		_label_right(c, x + cell_w - 10.0, y, str(cell[1]), value_size, ink, f_bold)


func _draw_compact(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, p, engine) -> void:
	var box := rect_for(vp)
	var w := box.size.x
	var h := box.size.y
	var x := box.position.x
	var y := box.position.y
	var team: Dictionary = engine.teams[p.team]["data"]
	c.draw_style_box(_bg, Rect2(x, y, w, h))
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 4), team["color"])
	c.draw_rect(Rect2(x + 12, y + 11, 3, 20), gold)
	_label(c, Vector2(x + 22, y + 25), "#%d" % p.number, 13, gold, f_bold)
	_label(c, Vector2(x + 52, y + 26), p.name.to_upper(), 16, ink, f_bold)
	_label(c, Vector2(x + 22, y + 41), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label], 9, dim, f_med)
	_label_right(c, x + w - 14, y + 27, str(p.attr["ovr"]), 20, ink, f_bold)
	_label_right(c, x + w - 14, y + 41, "OVR", 8, dim, f_bold)
	_label(c, Vector2(x + 22, y + 57), "ATTRIBUTES", 8, dim, f_bold)
	_draw_attrs_door(c, attrs_rect(vp), f_bold)
	_draw_profile(c, profile_rect(vp), f_bold)
	var attrs := _attrs(p)
	var cw: float = (w - 34.0) / float(attrs.size())
	for i in range(attrs.size()):
		var ax: float = x + 22.0 + cw * float(i)
		var val: float = _value(p, str(attrs[i][1]))
		_label(c, Vector2(ax, y + 68), str(attrs[i][0]), 8, dim, f_bold)
		c.draw_rect(Rect2(ax, y + 71, cw - 8.0, 4), Color(1, 1, 1, 0.08))
		c.draw_rect(Rect2(ax, y + 71, (cw - 8.0) * val / 100.0, 4), team["color"].lerp(Color.WHITE, 0.10))
		_label(c, Vector2(ax, y + 87), str(int(val)), 10, ink, f_bold)
	if h < 108.0:
		return
	if not stats_open:
		var strip := Rect2(x + 22, y + h - 22, w - 44, 16)
		c.draw_style_box(_chip, strip)
		_label(c, Vector2(x + 30, y + h - 11), "MATCH STATS", label_weight, dim, f_bold)
		_stats_chevron(c, Vector2(x + w - 32, y + h - 14), false, gold)
		return
	c.draw_line(Vector2(x + 22, y + 90), Vector2(x + w - 22, y + 90), Color(1, 1, 1, 0.07), 1)
	_stats_chevron(c, Vector2(x + w - 26, y + 98), true, gold)
	var st: Dictionary = p.stats
	var cells := [
		["PASSES", "%d/%d" % [st["passes_ok"], st["passes"]]],
		["SHOTS", str(st["shots"])],
		["TACKLES", str(st["tackles"])],
		["INTS", str(st["interceptions"])],
		["DISP", str(st.get("dispossessions", 0))],
		["RATING", "%.1f" % rating(p)],
	]
	var nw: float = (w - 34.0) / float(cells.size())
	for i in range(cells.size()):
		var nx: float = x + 22.0 + nw * float(i)
		_label(c, Vector2(nx, y + 97), str(cells[i][0]), 7, dim, f_bold)
		_label(c, Vector2(nx, y + 109), str(cells[i][1]), 11, ink, f_bold)


func _draw_column(c: CanvasItem, vp: Vector2, f_bold: Font, f_med: Font, p, engine) -> void:
	var w := W
	var h := H
	var x: float = vp.x - 12.0 - w
	var y := 176.0
	var team: Dictionary = engine.teams[p.team]["data"]
	c.draw_style_box(_bg, Rect2(x, y, w, h))
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 4), team["color"])
	_label(c, Vector2(x + 14, y + 27), "#%d" % p.number, 16, gold, f_bold)
	_label(c, Vector2(x + 44, y + 28), p.name.to_upper(), 17, ink, f_bold)
	_label(c, Vector2(x + 14, y + 47), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label], 9, dim, f_med)
	_label_right(c, x + w - 14, y + 29, str(p.attr["ovr"]), 24, ink, f_bold)
	_label_right(c, x + w - 14, y + 45, "OVR", 8, dim, f_bold)
	var attrs := _attrs(p)
	var ay: float = y + 68.0
	_label(c, Vector2(x + 14, ay), "ATTRIBUTES", 9, dim, f_bold)
	ay += 10.0
	if mode == "FULL":
		_draw_sheet(c, Rect2(x + 14.0, ay, w - 28.0, 9.0 * 11.0), f_bold, p, 4, 11.0, 8, 10)
		ay += 9.0 * 11.0 + 6.0
	else:
		for a in attrs:
			var val: float = _value(p, str(a[1]))
			_label(c, Vector2(x + 14, ay + 10), str(a[0]), 9, dim, f_bold)
			c.draw_rect(Rect2(x + 46, ay + 2, 168, 6), Color(1, 1, 1, 0.07))
			c.draw_rect(Rect2(x + 46, ay + 2, 168 * val / 100.0, 6), team["color"].lerp(Color.WHITE, 0.10))
			_label_right(c, x + w - 14, ay + 10, str(int(val)), 10, ink, f_bold)
			ay += 15.0
		ay += 8.0
	_draw_attrs_door(c, attrs_rect(vp), f_bold)
	var sy := _column_stats_y()
	c.draw_line(Vector2(x + 16, sy), Vector2(x + w - 16, sy), Color(1, 1, 1, 0.07), 1)
	_label(c, Vector2(x + 14, sy + 12), "MATCH STATS", 9, dim, f_bold)
	_draw_stats_toggle(c, stats_door(vp), f_bold)
	ay = sy + 22.0
	var rows := 0
	if stats_open:
		var st: Dictionary = p.stats
		var cells := [
			["PASSES", "%d/%d" % [st["passes_ok"], st["passes"]]], ["SHOTS", str(st["shots"])],
			["TACKLES", str(st["tackles"])], ["INTS", str(st["interceptions"])],
			["DISP", str(st.get("dispossessions", 0))], ["TOUCHES", str(st["touches"])],
			["DIST", "%.1f km" % (st["distance"] / 1000.0)], ["RATING", "%.1f" % rating(p)],
		]
		var cw: float = (w - 28.0) / 3.0
		rows = int(ceil(float(cells.size()) / 3.0))
		for i in range(cells.size()):
			var cx: float = x + 14.0 + float(i % 3) * cw
			var cy: float = ay + float(i / 3) * 34.0
			_label(c, Vector2(cx, cy), str(cells[i][0]), 8, dim, f_bold)
			_label(c, Vector2(cx, cy + 16), str(cells[i][1]), 15, ink, f_bold)
		ay += 34.0 * float(rows) + 8.0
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
	_label(c, Vector2(x + 14, y + h - 12), hint, 8, dim, f_med)
	_draw_profile(c, profile_rect(vp), f_bold)

func _attrs(p) -> Array:
	if p.is_gk:
		return [["DIV", "div"], ["HAN", "han"], ["KIC", "kic"], ["REF", "ref"], ["SPD", "spd"]]
	return [["PAC", "pac"], ["SHO", "sho"], ["PAS", "pas"], ["DRI", "dri"], ["DEF", "def"], ["PHY", "phy"]]

func _value(p, key: String) -> float:
	return float(p.gk[key]) if p.is_gk else float(p.attr[key])

func rating(p) -> float:


	return PLSimStats.rating(p.stats)

func _label(c: CanvasItem, pos: Vector2, s: String, size: int, color: Color, font: Font) -> void:
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

func _label_right(c: CanvasItem, right_x: float, y: float, s: String, size: int, color: Color, font: Font) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(font, Vector2(right_x - w, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
