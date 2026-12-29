class_name WikiRowGrid
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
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
		_card(parent, i, group, x, cell_w, row_h, title_ink)


static func _card(parent: Control, index: int, group: Dictionary, x: float, cell_w: float,
		row_h: float, title_ink: Color) -> void:
	var pad := WikiBodyLayout.GRID_CARD_PAD
	WikiText.panel(parent, "Card%d" % index, Color(1, 1, 1, 0.02),
		Vector2(x, 0.0), Vector2(cell_w, parent.size.y), 6, Color(1, 1, 1, 0.07), 1)
	WikiRowPaint.text(parent, "Group%d" % index, 10, true, title_ink,
		str(group.get("title", "")),
		Vector2(x + pad, WikiBodyLayout.GRID_CARD_TOP + 14.0), cell_w - pad * 2.0)
	var rule_y := WikiBodyLayout.GRID_CARD_TOP + WikiBodyLayout.GRID_HEAD
	WikiText.segment(parent, "Rule%d" % index, Color(1, 1, 1, 0.10),
		Vector2(x + pad, rule_y), Vector2(x + cell_w - pad, rule_y), 1.0)
	var top := rule_y + 1.0 + WikiBodyLayout.GRID_CARD_HEAD_GAP
	var cells: Array = group.get("cells", [])
	for j in range(cells.size()):
		var cell: Array = cells[j]
		var y := top + row_h * float(j)
		if j % 2 == 1:
			WikiText.block(parent, "Stripe%d_%d" % [index, j], Color(1, 1, 1, 0.022),
				Vector2(x + 1.0, y), Vector2(maxf(cell_w - 2.0, 1.0), row_h))
		_cell(parent, index, j, cell, x, cell_w, y + row_h * 0.66)


static func _cell(parent: Control, group_index: int, row_index: int, cell: Array,
		x: float, cell_w: float, baseline: float) -> void:
	var pad := WikiBodyLayout.GRID_CARD_PAD
	var meta: Dictionary = {}
	if cell.size() > 3 and cell[3] is Dictionary:
		meta = cell[3]
	var inner_right := x + cell_w - pad
	if meta.is_empty():
		WikiRowPaint.text(parent, "GKey%d_%d" % [group_index, row_index], 10, true,
			Color(0.62, 0.72, 0.78), str(cell[0]), Vector2(x + pad, baseline),
			cell_w - pad * 2.0)
		WikiRowPaint.text_right(parent, "GVal%d_%d" % [group_index, row_index], 12, true,
			UiTheme.color(&"text"), str(cell[1]), inner_right, baseline)
		return
	var items := WikiRowValues.items(meta, 13)
	WikiRowValues.measure(items)
	var block_w := WikiRowValues.block_width(items)
	var room: float = maxf(inner_right - block_w - 8.0 - (x + pad), 0.0)
	var metric := str(meta.get("metric", ""))
	var full := str(cell[2]).to_upper() if cell.size() > 2 and str(cell[2]) != "" else ""
	if full == "" and metric != "":
		full = AttrDefs.title(metric).to_upper()
	var short := AttrDefs.short(metric) if metric != "" else str(cell[0])
	var label := full if full != "" and WikiText.width(UiTheme.bold(), full, 10) <= room \
		else short
	var shown := WikiText.fit(UiTheme.bold(), label, 10, room)
	WikiRowPaint.text(parent, "GKey%d_%d" % [group_index, row_index], 10, true,
		UiTheme.color(&"soft"), shown, Vector2(x + pad, baseline), maxf(room, 1.0))
	WikiRowValues.paint(parent, items, "G", "%d_%d" % [group_index, row_index],
		inner_right, baseline)
