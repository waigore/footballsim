class_name HudPlayerCardStrip
extends RefCounted


var stats_open := true
var label_weight: StringName = &"caption"
var _bg := StyleBoxFlat.new()
var _btn := StyleBoxFlat.new()
var _chip := StyleBoxFlat.new()


func _init(panel: Color, sheet: Color) -> void:
	_bg.bg_color = panel
	_bg.set_corner_radius_all(12)
	_bg.set_border_width_all(1)
	_bg.border_color = Color(1, 1, 1, 0.10)
	_btn.bg_color = sheet
	_btn.set_corner_radius_all(5)
	_btn.set_border_width_all(1)
	_btn.border_color = Color(0.96, 0.78, 0.30, 0.45)
	_chip.bg_color = Color(1, 1, 1, 0.05)
	_chip.set_corner_radius_all(5)
	_chip.set_border_width_all(1)
	_chip.border_color = Color(1, 1, 1, 0.10)


func paint(c: CanvasItem, vp: Vector2, box: Rect2, tokens: HudPlayerCardInk, p: Object,
		team: Dictionary, attrs: Array, sheet_cells: Array, stat_rows: Array,
		f_bold: Font, f_med: Font) -> int:
	var w := box.size.x
	var h := box.size.y
	var x := box.position.x
	var y := box.position.y
	c.draw_style_box(_bg, Rect2(x, y, w, h))
	tokens.header(c, x, y, w, true, p, team, f_bold, f_med)
	tokens.label(c, Vector2(x + 22, y + HudPlayerCardInk.name_baseline()), "#%d" % p.number,
		&"body", tokens.gold, f_bold)
	var sl := HudPlayerCardGeometry.strip_layout()
	tokens.label(c, Vector2(x + 22, y + float(sl["attrs_title"])),
		"ATTRIBUTES", HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
	_draw_attrs_door(c, HudPlayerCardGeometry.attrs_rect(vp), tokens, f_bold)
	_draw_profile(c, HudPlayerCardGeometry.profile_rect(vp), tokens, f_bold)
	_draw_bars(c, x, y, w, p, team, attrs, tokens, f_bold)
	if h < HudPlayerCardGeometry.COMPACT_STATS_MIN_H:
		return 0
	return _draw_stats(c, x, y, w, h, p, stat_rows, tokens, f_bold)


func _draw_bars(c: CanvasItem, x: float, y: float, w: float, p: Object, team: Dictionary,
		attrs: Array, tokens: HudPlayerCardInk, f_bold: Font) -> void:
	var sl := HudPlayerCardGeometry.strip_layout()
	var cw: float = (w - 34.0) / float(attrs.size())
	var label_y: float = y + float(sl["bar_label"])
	var bar_y: float = y + float(sl["bar_y"])
	var value_y: float = y + float(sl["bar_value"])
	for i in range(attrs.size()):
		var ax: float = x + 22.0 + cw * float(i)
		var val: float = HudPlayerCardInk.value(p, str(attrs[i][1]))
		tokens.label(c, Vector2(ax, label_y), str(attrs[i][0]),
			HudPlayerCardGeometry.LABEL_ROLE, tokens.dim, f_bold)
		c.draw_rect(Rect2(ax, bar_y, cw - 8.0, 4), Color(1, 1, 1, 0.08))
		c.draw_rect(Rect2(ax, bar_y, (cw - 8.0) * val / 100.0, 4),
			team["color"].lerp(Color.WHITE, 0.10))
		tokens.label(c, Vector2(ax, value_y), str(int(val)),
			HudPlayerCardGeometry.VALUE_ROLE, tokens.ink, f_bold)


func _draw_stats(c: CanvasItem, x: float, y: float, w: float, h: float, p: Object,
		stat_rows: Array, tokens: HudPlayerCardInk, f_bold: Font) -> int:
	var sl := HudPlayerCardGeometry.strip_layout()
	var cells_y: float = y + float(sl["cells"])
	var row_h: float = HudPlayerCardGeometry.card_row_h(true)
	var max_rows: int = int(floor((y + h - cells_y) / row_h))
	if not stats_open or max_rows <= 0:
		_draw_folded(c, x, y, w, h, tokens, f_bold)
		return 1
	var stats_top: float = y + float(sl["stats_top"])
	c.draw_line(Vector2(x + 22, stats_top), Vector2(x + w - 22, stats_top),
		Color(1, 1, 1, 0.07), 1)
	tokens.chevron(c, Vector2(x + w - 26, cells_y - 6), true)
	stat_cells(c, x + 22.0, cells_y, (w - 34.0) / 6.0, 6, stat_rows, tokens, f_bold,
		max_rows)
	return 1


func _draw_folded(c: CanvasItem, x: float, y: float, w: float, h: float,
		tokens: HudPlayerCardInk, f_bold: Font) -> void:
	var px: int = UiTypography.hud_size(label_weight)
	var chip_h: float = maxf(16.0, float(px) * 1.4)
	var strip := Rect2(x + 22, y + h - 4.0 - chip_h, w - 44, chip_h)
	c.draw_style_box(_chip, strip)
	var mid: float = strip.position.y + strip.size.y * 0.5
	tokens.label(c, Vector2(x + 30, mid + float(px) * 0.36), "MATCH STATS", label_weight,
		tokens.dim, f_bold)
	tokens.chevron(c, Vector2(x + w - 32, y + h - 14), false)


func stat_cells(c: CanvasItem, x: float, y: float, cell_w: float, per_row: int,
		stat_rows: Array, tokens: HudPlayerCardInk, f_bold: Font, max_rows: int = -1) -> void:
	var compact := per_row == 6
	var row_h: float = HudPlayerCardGeometry.card_row_h(compact)
	var label_role: StringName = HudPlayerCardGeometry.card_label_role(compact)
	var value_role: StringName = HudPlayerCardGeometry.card_value_role(compact)
	var lead: float = HudPlayerCardGeometry.card_value_lead(compact)
	for i in range(stat_rows.size()):
		var row: int = i / per_row
		if max_rows >= 0 and row >= max_rows:
			break
		var cx: float = x + cell_w * float(i % per_row)
		var cy: float = y + row_h * float(row)
		tokens.label(c, Vector2(cx, cy), str(stat_rows[i][0]), label_role, tokens.dim, f_bold)
		tokens.label(c, Vector2(cx, cy + lead), str(stat_rows[i][1]), value_role,
			tokens.ink, f_bold)


func _draw_attrs_door(c: CanvasItem, r: Rect2, tokens: HudPlayerCardInk, font: Font) -> void:
	var role: StringName = HudPlayerCardGeometry.LABEL_ROLE
	var px: int = UiTypography.hud_size(role)
	c.draw_style_box(_chip, r)
	var text := "FULL SHEET  ›"
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2(r.position.x + r.size.x - w - 4.0,
		r.position.y + r.size.y * 0.5 + float(px) * 0.36)
	tokens.label(c, at, text, role, tokens.gold, font)


func _draw_profile(c: CanvasItem, r: Rect2, tokens: HudPlayerCardInk, font: Font) -> void:
	c.draw_style_box(_btn, r)
	var label := "PROFILE  ›"
	var role: StringName = HudPlayerCardGeometry.LABEL_ROLE
	var px: int = UiTypography.hud_size(role)
	var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var at := Vector2(r.position.x + (r.size.x - w) * 0.5,
		r.position.y + r.size.y * 0.5 + float(px) * 0.36)
	tokens.label(c, at, label, role, tokens.gold, font)
