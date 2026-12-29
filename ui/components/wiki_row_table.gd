class_name WikiRowTable
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"thead":
			_head(parent, row, pal)
		"trow":
			_row(parent, row, hovered, followed, pal)
		"gridrow":
			_grid(parent, row, pal)
		"hscroll":
			_hscroll(parent, row)


static func _head(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	if bool(row.get("abs", false)):
		_head_abs(parent, row, palette)
		return
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var x := 0.0
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", Color(0.62, 0.72, 0.78)) if themed \
		else Color(0.62, 0.72, 0.78)
	var rule: Color = Color(palette.get("bar", UiTokens.C_GOLD), 0.30) if themed \
		else Color(1, 1, 1, 0.10)
	var base_w: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	for i in range(cols.size()):
		var cw: float = base_w * float(widths[i])
		var label := str(cols[i])
		var right: bool = not text_cols.has(i) and i != 0
		var text_x: float = x + cw - 8.0 if right else x
		_head_entry(parent, i, label, x, cw, right, ink, row, text_x, INF)
		x += cw
	WikiText.block(parent, "Rule", rule, Vector2(0.0, parent.size.y),
		Vector2(parent.size.x, 1.0))


static func _head_abs(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var prefix := _prefix(widths)
	var pinned := mini(int(row.get("pinned", 0)), cols.size())
	var sx := float(row.get("scroll_x", 0.0))
	var pin_w := float(prefix[pinned]) if pinned < prefix.size() else 0.0
	var limit: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", Color(0.62, 0.72, 0.78)) if themed \
		else Color(0.62, 0.72, 0.78)
	var rule: Color = Color(palette.get("bar", UiTokens.C_GOLD), 0.30) if themed \
		else Color(1, 1, 1, 0.10)
	if sx <= 0.0:
		for i in range(cols.size()):
			_head_abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
				text_cols, ink, limit)
	else:
		for i in range(pinned, cols.size()):
			var x := float(prefix[i]) - sx
			if x + float(widths[i]) <= pin_w or x >= limit:
				continue
			_head_abs_cell(parent, row, i, x, float(widths[i]), text_cols, ink, limit)
		if pinned > 0:
			WikiText.block(parent, "PinBg", _base_bg(palette), Vector2.ZERO,
				Vector2(pin_w, parent.size.y))
			for i in range(pinned):
				_head_abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
					text_cols, ink, INF)
			WikiText.block(parent, "PinRule", Color(1, 1, 1, 0.16), Vector2(pin_w, 0.0),
				Vector2(1.0, parent.size.y))
	WikiText.block(parent, "Rule", rule, Vector2(0.0, parent.size.y),
		Vector2(parent.size.x, 1.0))


static func _head_abs_cell(parent: Control, row: Dictionary, i: int, x: float, cw: float,
		text_cols: Array, ink: Color, limit: float) -> void:
	var cols: Array = row["cols"]
	if x >= limit:
		return
	var right: bool = not text_cols.has(i) and i != 0
	var text_x: float = x + cw - 8.0 if right else x + 6.0
	_head_entry(parent, i, str(cols[i]), x, cw, right, ink, row, text_x, limit)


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


