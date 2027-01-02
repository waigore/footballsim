class_name HudPlayerCardColumn
extends RefCounted


var mode := "SIMPLIFIED"
var stats_open := true
var touch := false
var _bg := StyleBoxFlat.new()
var _btn := StyleBoxFlat.new()


func _init(panel: Color) -> void:
	_bg.bg_color = panel
	_bg.set_corner_radius_all(12)
	_bg.set_border_width_all(1)
	_bg.border_color = Color(1, 1, 1, 0.10)
	_btn.bg_color = Color(0.075, 0.105, 0.125, 0.98)
	_btn.set_corner_radius_all(5)
	_btn.set_border_width_all(1)
	_btn.border_color = Color(0.96, 0.78, 0.30, 0.45)


func paint(c: CanvasItem, vp: Vector2, tokens: HudPlayerCardInk, p: Object,
		team: Dictionary, attrs: Array, sheet_cells: Array, stat_rows: Array,
		f_bold: Font, f_med: Font) -> int:
	var box := HudPlayerCardGeometry.rect_for(vp)
	var w := box.size.x
	var h := box.size.y
	var x: float = box.position.x
	var y := HudPlayerCardGeometry.TOP
	c.draw_style_box(_bg, Rect2(x, y, w, h))
	tokens.header(c, x, y, w, false, p, team, f_bold, f_med)
	tokens.label(c, Vector2(x + 14, y + HudPlayerCardInk.name_baseline()), "#%d" % p.number,
		&"body", tokens.gold, f_bold)
	tokens.label(c, Vector2(x + 14, y + float(HudPlayerCardGeometry.attrs_layout()["title"])),
		"ATTRIBUTES", HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
	var ay: float = y + float(HudPlayerCardGeometry.attrs_layout()["top"])
	ay = _draw_column_attrs(c, x, w, ay, f_bold, p, team, attrs, sheet_cells, tokens)
	_draw_attrs_door(c, HudPlayerCardGeometry.attrs_rect(vp), tokens, f_bold)
	var sy := HudPlayerCardGeometry.stats_y(mode)
	c.draw_line(Vector2(x + 16, sy), Vector2(x + w - 16, sy), Color(1, 1, 1, 0.07), 1)
	tokens.label(c, Vector2(x + 14, sy + float(HudPlayerCardGeometry.stats_text_layout()["label"])),
		"MATCH STATS", HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
	_draw_stats_toggle(c, HudPlayerCardGeometry.stats_door(vp), tokens, f_bold)
	var rows := 0
	if stats_open:
		_stat_cells(c, x + 14.0, sy + float(HudPlayerCardGeometry.stats_text_layout()["cells"]),
			(w - 28.0) / 3.0, 3, stat_rows, tokens, f_bold)
		rows = int(ceil(8.0 / 3.0))
	ay = HudPlayerCardGeometry.column_involvement_top(sy, rows)
	_draw_involvements(c, x, ay, y + h, rows, f_bold, f_med, p, tokens)
	_draw_profile(c, HudPlayerCardGeometry.profile_rect(vp), tokens, f_bold)
	return 1


func _draw_column_attrs(c: CanvasItem, x: float, w: float, ay: float, f_bold: Font,
		p: Object, team: Dictionary, attrs: Array, sheet_cells: Array,
		tokens: HudPlayerCardInk) -> float:
	if mode == "FULL":
		var sheet_h: float = float(HudPlayerCardGeometry.SHEET_ROWS) \
			* float(HudPlayerCardGeometry.attrs_layout()["sheet_row"])
		_draw_sheet(c, Rect2(x + 14.0, ay, w - 28.0, sheet_h), f_bold, sheet_cells, tokens)
		return ay + sheet_h + 6.0
	var row_h: float = float(HudPlayerCardGeometry.attrs_layout()["simple_row"])
	var base: float = float(HudPlayerCardGeometry.attrs_layout()["attr_base"])
	for a in attrs:
		var val: float = HudPlayerCardInk.value(p, str(a[1]))
		tokens.label(c, Vector2(x + 14, ay + base), str(a[0]),
			HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
		c.draw_rect(Rect2(x + 46, ay + 2, 168, 6), Color(1, 1, 1, 0.07))
		c.draw_rect(Rect2(x + 46, ay + 2, 168 * val / 100.0, 6),
			team["color"].lerp(Color.WHITE, 0.10))
		tokens.label_right(c, x + w - 14, ay + base, str(int(val)),
			HudPlayerCardGeometry.VALUE_ROLE, tokens.ink, f_bold)
		ay += row_h
	return ay + 8.0


func _draw_sheet(c: CanvasItem, box: Rect2, f_bold: Font, cells: Array,
		tokens: HudPlayerCardInk) -> void:
	if cells.is_empty():
		return
	var cols := HudPlayerCardGeometry.SHEET_COLS
	var row_h := float(HudPlayerCardGeometry.attrs_layout()["sheet_row"])
	var base := float(HudPlayerCardGeometry.attrs_layout()["attr_base"])
	var cell_w: float = box.size.x / float(cols)
	for i in range(cells.size()):
		var col: int = i % cols
		var row: int = i / cols
		if row >= HudPlayerCardGeometry.SHEET_ROWS:
			return
		var cell: Array = cells[i]
		var x: float = box.position.x + cell_w * float(col)
		var y: float = box.position.y + row_h * float(row) + base
		tokens.label(c, Vector2(x, y), str(cell[0]), HudPlayerCardGeometry.LABEL_ROLE,
			tokens.dim, f_bold)
		tokens.label_right(c, x + cell_w - 10.0, y, str(cell[1]),
			HudPlayerCardGeometry.VALUE_ROLE, tokens.ink, f_bold)


func _draw_stats_toggle(c: CanvasItem, r: Rect2, tokens: HudPlayerCardInk, font: Font) -> void:
	c.draw_rect(r, Color(1, 1, 1, 0.04), true)
	c.draw_rect(r, tokens.gold if stats_open else Color(1, 1, 1, 0.10), false, 1.0)
	var label := "HIDE" if stats_open else "SHOW"
	var role: StringName = HudPlayerCardGeometry.LABEL_ROLE
	var px: int = UiTypography.hud_size(role)
	tokens.label(c, Vector2(r.position.x + 6, r.position.y + r.size.y * 0.5 + float(px) * 0.36),
		label, role, tokens.gold, font)
	tokens.chevron(c, Vector2(r.end.x - 10.0, r.position.y + r.size.y * 0.5), stats_open)


func _stat_cells(c: CanvasItem, x: float, y: float, cell_w: float, per_row: int,
		stat_rows: Array, tokens: HudPlayerCardInk, f_bold: Font) -> void:
	var row_h: float = HudPlayerCardGeometry.card_row_h(false)
	var label_role: StringName = HudPlayerCardGeometry.card_label_role(false)
	var value_role: StringName = HudPlayerCardGeometry.card_value_role(false)
	var lead: float = HudPlayerCardGeometry.card_value_lead(false)
	for i in range(stat_rows.size()):
		var cx: float = x + cell_w * float(i % per_row)
		var cy: float = y + row_h * float(i / per_row)
		tokens.label(c, Vector2(cx, cy), str(stat_rows[i][0]), label_role, tokens.dim, f_bold)
		tokens.label(c, Vector2(cx, cy + lead), str(stat_rows[i][1]), value_role,
			tokens.ink, f_bold)


func _draw_involvements(c: CanvasItem, x: float, ay: float, bottom: float, rows: int,
		f_bold: Font, f_med: Font, p: Object, tokens: HudPlayerCardInk) -> void:
	tokens.label(c, Vector2(x + 14, ay), "MATCH INVOLVEMENTS",
		HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
	var list: Array = p.involvements
	var start := maxi(0, list.size() - (9 - rows))
	var metrics := HudPlayerCardGeometry.column_involve_metrics(ay, list.size() - start, bottom)
	var first: float = float(metrics["first"])
	var pitch: float = float(metrics["pitch"])
	for i in range(start, list.size()):
		var inv: Dictionary = list[i]
		var ty: float = first + float(i - start) * pitch
		tokens.label(c, Vector2(x + 14, ty), "%d'" % int(inv["minute"]),
			HudPlayerCardGeometry.LABEL_ROLE, tokens.gold, f_bold)
		var txt: String = str(inv["text"])
		if txt.length() > 32:
			txt = txt.substr(0, 31) + "…"
		tokens.label(c, Vector2(x + 40, ty), txt, HudPlayerCardGeometry.LABEL_ROLE,
			Color(0.84, 0.89, 0.91), f_med)
	var hint := "TAP THE PITCH TO CLEAR" if touch else "CLICK PLAYER AGAIN TO CLEAR"
	tokens.label(c, Vector2(x + 14, float(metrics["hint"])),
		hint, HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_med)


func _draw_attrs_door(c: CanvasItem, r: Rect2, tokens: HudPlayerCardInk, font: Font) -> void:
	var role: StringName = HudPlayerCardGeometry.LABEL_ROLE
	var px: int = UiTypography.hud_size(role)
	for half in range(2):
		var cell := HudPlayerCardGeometry.half_rect(r, half)
		var mine := (half == 1) == (mode == "FULL")
		c.draw_rect(cell, Color(0.96, 0.78, 0.30, 0.16) if mine else Color(1, 1, 1, 0.04), true)
		c.draw_rect(cell, tokens.gold if mine else Color(1, 1, 1, 0.10), false, 1.0)
		var label := "FULL" if half == 1 else "SIMPLE"
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
		var at := Vector2(cell.position.x + (cell.size.x - w) * 0.5,
			cell.position.y + cell.size.y * 0.5 + float(px) * 0.36)
		tokens.label(c, at, label, role, tokens.gold if mine else tokens.dim, font)


func _draw_profile(c: CanvasItem, r: Rect2, tokens: HudPlayerCardInk, font: Font) -> void:
	c.draw_style_box(_btn, r)
	var label := "PROFILE  ›"
	var role: StringName = HudPlayerCardGeometry.LABEL_ROLE
	var px: int = UiTypography.hud_size(role)
	var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2(r.position.x + (r.size.x - w) * 0.5,
		r.position.y + r.size.y * 0.5 + float(px) * 0.36)
	tokens.label(c, at, label, role, tokens.gold, font)
