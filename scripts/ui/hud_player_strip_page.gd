class_name HudPlayerStripPage
extends RefCounted


static func attrs(p: Object) -> Array:
	if p.is_gk:
		return [["DIV", "div"], ["HAN", "han"], ["KIC", "kic"], ["REF", "ref"], ["SPD", "spd"]]
	return [["PAC", "pac"], ["SHO", "sho"], ["PAS", "pas"], ["DRI", "dri"], ["DEF", "def"],
		["PHY", "phy"]]


static func value(p: Object, key: String) -> float:
	return float(p.gk[key]) if p.is_gk else float(p.attr[key])


static func stat_rows(p: Object) -> Array:
	var st: Dictionary = p.stats
	return [
		["PASSES", "%d/%d" % [st["passes_ok"], st["passes"]]], ["SHOTS", str(st["shots"])],
		["TACKLES", str(st["tackles"])], ["INTS", str(st["interceptions"])],
		["DISP", str(st.get("dispossessions", 0))], ["TOUCHES", str(st["touches"])],
		["DIST", "%.1f km" % (st["distance"] / 1000.0)], ["RATING", "%.1f" % rating(p)],
	]


static func rating(p: Object) -> float:
	return PLSimStats.rating(p.stats)


static func draw_attrs_door(c: CanvasItem, r: Rect2, font: Font, compact: bool,
		mode: String, gold: Color, dim: Color) -> void:
	if compact:
		var size_px := 8 if r.size.y < 18.0 else 9
		c.draw_rect(r, Color(1, 1, 1, 0.04), true)
		c.draw_rect(r, Color(1, 1, 1, 0.10), false, 1.0)
		var text := "FULL SHEET  ›"
		var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		draw_label(c, Vector2(r.position.x + r.size.x - w - 4.0,
			r.position.y + r.size.y * 0.5 + float(size_px) * 0.36), text,
			size_px, gold, font)
		return
	for half in range(2):
		var cell := HudPlayerCardGeometry.half_rect(r, half)
		var mine := (half == 1) == (mode == "FULL")
		c.draw_rect(cell, Color(0.96, 0.78, 0.30, 0.16) if mine else Color(1, 1, 1, 0.04), true)
		c.draw_rect(cell, gold if mine else Color(1, 1, 1, 0.10), false, 1.0)
		var label := "FULL" if half == 1 else "SIMPLE"
		var size_px := 8 if cell.size.y < 18.0 else 9
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		draw_label(c, Vector2(cell.position.x + (cell.size.x - w) * 0.5,
			cell.position.y + cell.size.y * 0.5 + float(size_px) * 0.36), label,
			size_px, gold if mine else dim, font)


static func draw_sheet(c: CanvasItem, box: Rect2, font: Font, p: Object, subs: Dictionary,
		cols: int, row_h: float, label_size: int, value_size: int, ink: Color,
		dim: Color) -> void:
	var cells := AttrView.flat(str(p.role), subs)
	if cells.is_empty():
		return
	var cell_w: float = box.size.x / float(cols)
	for i in range(cells.size()):
		var col: int = i % cols
		var row: int = i / cols
		if float(row) >= ceil(float(box.size.y) / row_h):
			return
		var cell: Array = cells[i]
		var x: float = box.position.x + cell_w * float(col)
		var y: float = box.position.y + row_h * float(row) + row_h - 3.0
		draw_label(c, Vector2(x, y), str(cell[0]), label_size, dim, font)
		draw_label_right(c, x + cell_w - 10.0, y, str(cell[1]), value_size, ink, font)