static func _head_entry(parent: Control, i: int, label: String, x: float, cw: float,
		right: bool, ink: Color, row: Dictionary, text_x: float, limit: float) -> void:
	var height: float = float((row.get("rect", Rect2()) as Rect2).size.y)
	if height <= 0.0:
		height = parent.size.y
	var flags := _sort_flags(row, i)
	var sortable: bool = bool(flags["sortable"])
	var active: bool = bool(flags["active"])
	var dir := str(flags["dir"])
	var touch: bool = bool(row.get("touch", false))
	var px: int = WikiTableLayout.HEAD_PX
	var base: float = height * 0.5 + float(px) * 0.36 if touch else 15.0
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
		WikiRowPaint.text_right(parent, "Col%d" % i, px, true, text_ink, shown, text_x, base)
	else:
		WikiRowPaint.text(parent, "Col%d" % i, px, true, text_ink, shown,
			Vector2(text_x, base), room)
	if active and below:
		var arrow_y: float = base + float(px) + 2.0
		if right:
			WikiRowPaint.text_right(parent, "Sort%d" % i, px, true,
				UiTheme.color(&"gold"), glyph, text_x, arrow_y)
		else:
			WikiRowPaint.text(parent, "Sort%d" % i, px, true,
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


static func _row(parent: Control, row: Dictionary, hovered: bool, followed: Dictionary,
		palette: Dictionary) -> void:
	if bool(row.get("abs", false)):
		_row_abs(parent, row, hovered, followed, palette)
		return
	if hovered:
		WikiText.block(parent, "Hover", WikiRowPaint.chip(0.75), Vector2.ZERO, parent.size)
	elif int(row.get("index", 0)) % 2 == 1:
		WikiText.block(parent, "Stripe", Color(1, 1, 1, 0.022), Vector2.ZERO, parent.size)
	var accent := str(row.get("accent", ""))
	if accent != "":
		WikiText.block(parent, "Accent", Color(accent),
			Vector2(0.0, 3.0), Vector2(2.0, parent.size.y - 6.0))
	var widths: Array = row["widths"]
	var cells: Array = row["cells"]
	var text_cols: Array = row.get("text_cols", [1])
	var mark := int(row.get("club_cell", -1))
	var marked := mark >= 0 and followed.has(
		str((row.get("target", {}) as Dictionary).get("id", "")))
	var inner: float = WikiTableLayout.inner_width(row, Rect2(Vector2.ZERO, parent.size))
	var x := WikiTableLayout.ROW_LEAD
	var baseline := _baseline(parent.size.y)
	for i in range(cells.size()):
		var cw: float = inner * float(widths[i])
		var ink: Color = UiTheme.color(&"gold") if marked and i == mark \
			else UiTheme.color(&"text")
		var right: bool = not text_cols.has(i) and i != 0
		if right:
			WikiRowPaint.text_right(parent, "Cell%d" % i, 11, i == cells.size() - 1, ink,
				str(cells[i]), x + cw - 8.0, baseline)
		else:
			var lead := 0.0
			if i == mark:
				var target: Dictionary = row.get("target", {})
				if str(target.get("page", "")) == WikiModel.TEAM:
					lead = EntityLabel.flag_at(parent, 0, Vector2(x,
						parent.size.y * 0.5 - 6.0), 12.0,
						EntityLabel.club_flag(str(target.get("id", ""))))
			var bold_cell: bool = i == 1 and cells.size() >= 4
			var font: Font = UiTheme.bold() if bold_cell else UiTheme.medium()
			var shown := WikiText.fit(font, str(cells[i]), 11, cw - 8.0 - lead)
			WikiRowPaint.text(parent, "Cell%d" % i, 11, bold_cell, ink, shown,
				Vector2(x + lead, baseline), cw - 8.0 - lead)
		x += cw
	var action: Dictionary = row.get("action", {})
	if not action.is_empty():
		_badge(parent, action, WikiTableLayout.open_space(row))
	_chevron(parent, row, baseline)
	WikiText.block(parent, "Rule", Color(1, 1, 1, 0.05),
		Vector2(0.0, parent.size.y), Vector2(parent.size.x, 1.0))


static func _chevron(parent: Control, row: Dictionary, baseline: float) -> void:
	if not bool(row.get("open_pad", false)):
		return
	if (row.get("target", {}) as Dictionary).is_empty():
		return
	WikiRowPaint.text_right(parent, "Open", 12, true, UiTheme.color(&"dim"),
		ChromeRhythm.PLAY, parent.size.x - 6.0, baseline)


static func _row_abs(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary) -> void:
	if hovered:
		WikiText.block(parent, "Hover", WikiRowPaint.chip(0.75), Vector2.ZERO, parent.size)
	elif int(row.get("index", 0)) % 2 == 1:
		WikiText.block(parent, "Stripe", Color(1, 1, 1, 0.022), Vector2.ZERO, parent.size)
	var accent := str(row.get("accent", ""))
	if accent != "":
		WikiText.block(parent, "Accent", Color(accent),
			Vector2(0.0, 3.0), Vector2(2.0, parent.size.y - 6.0))
	var widths: Array = row["widths"]
	var cells: Array = row["cells"]
	var text_cols: Array = row.get("text_cols", [1])
	var prefix := _prefix(widths)
	var pinned := mini(int(row.get("pinned", 0)), cells.size())
	var sx := float(row.get("scroll_x", 0.0))
	var pin_w := float(prefix[pinned]) if pinned < prefix.size() else 0.0
	var mark := int(row.get("club_cell", -1))
	var marked := mark >= 0 and followed.has(
		str((row.get("target", {}) as Dictionary).get("id", "")))
	var baseline := _baseline(parent.size.y)
	var limit: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	var flags_used := 0
	if sx <= 0.0:
		for i in range(cells.size()):
			flags_used = _abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
				baseline, text_cols, mark, marked, flags_used, limit)
	else:
		for i in range(pinned, cells.size()):
			var x := float(prefix[i]) - sx
			if x + float(widths[i]) <= pin_w or x >= limit:
				continue
			flags_used = _abs_cell(parent, row, i, x, float(widths[i]), baseline,
				text_cols, mark, marked, flags_used, limit)
		if pinned > 0:
			WikiText.block(parent, "PinBg", _base_bg(palette), Vector2.ZERO,
				Vector2(pin_w, parent.size.y))
			if hovered:
				WikiText.block(parent, "HoverPin", WikiRowPaint.chip(0.75), Vector2.ZERO,
					Vector2(pin_w, parent.size.y))
			elif int(row.get("index", 0)) % 2 == 1:
				WikiText.block(parent, "StripePin", Color(1, 1, 1, 0.022), Vector2.ZERO,
					Vector2(pin_w, parent.size.y))
			if accent != "":
				WikiText.block(parent, "AccentPin", Color(accent), Vector2(0.0, 3.0),
					Vector2(2.0, parent.size.y - 6.0))
			WikiText.block(parent, "PinRule", Color(1, 1, 1, 0.12), Vector2(pin_w, 0.0),
				Vector2(1.0, parent.size.y))
			for i in range(pinned):
				flags_used = _abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
					baseline, text_cols, mark, marked, flags_used)
	var action: Dictionary = row.get("action", {})
	if not action.is_empty():
		_badge(parent, action, WikiTableLayout.open_space(row))
	_chevron(parent, row, baseline)
	WikiText.block(parent, "Rule", Color(1, 1, 1, 0.05),
		Vector2(0.0, parent.size.y), Vector2(parent.size.x, 1.0))


