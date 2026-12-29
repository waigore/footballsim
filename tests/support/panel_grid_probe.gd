class_name TestPanelGrid
extends RefCounted


const MARGIN := 24.0
const GUTTER := 12.0
const MIN_COL_W := 460.0
const MAX_COLS := 3


static func sync(density: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density)


static func columns(width: float, max_cols: int = MAX_COLS) -> int:
	return ResponsiveGrid.columns(width, MIN_COL_W, max_cols, GUTTER)


static func layout(vp: Vector2, max_cols: int = MAX_COLS) -> Dictionary:
	return ResponsiveGrid.layout(vp, MIN_COL_W, max_cols, GUTTER)


static func cell_x(index: int, cols: int, cell_w: float) -> float:
	return ResponsiveGrid.cell_x(index, cols, cell_w, GUTTER)
