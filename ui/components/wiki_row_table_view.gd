class_name WikiRowTableView
extends RefCounted


static func paint_head(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var cols: Array = data["cols"]
	var widths: Array = data["widths"]
	var text_cols: Array = data["text_cols"]
	var x := 0.0
	var ink := Color(0.62, 0.72, 0.78)
	for i in range(cols.size()):
		var cw: float = canvas.size.x * float(widths[i])
		if text_cols.has(i) or i == 0:
			canvas.text("Col%d" % i, 10, true, ink, str(cols[i]), Vector2(x, 15.0),
				cw - 2.0)
		else:
			canvas.text_right("Col%d" % i, 10, true, ink, str(cols[i]), x + cw - 8.0,
				15.0)
		x += cw
	canvas.block("Rule", Color(1, 1, 1, 0.10), Vector2(0.0, canvas.size.y),
		Vector2(canvas.size.x, 1.0))


static func paint_row(canvas: WikiRowCanvas, data: Dictionary, hovered: bool) -> void:
	if hovered:
		canvas.block("Hover", WikiRowCanvas.chip_bg(0.75), Vector2.ZERO, canvas.size)
	elif int(data.get("index", 0)) % 2 == 1:
		canvas.block("Stripe", Color(1, 1, 1, 0.022), Vector2.ZERO, canvas.size)
	var accent := str(data.get("accent", ""))
	if accent != "":
		canvas.block("Accent", Color(accent), Vector2(0.0, 3.0),
			Vector2(2.0, canvas.size.y - 6.0))
	var widths: Array = data["widths"]
	var cells: Array = data["cells"]
	var text_cols: Array = data.get("text_cols", [1])
	var mark := int(data.get("club_cell", -1))
	var marked := mark >= 0 and canvas.followed.has(
		str((data.get("target", {}) as Dictionary).get("id", "")))
	var x := 6.0
	var baseline := _baseline(canvas)
	for i in range(cells.size()):
		var cw: float = (canvas.size.x - 6.0) * float(widths[i])
		var ink: Color = UiTheme.color(&"gold") if marked and i == mark \
			else UiTheme.color(&"text")
		var right: bool = not text_cols.has(i) and i != 0
		if right:
			canvas.text_right("Cell%d" % i, 11, i == cells.size() - 1, ink,
				str(cells[i]), x + cw - 8.0, baseline)
		else:
			var lead := 0.0
			if i == mark:
				var target: Dictionary = data.get("target", {})
				if str(target.get("page", "")) == WikiModel.TEAM:
					lead = EntityLabel.flag_at(canvas.root, 0,
						Vector2(x, canvas.size.y * 0.5 - 6.0), 12.0,
						EntityLabel.club_flag(str(target.get("id", ""))))
			var bold_cell: bool = i == 1 and cells.size() >= 4
			var font: Font = UiTheme.bold() if bold_cell else UiTheme.medium()
			var shown := WikiText.fit(font, str(cells[i]), 11, cw - 8.0 - lead)
			canvas.text("Cell%d" % i, 11, bold_cell, ink, shown,
				Vector2(x + lead, baseline), cw - 8.0 - lead)
		x += cw
	var action: Dictionary = data.get("action", {})
	if not action.is_empty():
		_action_badge(canvas, action)
	canvas.block("Rule", Color(1, 1, 1, 0.05), Vector2(0.0, canvas.size.y),
		Vector2(canvas.size.x, 1.0))


static func paint_grid(canvas: WikiRowCanvas, data: Dictionary) -> void:
	var groups: Array = data.get("groups", [])
	var cols: int = maxi(int(data.get("cols", 3)), 1)
	var row_h: float = float(data.get("row_h", WikiBody.GRID_ROW))
	var cell_w: float = canvas.size.x / float(cols)
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var x: float = cell_w * float(i)
		var right: float = x + cell_w - 10.0
		canvas.text("Group%d" % i, 9, true, WikiChrome.GOLD, str(group.get("title", "")),
			Vector2(x, 14.0), cell_w - 10.0)
		canvas.segment("Rule%d" % i, Color(1, 1, 1, 0.08), Vector2(x, 18.0),
			Vector2(right, 18.0), 1.0)
		var cells: Array = group.get("cells", [])
		for j in range(cells.size()):
			var cell: Array = cells[j]
			var y: float = WikiBody.GRID_HEAD + row_h * float(j) + 1.0
			canvas.text("GKey%d_%d" % [i, j], 10, true, Color(0.62, 0.72, 0.78),
				str(cell[0]), Vector2(x, y + row_h * 0.66), cell_w - 14.0)
			canvas.text_right("GVal%d_%d" % [i, j], 12, true, UiTheme.color(&"text"),
				str(cell[1]), right, y + row_h * 0.66)


static func _action_badge(canvas: WikiRowCanvas, action: Dictionary) -> void:
	var text := str(action.get("text", ""))
	if text == "":
		return
	var enabled := bool(action.get("enabled", false))
	var accent := Color(str(action.get("accent", ""))) if str(action.get("accent", "")) != "" \
		else WikiRowCanvas.spark_fill()
	var ink: Color = accent if enabled else UiTheme.color(&"dim")
	var pad := 6.0
	var font := UiTheme.bold()
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, 10).x + pad * 2.0
	var h: float = minf(canvas.size.y - 10.0, 26.0)
	var box := Rect2(canvas.size.x - w - 8.0, (canvas.size.y - h) * 0.5, w, h)
	if enabled:
		canvas.panel("ActionBg", Color(accent.r, accent.g, accent.b, 0.16), box.position,
			box.size, 6, Color(accent.r, accent.g, accent.b, 0.5), 1)
	canvas.text("Action", 10, true, ink, text, Vector2(box.position.x + pad,
		box.position.y + h * 0.5 + 4.0), w)


static func _baseline(canvas: WikiRowCanvas) -> float:
	if canvas.size.y > 30.0:
		return canvas.size.y * 0.5 + 4.0
	return 16.0