static func _abs_cell(parent: Control, row: Dictionary, i: int, x: float, cw: float,
		baseline: float, text_cols: Array, mark: int, marked: bool, flags_used: int,
		limit: float = INF) -> int:
	if x >= limit:
		return flags_used
	var cells: Array = row["cells"]
	var ink: Color = UiTheme.color(&"gold") if marked and i == mark else UiTheme.color(&"text")
	var flag_col := int(row.get("flag_col", -1))
	var lead := 0.0
	if i == flag_col:
		var code := str(row.get("flag", ""))
		var tex: Texture2D = EntityLabel.flag(code) if code != "" else null
		var box: float = EntityLabel.flag_at(parent, flags_used, Vector2(x + 6.0,
			parent.size.y * 0.5 - 6.0), 12.0, tex)
		if box > 0.0:
			lead = box + 5.0
			flags_used += 1
	if not text_cols.has(i) and i != 0 and i != flag_col:
		if x + cw > limit:
			return flags_used
		WikiRowPaint.text_right(parent, "Cell%d" % i, 11, false, ink, str(cells[i]),
			x + cw - 8.0, baseline)
	else:
		var bold: bool = i == 1 and cells.size() >= 4
		var font: Font = UiTheme.bold() if bold else UiTheme.medium()
		var room: float = minf(cw - 10.0 - lead, limit - (x + 6.0 + lead))
		if room > 1.0:
			var shown := WikiText.fit(font, str(cells[i]), 11, room)
			WikiRowPaint.text(parent, "Cell%d" % i, 11, bold, ink, shown,
				Vector2(x + 6.0 + lead, baseline), room)
	return flags_used


