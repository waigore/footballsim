class_name WikiRowTable
extends RefCounted


static func open_space(row: Dictionary) -> float:
	return ChromeRhythm.OPEN_PAD if bool(row.get("open_pad", false)) else 0.0


static func inner_width(row: Dictionary, width: float) -> float:
	return maxf(width - ChromeRhythm.ROW_LEAD - open_space(row), 0.0)


static func cell_width(row: Dictionary, rect: Rect2, index: int) -> float:
	var widths: Array = row.get("widths", [])
	if index < 0 or index >= widths.size():
		return 0.0
	return inner_width(row, rect.size.x) * float(widths[index])


static func cell_left(row: Dictionary, rect: Rect2, index: int) -> float:
	var widths: Array = row.get("widths", [])
	var x := rect.position.x + ChromeRhythm.ROW_LEAD
	for i in range(mini(index, widths.size())):
		x += inner_width(row, rect.size.x) * float(widths[i])
	return x


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"thead":
			_head(parent, row, pal)
		"trow":
			_row(parent, row, hovered, followed)
		"gridrow":
			_grid(parent, row, pal)


static func _head(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var cols: Array = row["cols"]
	var widths: Array = row["widths"]
	var text_cols: Array = row["text_cols"]
	var x := 0.0
	var base_w: float = maxf(parent.size.x - open_space(row), 0.0)
	var themed := bool(palette.get("themed", false))
	var ink: Color = palette.get("ink", Color(0.62, 0.72, 0.78)) if themed \
		else Color(0.62, 0.72, 0.78)
	var rule: Color = Color(palette.get("bar", UiTokens.C_GOLD), 0.30) if themed \
		else Color(1, 1, 1, 0.10)
	for i in range(cols.size()):
		var cw: float = base_w * float(widths[i])
		if text_cols.has(i) or i == 0:
			WikiRowPaint.text(parent, "Col%d" % i, 10, true, ink, str(cols[i]),
				Vector2(x, 15.0), cw - 2.0)
		else:
			WikiRowPaint.text_right(parent, "Col%d" % i, 10, true, ink, str(cols[i]),
				x + cw - 8.0, 15.0)
		x += cw
	WikiText.block(parent, "Rule", rule, Vector2(0.0, parent.size.y),
		Vector2(parent.size.x, 1.0))


static func _row(parent: Control, row: Dictionary, hovered: bool, followed: Dictionary) -> void:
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
	var inner := inner_width(row, parent.size.x)
	var x := ChromeRhythm.ROW_LEAD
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
		_badge(parent, action, open_space(row))
	if bool(row.get("open_pad", false)) \
			and not (row.get("target", {}) as Dictionary).is_empty():
		WikiRowPaint.text_right(parent, "Open", 12, true, UiTheme.color(&"dim"),
			ChromeRhythm.PLAY, parent.size.x - 6.0, baseline)
	WikiText.block(parent, "Rule", Color(1, 1, 1, 0.05),
		Vector2(0.0, parent.size.y), Vector2(parent.size.x, 1.0))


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
	var cell_w: float = parent.size.x / float(cols)
	var title_ink: Color = palette.get("ink", WikiChrome.GOLD) \
		if bool(palette.get("themed", false)) else WikiChrome.GOLD
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var x: float = cell_w * float(i)
		var right: float = x + cell_w - 10.0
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
