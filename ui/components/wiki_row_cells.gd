class_name WikiRowCells
extends RefCounted


static func paint(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary) -> void:
	if bool(row.get("abs", false)):
		_abs(parent, row, hovered, followed, palette)
		return
	_flat(parent, row, hovered, followed)


static func _flat(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary) -> void:
	_row_fill(parent, row, hovered, "", parent.size.x)
	var widths: Array = row["widths"]
	var cells: Array = row["cells"]
	var text_cols: Array = row.get("text_cols", [1])
	var mark := _followed_mark(row, followed)
	var inner: float = WikiTableLayout.inner_width(row, Rect2(Vector2.ZERO, parent.size))
	var x := WikiTableLayout.ROW_LEAD
	var baseline := _baseline(parent.size.y)
	for i in range(cells.size()):
		var cw: float = inner * float(widths[i])
		var ink: Color = UiTheme.color(&"gold") if i == mark else UiTheme.color(&"text")
		var right: bool = not text_cols.has(i) and i != 0
		if right:
			WikiRowPaint.text_right(parent, "Cell%d" % i, &"body", i == cells.size() - 1,
				ink, str(cells[i]), x + cw - 8.0, baseline)
		else:
			var lead := _club_flag(parent, row, x) if i == mark else 0.0
			var bold_cell: bool = i == 1 and cells.size() >= 4
			var font: Font = UiTheme.bold() if bold_cell else UiTheme.medium()
			var shown := WikiText.fit(font, str(cells[i]), &"body", cw - 8.0 - lead)
			WikiRowPaint.text(parent, "Cell%d" % i, &"body", bold_cell, ink, shown,
				Vector2(x + lead, baseline), cw - 8.0 - lead)
		x += cw
	_tail(parent, row, baseline)


static func _abs(parent: Control, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary) -> void:
	_row_fill(parent, row, hovered, "", parent.size.x)
	var widths: Array = row["widths"]
	var cells: Array = row["cells"]
	var text_cols: Array = row.get("text_cols", [1])
	var prefix := WikiTableLayout.column_prefix(widths)
	var pinned := mini(int(row.get("pinned", 0)), cells.size())
	var sx := float(row.get("scroll_x", 0.0))
	var pin_w := float(prefix[pinned]) if pinned < prefix.size() else 0.0
	var mark := _followed_mark(row, followed)
	var baseline := _baseline(parent.size.y)
	var limit: float = maxf(parent.size.x - WikiTableLayout.open_space(row), 0.0)
	var flags_used := 0
	if sx <= 0.0:
		for i in range(cells.size()):
			flags_used = _abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
				baseline, text_cols, mark, flags_used, limit)
	else:
		for i in range(pinned, cells.size()):
			var x := float(prefix[i]) - sx
			if x + float(widths[i]) <= pin_w or x >= limit:
				continue
			flags_used = _abs_cell(parent, row, i, x, float(widths[i]), baseline,
				text_cols, mark, flags_used, limit)
		if pinned > 0:
			WikiText.block(parent, "PinBg", WikiRowPaint.base_bg(palette), Vector2.ZERO,
				Vector2(pin_w, parent.size.y))
			_row_fill(parent, row, hovered, "Pin", pin_w)
			WikiText.block(parent, "PinRule", Color(1, 1, 1, 0.12), Vector2(pin_w, 0.0),
				Vector2(1.0, parent.size.y))
			for i in range(pinned):
				flags_used = _abs_cell(parent, row, i, float(prefix[i]), float(widths[i]),
					baseline, text_cols, mark, flags_used)
	_tail(parent, row, baseline)


static func _abs_cell(parent: Control, row: Dictionary, i: int, x: float, cw: float,
		baseline: float, text_cols: Array, mark: int, flags_used: int,
		limit: float = INF) -> int:
	if x >= limit:
		return flags_used
	var cells: Array = row["cells"]
	var ink: Color = UiTheme.color(&"gold") if i == mark else UiTheme.color(&"text")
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
		WikiRowPaint.text_right(parent, "Cell%d" % i, &"body", false, ink, str(cells[i]),
			x + cw - 8.0, baseline)
	else:
		var bold: bool = i == 1 and cells.size() >= 4
		var font: Font = UiTheme.bold() if bold else UiTheme.medium()
		var room: float = minf(cw - 10.0 - lead, limit - (x + 6.0 + lead))
		if room > 1.0:
			var shown := WikiText.fit(font, str(cells[i]), &"body", room)
			WikiRowPaint.text(parent, "Cell%d" % i, &"body", bold, ink, shown,
				Vector2(x + 6.0 + lead, baseline), room)
	return flags_used