static func draw_strip(c: CanvasItem, vp: Vector2, font: Font, p: Object, team: Dictionary,
		stats_open: bool, gold: Color, ink: Color, dim: Color,
		label_weight: int, bg: StyleBoxFlat, chip: StyleBoxFlat, on_chevron: Callable) -> void:
	var box := HudPlayerCardGeometry.rect_for(vp)
	var w := box.size.x
	var h := box.size.y
	var x := box.position.x
	var y := box.position.y
	c.draw_style_box(bg, Rect2(x, y, w, h))
	c.draw_rect(Rect2(x + 1, y + 1, w - 2, 4), team["color"])
	c.draw_rect(Rect2(x + 12, y + 11, 3, 20), gold)
	draw_label(c, Vector2(x + 22, y + 25), "#%d" % p.number, 13, gold, font)
	draw_label(c, Vector2(x + 52, y + 26), p.name.to_upper(), 16, ink, font)
	draw_label(c, Vector2(x + 22, y + 41), "%s  ·  %s" % [team["name"].to_upper(), p.pos_label],
		9, dim, font)
	draw_label_right(c, x + w - 14, y + 27, str(p.attr["ovr"]), 20, ink, font)
	draw_label_right(c, x + w - 14, y + 41, "OVR", 8, dim, font)
	draw_label(c, Vector2(x + 22, y + 57), "ATTRIBUTES", 8, dim, font)
	draw_attrs_door(c, HudPlayerCardGeometry.attrs_rect(vp), font, true, "", gold, dim)
	var list := attrs(p)
	var cw: float = (w - 34.0) / float(list.size())
	for i in range(list.size()):
		var ax: float = x + 22.0 + cw * float(i)
		var val: float = value(p, str(list[i][1]))
		draw_label(c, Vector2(ax, y + 68), str(list[i][0]), 8, dim, font)
		c.draw_rect(Rect2(ax, y + 71, cw - 8.0, 4), Color(1, 1, 1, 0.08))
		c.draw_rect(Rect2(ax, y + 71, (cw - 8.0) * val / 100.0, 4), team["color"].lerp(Color.WHITE, 0.10))
		draw_label(c, Vector2(ax, y + 87), str(int(val)), 10, ink, font)
	if h < HudPlayerCardGeometry.COMPACT_STATS_MIN_H:
		return
	if not stats_open:
		var strip := Rect2(x + 22, y + h - 22, w - 44, 16)
		c.draw_style_box(chip, strip)
		draw_label(c, Vector2(x + 30, y + h - 11), "MATCH STATS", label_weight, dim, font)
		chevron(c, on_chevron, Vector2(x + w - 32, y + h - 14), false, gold)
		return
	c.draw_line(Vector2(x + 22, y + 90), Vector2(x + w - 22, y + 90), Color(1, 1, 1, 0.07), 1)
	chevron(c, on_chevron, Vector2(x + w - 26, y + 98), true, gold)
	stat_cells(c, x + 22.0, y + 97.0, (w - 34.0) / 6.0, 6, p, font, ink, dim)


static func stat_cells(c: CanvasItem, x: float, y: float, cell_w: float, per_row: int,
		p: Object, font: Font, ink: Color, dim: Color) -> void:
	var compact := per_row == 6
	var cells := stat_rows(p)
	var row_h: float = HudPlayerCardGeometry.card_row_h(compact)
	for i in range(cells.size()):
		var cx: float = x + cell_w * float(i % per_row)
		var cy: float = y + row_h * float(i / per_row)
		draw_label(c, Vector2(cx, cy), str(cells[i][0]),
			HudPlayerCardGeometry.card_label_px(compact), dim, font)
		draw_label(c, Vector2(cx, cy + HudPlayerCardGeometry.card_value_lead(compact)),
			str(cells[i][1]), HudPlayerCardGeometry.card_value_px(compact), ink, font)


static func chevron(c: CanvasItem, on_chevron: Callable, at: Vector2, open: bool, col: Color) -> void:
	on_chevron.call()
	_triangle(c, at, open, col)


static func draw_chevron(c: CanvasItem, at: Vector2, open: bool, col: Color) -> void:
	_triangle(c, at, open, col)


static func _triangle(c: CanvasItem, at: Vector2, open: bool, col: Color) -> void:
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
	c.draw_colored_polygon(tri, col)


static func draw_label(c: CanvasItem, pos: Vector2, s: String, size: int, color: Color,
		font: Font) -> void:
	c.draw_string(font, pos, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func draw_label_right(c: CanvasItem, right_x: float, y: float, s: String, size: int,
		color: Color, font: Font) -> void:
	var w: float = font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	c.draw_string(font, Vector2(right_x - w, y), s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)
