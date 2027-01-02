class_name WikiRowGrid
extends RefCounted


static func paint(parent: Control, row: Dictionary, palette: Dictionary) -> void:
	var groups: Array = row.get("groups", [])
	var cols: int = maxi(int(row.get("cols", 3)), 1)
	var row_h: float = float(row.get("row_h", WikiBodyLayout.GRID_ROW))
	var gutter := ResponsiveGrid.GUTTER
	var cell_w: float = ResponsiveGrid.cell_width(parent.size.x, cols, gutter)
	var title_ink: Color = palette.get("ink", WikiChrome.GOLD) \
		if bool(palette.get("themed", false)) else WikiChrome.GOLD
	var card_w: float = cell_w
	var card_h: float = parent.size.y
	var header_base: float = WikiBodyLayout.GRID_CARD_PAD + 14.0
	var rule_y: float = WikiBodyLayout.GRID_CARD_PAD + WikiBodyLayout.GRID_HEAD
	var rows_top: float = WikiBodyLayout.GRID_CARD_PAD + WikiBodyLayout.GRID_HEAD \
		+ WikiBodyLayout.GRID_CARD_RULE + WikiBodyLayout.GRID_CARD_GAP
	for i in range(groups.size()):
		var group: Dictionary = groups[i]
		var x: float = ResponsiveGrid.cell_x(i, cols, cell_w, gutter, 0.0)
		var inner_x: float = x + 12.0
		var inner_w: float = maxf(card_w - 24.0, 1.0)
		var right: float = inner_x + inner_w
		WikiText.panel(parent, "Card%d" % i, Color(1, 1, 1, 0.02), Vector2(x, 0.0),
			Vector2(card_w, card_h), 6, Color(1, 1, 1, 0.07), 1)
		WikiRowPaint.text(parent, "Group%d" % i, &"caption", true, title_ink,
			str(group.get("title", "")), Vector2(inner_x, header_base), inner_w)
		WikiText.segment(parent, "Rule%d" % i, Color(1, 1, 1, 0.10),
			Vector2(inner_x, rule_y), Vector2(right, rule_y), 1.0)
		var cells: Array = group.get("cells", [])
		for j in range(cells.size()):
			var cell: Array = cells[j]
			var y: float = rows_top + row_h * float(j)
			var baseline: float = y + row_h * 0.66
			if j % 2 == 1:
				WikiText.block(parent, "Stripe%d_%d" % [i, j], Color(1, 1, 1, 0.022),
					Vector2(x + 1.0, y), Vector2(maxf(card_w - 2.0, 1.0), row_h))
			var meta: Dictionary = cell[3] if cell.size() > 3 and cell[3] is Dictionary else {}
			var items := WikiRowPaint.value_items(meta, str(cell[1]), &"body")
			var right_w := WikiRowPaint.items_width(items)
			var label_room: float = maxf(inner_w - right_w - 8.0, 1.0)
			var full_title := str(cell[2]).to_upper() if cell.size() > 2 else ""
			var chosen := str(cell[0])
			if full_title != "" \
					and WikiText.width(UiTheme.bold(), full_title, &"caption") <= label_room:
				chosen = full_title
			chosen = WikiText.fit(UiTheme.bold(), chosen, &"caption", label_room)
			WikiRowPaint.text(parent, "GKey%d_%d" % [i, j], &"caption", true,
				UiTheme.color(&"soft"), chosen, Vector2(inner_x, baseline), label_room)
			WikiRowPaint.draw_items(parent, items, right, baseline, "G",
				"%d_%d" % [i, j])
