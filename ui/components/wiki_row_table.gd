class_name WikiRowTable
extends RefCounted


static func paint(parent: Control, kind: String, row: Dictionary, hovered: bool,
		followed: Dictionary, palette: Dictionary = {}) -> void:
	var pal := palette if not palette.is_empty() else WikiClubPalette.neutral()
	match kind:
		"thead":
			WikiRowHead.paint(parent, row, pal)
		"trow":
			WikiRowCells.paint(parent, row, hovered, followed, pal)
		"gridrow":
			WikiRowGrid.paint(parent, row, pal)
		"hscroll":
			WikiRowScroll.paint(parent, row)
