class_name TestUiGridProbe
extends RefCounted


const MARGIN := ResponsiveGrid.MARGIN
const GUTTER := ResponsiveGrid.GUTTER
const MAX_COLS := ResponsiveGrid.MAX_COLS
const MIN_COL_W := ResponsiveGrid.MIN_COL_W
const TAP_H := UiTokens.TAP_H


static func sync(density: float) -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, density)


static func usable_width(vp: Vector2) -> float:
	return ResponsiveGrid.usable_width(vp)


static func columns(usable_w: float, min_col_w: float = MIN_COL_W,
		max_cols: int = MAX_COLS, gutter: float = GUTTER) -> int:
	return ResponsiveGrid.columns(usable_w, min_col_w, max_cols, gutter)


static func cell_width(usable_w: float, cols: int, gutter: float = GUTTER) -> float:
	return ResponsiveGrid.cell_width(usable_w, cols, gutter)


static func cell_x(index: int, cols: int, cell_w: float, gutter: float = GUTTER,
		x0: float = MARGIN) -> float:
	return ResponsiveGrid.cell_x(index, cols, cell_w, gutter, x0)


static func layout(vp: Vector2, min_col_w: float = MIN_COL_W, max_cols: int = MAX_COLS,
		gutter: float = GUTTER) -> Dictionary:
	return ResponsiveGrid.layout(vp, min_col_w, max_cols, gutter)