static func _hscroll(parent: Control, row: Dictionary) -> void:
	var content := float(row.get("content_w", 0.0))
	var view := float(row.get("view_w", 0.0))
	if content <= view + 0.01:
		return
	var track_w: float = parent.size.x
	var y := 3.0
	var h := 4.0
	WikiText.block(parent, "Track", Color(1, 1, 1, 0.07), Vector2(0.0, y), Vector2(track_w, h))
	var frac := clampf(view / content, 0.08, 1.0)
	var thumb_w := track_w * frac
	var span := content - view
	var offset := clampf(float(row.get("scroll_x", 0.0)) / maxf(span, 0.001), 0.0, 1.0)
	WikiText.block(parent, "Thumb", Color(1, 1, 1, 0.36),
		Vector2((track_w - thumb_w) * offset, y), Vector2(thumb_w, h))


static func _prefix(widths: Array) -> Array:
	var out := [0.0]
	for raw in widths:
		out.append(float(out[out.size() - 1]) + float(raw))
	return out


static func _base_bg(palette: Dictionary) -> Color:
	if bool(palette.get("themed", false)):
		return palette.get("wash", UiChrome.C_BG)
	return UiChrome.C_BG


static func _badge(parent: Control, action: Dictionary, reserve: float = 0.0) -> void:
	var text := str(action.get("text", ""))
	if text == "":
		return
	var enabled := bool(action.get("enabled", false))
	var accent := WikiRowPaint.accent(action, WikiRowPaint.fill())
	var ink: Color = accent if enabled else UiTheme.color(&"dim")
	var pad := 6.0
	var font := UiTheme.bold()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x + pad * 2.0
	var h: float = minf(parent.size.y - 10.0, 26.0)
	var trailing: float = reserve if reserve > 0.0 else 8.0
	var box := Rect2(parent.size.x - trailing - w, (parent.size.y - h) * 0.5, w, h)
	if enabled:
		WikiText.panel(parent, "ActionBg", Color(accent.r, accent.g, accent.b, 0.16),
			box.position, box.size, 6, Color(accent.r, accent.g, accent.b, 0.5), 1)
	WikiRowPaint.text(parent, "Action", 10, true, ink, text,
		Vector2(box.position.x + pad, box.position.y + h * 0.5 + 4.0), w)


static func _grid(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var groups: Array = row.get("groups", [])
	var cols: int = maxi(int(row.get("cols", 3)), 1)
	var row_h: float = float(row.get("row_h", WikiBody.GRID_ROW))
	var gutter := ResponsiveGrid.GUTTER
	var cell_w: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	var title_ink: Color = palette.get("ink", WikiChrome.GOLD) \
		if bool(palette.get("themed", false)) else WikiChrome.GOLD
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var x: float = ResponsiveGrid.cell_x(i, cols, cell_w, gutter, 0.0)
		var right: float = x + cell_w
		WikiRowPaint.text(parent, "Group%d" % i, 9, true, title_ink,
			str(group.get("title", "")), Vector2(x, 14.0), cell_w - 10.0)
		WikiText.segment(parent, "Rule%d" % i, Color(1, 1, 1, 0.08),
			Vector2(x, 18.0), Vector2(right, 18.0), 1.0)
		var cells: Array = group.get("cells", [])
		for j in range(cells.size()):
			var cell: Array = cells[j]
			var y: float = WikiBody.GRID_HEAD + row_h * float(j) + 1.0
			WikiRowPaint.text(parent, "GKey%d_%d" % [i, j], 10, true,
				Color(0.62, 0.72, 0.78), str(cell[0]), Vector2(x, y + row_h * 0.66),
				cell_w - 14.0)
			WikiRowPaint.text_right(parent, "GVal%d_%d" % [i, j], 12, true,
				UiTheme.color(&"text"), str(cell[1]), right, y + row_h * 0.66)


static func _baseline(height: float) -> float:
	if height > 30.0:
		return height * 0.5 + 4.0
	return 16.0
