class_name WikiRowHead
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	if bool(row.get("abs", false)):
		_abs(parent, row, palette)
		return
	_flat(parent, row, palette)


static func _flat(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var x := 0.0
	var ink := _ink(palette)
	var base_w: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	for i in range(cols.size()):
		var cw: float = base_w * float(widths[i])
		var label := str(cols[i])
		var right: bool = not text_cols.has(i) and i != 0
		var text_x: float = x + cw - 8.0 if right else x
		_entry(parent, i, label, x, cw, right, ink, row, text_x, INF)
		x += cw
	_rule(parent, _rule_color(palette))


static func _abs(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var prefix := WikiTableLayout.column_prefix(widths)
	var pinned := mini(int(row.get("pinned", 0)), cols.size())
	var sx := float(row.get("scroll_x", 0.0))
	var pin_w := float(prefix[pinned]) if pinned < prefix.size() else 0.0
	var limit: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	var ink := _ink(palette)
	if sx <= 0.0:
		for i in range(cols.size()):
			_abs_cell(parent, row, i, float(prefix[i]), float(widths[i]), text_cols, ink,
				limit)
	else:
		for i in range(pinned, cols.size()):
			var x := float(prefix[i]) - sx
			if x + float(widths[i]) <= pin_w or x >= limit:
				continue
			_abs_cell(parent, row, i, x, float(widths[i]), text_cols, ink, limit)
		if pinned > 0:
			WikiText.block(parent, "PinBg", WikiRowPaint.base_bg(palette), Vector2.ZERO,
				Vector2(pin_w, parent.size.y))
			for i in range(pinned):
				_abs_cell(parent, row, i, float(prefix[i]), float(widths[i]), text_cols,
					ink, INF)
			WikiText.block(parent, "PinRule", Color(1, 1, 1, 0.16), Vector2(pin_w, 0.0),
				Vector2(1.0, parent.size.y))
	_rule(parent, _rule_color(palette))


static func _abs_cell(parent: Control, row: Dictionary, i: int, x: float, cw: float,
		text_cols: Array, ink: Color, limit: float) -> void:
	var cols: Array = row["cols"]
	if x >= limit:
		return
	var right: bool = not text_cols.has(i) and i != 0
	var text_x: float = x + cw - 8.0 if right else x + 6.0
	_entry(parent, i, str(cols[i]), x, cw, right, ink, row, text_x, limit)


static func _sort_flags(row: Dictionary, i: int) -> Dictionary:
	var col_ids: Array = row.get("col_ids", [])
	var sortable: Array = row.get("sortable", [])
	var col_id := str(col_ids[i]) if i < col_ids.size() else ""
	var can: bool = col_id != "" and i < sortable.size() and bool(sortable[i])
	var sort_col := str(row.get("sort_col", ""))
	var dir := str(row.get("sort_dir", ""))
	var active: bool = can and sort_col == col_id \
		and (dir == WikiTableSort.DIR_ASC or dir == WikiTableSort.DIR_DESC)
	return {"sortable": can, "active": active, "dir": dir}


static func _entry(parent: Control, i: int, label: String, x: float, cw: float,
		right: bool, ink: Color, row: Dictionary, text_x: float, limit: float) -> void:
	var height: float = float((row.get("rect", Rect2()) as Rect2).size.y)
	if height <= 0.0:
		height = parent.size.y
	var flags := _sort_flags(row, i)
	var sortable: bool = bool(flags["sortable"])
	var active: bool = bool(flags["active"])
	var dir := str(flags["dir"])
	var touch: bool = bool(row.get("touch", false))
	var role: StringName = WikiTableLayout.HEAD_PX
	var px: int = UiTypography.size(role)
	var base: float = ChromeRhythm.row_baseline(height, UiTheme.bold(), role)
	var room: float = maxf(cw - 8.0, 0.0)
	if not right and limit < INF:
		room = minf(room, limit - text_x)
		if room <= 2.0:
			return
	if right and x + cw > limit:
		return
	var glyph := ""
	if active:
		glyph = WikiTableSort.ARROW_UP if dir == WikiTableSort.DIR_ASC \
			else WikiTableSort.ARROW_DOWN
	var below: bool = active and WikiTableLayout.head_arrow_below(label, cw, dir)
	var shown := label
	if active and not below:
		shown = "%s %s" % [label, glyph]
	var text_ink: Color = UiTheme.color(&"gold") if active else ink
	if right:
		WikiRowPaint.text_right(parent, "Col%d" % i, role, true, text_ink, shown, text_x, base)
	else:
		WikiRowPaint.text(parent, "Col%d" % i, role, true, text_ink, shown,
			Vector2(text_x, base), room)
	if active and below:
		var arrow_y: float = base + float(px) + 2.0
		if right:
			WikiRowPaint.text_right(parent, "Sort%d" % i, role, true,
				UiTheme.color(&"gold"), glyph, text_x, arrow_y)
		else:
			WikiRowPaint.text(parent, "Sort%d" % i, role, true,
				UiTheme.color(&"gold"), glyph, Vector2(text_x, arrow_y), room)
	if not sortable:
		return
	var font := UiTheme.bold()
	var measured: float = font.get_string_size(shown, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var rule_w: float = clampf(measured, 6.0, maxf(room, 6.0))
	var rule_x: float = text_x - rule_w if right else text_x
	var rule_y: float = minf(base + 3.0, height - 1.0)
	WikiText.block(parent, "SortRule%d" % i, UiTheme.color(&"gold") if active
		else Color(UiTheme.color(&"text"), 0.18), Vector2(rule_x, rule_y),
		Vector2(rule_w, 1.0))


static func _ink(palette: Dictionary) -> Color:
	if bool(palette.get("themed", false)):
		return palette.get("ink", WikiRowPaint.muted())
	return WikiRowPaint.muted()


static func _rule_color(palette: Dictionary) -> Color:
	if bool(palette.get("themed", false)):
		return Color(palette.get("bar", UiTokens.C_GOLD), 0.30)
	return Color(1, 1, 1, 0.10)


static func _rule(parent: Control, rule: Color) -> void:
	WikiText.block(parent, "Rule", rule, Vector2(0.0, parent.size.y),
		Vector2(parent.size.x, 1.0))
