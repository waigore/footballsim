class_name ResponsiveGrid
extends RefCounted


const MARGIN := 24.0
const GUTTER := 12.0
const MAX_COLS := 3
const MIN_COL_W := 460.0


static func usable_width(vp: Vector2) -> float:
	return maxf(vp.x - 48.0, 1.0)


static func columns(usable_w: float, min_col_w: float = MIN_COL_W,
		max_cols: int = MAX_COLS, gutter: float = GUTTER) -> int:
	return clampi(int(floor((usable_w + gutter) / (min_col_w + gutter))), 1, maxi(max_cols, 1))


static func cell_width(usable_w: float, cols: int, gutter: float = GUTTER) -> float:
	return maxf((usable_w - gutter * float(maxi(cols - 1, 0))) / float(maxi(cols, 1)), 1.0)


static func cell_x(index: int, cols: int, cell_w: float, gutter: float = GUTTER,
		x0: float = MARGIN) -> float:
	return x0 + float(index % maxi(cols, 1)) * (cell_w + gutter)


static func layout(vp: Vector2, min_col_w: float = MIN_COL_W, max_cols: int = MAX_COLS,
		gutter: float = GUTTER) -> Dictionary:
	var usable := usable_width(vp)
	var cols := columns(usable, min_col_w, max_cols, gutter)
	var cell_w := cell_width(usable, cols, gutter)
	var xs: Array = []
	for i in range(cols):
		xs.append(cell_x(i, cols, cell_w, gutter))
	return {"usable_w": usable, "cols": cols, "cell_w": cell_w, "gutter": gutter,
		"x0": MARGIN, "xs": xs}