static func _row_fill(parent: Control, row: Dictionary, hovered: bool, suffix: String,
		span: float) -> void:
	if hovered:
		WikiText.block(parent, "Hover" + suffix, WikiRowPaint.chip(0.75), Vector2.ZERO,
			Vector2(span, parent.size.y))
	elif int(row.get("index", 0)) % 2 == 1:
		WikiText.block(parent, "Stripe" + suffix, Color(1, 1, 1, 0.022), Vector2.ZERO,
			Vector2(span, parent.size.y))
	var accent := str(row.get("accent", ""))
	if accent != "":
		WikiText.block(parent, "Accent" + suffix, Color(accent), Vector2(0.0, 3.0),
			Vector2(2.0, parent.size.y - 6.0))


static func _tail(parent: Control, row: Dictionary, baseline: float) -> void:
	var action: Dictionary = row.get("action", {})
	if not action.is_empty():
		_badge(parent, action, WikiTableLayout.open_space(row))
	_chevron(parent, row, baseline)
	WikiText.block(parent, "Rule", Color(1, 1, 1, 0.05),
		Vector2(0.0, parent.size.y), Vector2(parent.size.x, 1.0))


static func _followed_mark(row: Dictionary, followed: Dictionary) -> int:
	var mark := int(row.get("club_cell", -1))
	if mark < 0:
		return -1
	var target: Dictionary = row.get("target", {})
	return mark if followed.has(str(target.get("id", ""))) else -1


static func _club_flag(parent: Control, row: Dictionary, x: float) -> float:
	var target: Dictionary = row.get("target", {})
	if str(target.get("page", "")) != WikiModel.TEAM:
		return 0.0
	return EntityLabel.flag_at(parent, 0, Vector2(x, parent.size.y * 0.5 - 6.0), 12.0,
		EntityLabel.club_flag(str(target.get("id", ""))))


static func _chevron(parent: Control, row: Dictionary, baseline: float) -> void:
	if not bool(row.get("open_pad", false)):
		return
	if (row.get("target", {}) as Dictionary).is_empty():
		return
	WikiRowPaint.text_right(parent, "Open", &"label", true, UiTheme.color(&"dim"),
		ChromeRhythm.PLAY, parent.size.x - 6.0, baseline)


static func _badge(parent: Control, action: Dictionary, reserve: float = 0.0) -> void:
	var text := str(action.get("text", ""))
	if text == "":
		return
	var enabled := bool(action.get("enabled", false))
	var accent := WikiRowPaint.accent(action, WikiRowPaint.fill())
	var ink: Color = accent if enabled else UiTheme.color(&"dim")
	var pad := 6.0
	var font := UiTheme.bold()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0,
		UiTypography.size(&"label")).x + pad * 2.0
	var h: float = minf(parent.size.y - 10.0, 26.0)
	var trailing: float = reserve if reserve > 0.0 else 8.0
	var box := Rect2(parent.size.x - trailing - w, (parent.size.y - h) * 0.5, w, h)
	if enabled:
		WikiText.panel(parent, "ActionBg", Color(accent.r, accent.g, accent.b, 0.16),
			box.position, box.size, 6, Color(accent.r, accent.g, accent.b, 0.5), 1)
	WikiRowPaint.text(parent, "Action", &"label", true, ink, text,
		Vector2(box.position.x + pad, box.position.y + h * 0.5 + 4.0), w)


static func _baseline(height: float) -> float:
	var box: float = ChromeRhythm.box_h(UiTheme.medium(), &"body")
	var asc: float = ChromeRhythm.ascent(UiTheme.medium(), &"body")
	return maxf(0.0, (height - box) * 0.5) + asc
