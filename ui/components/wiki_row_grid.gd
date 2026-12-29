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
				WikiRowPaint.muted(), str(cell[0]), Vector2(x, y + row_h * 0.66),
				cell_w - 14.0)
			WikiRowPaint.text_right(parent, "GVal%d_%d" % [i, j], 12, true,
				UiTheme.color(&"text"), str(cell[1]), right, y + row_h * 0.66)
