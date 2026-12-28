extends GdToolsTest


const MIN_COL := 460.0
const GUTTER := 12.0

const TABLE := [
	[Vector2(1600, 900), 1552.0, 3, 509.3333],
	[Vector2(1649, 900), 1601.0, 3, 525.6667],
	[Vector2(1280, 720), 1232.0, 2, 610.0],
	[Vector2(1024, 600), 976.0, 2, 482.0],
	[Vector2(913, 411), 865.0, 1, 865.0],
	[Vector2(640, 360), 592.0, 1, 592.0],
	[Vector2(411, 914), 363.0, 1, 363.0],
	[Vector2(1920, 1080), 1872.0, 3, 616.0],
]


func test_usable_width_keeps_the_twenty_four_unit_margins() -> void:
	assert_eq(ResponsiveGrid.MARGIN, 24.0, "the outer margin moved")
	assert_eq(ResponsiveGrid.usable_width(Vector2(1600, 900)), 1552.0,
		"the usable width lost its two margins")
	assert_eq(ResponsiveGrid.usable_width(Vector2(411, 914)), 363.0,
		"the phone usable width lost its margins")
	assert_eq(ResponsiveGrid.usable_width(Vector2(40, 900)), 1.0,
		"a tiny viewport collapsed to a zero width")


func test_the_columns_and_cell_widths_follow_the_formula() -> void:
	for row in TABLE:
		var vp: Vector2 = row[0]
		var usable: float = row[1]
		var cols: int = row[2]
		var cell_w: float = row[3]
		var grid := ResponsiveGrid.layout(vp)
		assert_almost_eq(float(grid["usable_w"]), usable, 0.01,
			"usable width drifted at %s" % vp)
		assert_eq(int(grid["cols"]), cols, "column count drifted at %s" % vp)
		assert_almost_eq(float(grid["cell_w"]), cell_w, 0.01,
			"cell width drifted at %s" % vp)
		assert_eq(ResponsiveGrid.columns(usable), cols, "columns() disagreed at %s" % vp)
		assert_almost_eq(ResponsiveGrid.cell_width(usable, cols), cell_w, 0.01,
			"cell_width() disagreed at %s" % vp)
		var xs: Array = grid["xs"]
		assert_eq(xs.size(), cols, "the layout lost a column edge at %s" % vp)
		for i in range(cols):
			assert_almost_eq(float(xs[i]), ResponsiveGrid.MARGIN + float(i) * (cell_w + GUTTER),
				0.01, "a column edge drifted at %s" % vp)
		var left: float = ResponsiveGrid.MARGIN
		var right: float = left + float(cols) * cell_w + GUTTER * float(cols - 1)
		assert_almost_eq(right, vp.x - ResponsiveGrid.MARGIN, 0.01,
			"the grid did not fill the usable width at %s" % vp)


func test_columns_clamp_to_one_and_the_maximum() -> void:
	assert_eq(ResponsiveGrid.columns(1.0), 1, "a tiny width broke the floor")
	assert_eq(ResponsiveGrid.columns(1552.0, MIN_COL, 2), 2,
		"a two-pane cap did not clamp three fitting columns")
	assert_eq(ResponsiveGrid.columns(1232.0, MIN_COL, 2), 2,
		"a two-pane cap broke two columns")
	assert_eq(ResponsiveGrid.columns(865.0, MIN_COL, 2), 1,
		"a two-pane cap grew a column on a phone")
	assert_eq(ResponsiveGrid.columns(1552.0, 300.0, 3), 3,
		"the Main Menu minimum lost its third column")
	assert_eq(ResponsiveGrid.columns(865.0, 300.0, 3), 2,
		"the Main Menu minimum lost its phone-landscape pair")
	assert_eq(ResponsiveGrid.columns(1552.0, MIN_COL, 0), 1,
		"a zero max clamped to nothing")


func test_cell_width_and_x_clamp_their_bounds() -> void:
	assert_eq(ResponsiveGrid.cell_width(0.0, 1), 1.0, "a zero usable width collapsed to zero")
	assert_eq(ResponsiveGrid.cell_width(100.0, 0), 100.0,
		"a zero column count lost its single cell")
	assert_eq(ResponsiveGrid.cell_x(3, 3, 100.0), 24.0,
		"the fourth cell did not wrap to column zero")
	assert_eq(ResponsiveGrid.cell_x(1, 2, 100.0, 12.0, 24.0), 136.0,
		"a second cell lost its gutter")
	assert_eq(ResponsiveGrid.cell_x(2, 0, 100.0), 24.0,
		"a zero column count wrapped wrong")
	assert_eq(ResponsiveGrid.layout(Vector2(1600, 900))["x0"], 24.0,
		"the layout lost its left margin")
