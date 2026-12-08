extends GdToolsTest


func _table(rows: int = 20) -> Array:
	var out: Array = []
	for i in range(rows):
		out.append({
			"position": i + 1, "club_id": "C%d" % i, "club_abbr": "C%d" % i,
			"club_name": "Club %d" % i, "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0,
			"home_played": 0, "home_won": 0, "home_drawn": 0, "home_lost": 0,
			"home_gf": 0, "home_ga": 0, "away_played": 0, "away_won": 0,
			"away_drawn": 0, "away_lost": 0, "away_gf": 0, "away_ga": 0,
		})
	return out


func test_the_full_table_shows_every_column_on_a_phone_landscape() -> void:
	for vp in [Vector2(913, 411), Vector2(873, 393)]:
		var view := LeagueTableView.new()
		view.mode = LeagueTableView.FULL
		var items: Array = view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults()})
		var rows := 0
		var heads := []
		var widest := 0.0
		for item in items:
			if str(item["kind"]) == "table_row":
				rows += 1
				widest = maxf(widest, (item["rect"] as Rect2).end.x)
			elif str(item["kind"]) == "head":
				heads.append(str(item["id"]))
		assert_eq(rows, 20, "the full table lost rows at %s" % vp)
		assert_eq(heads.size(), 22, "the full header lost a column at %s" % vp)
		assert_true(heads.has("tbl:sort:points"), "PTS is not sortable at %s" % vp)
		assert_true(heads.has("tbl:sort:home_gf"), "the home goals are not sortable at %s" % vp)
		assert_true(heads.has("tbl:sort:away_ga"), "the away goals against are missing at %s" % vp)
		assert_lte(widest, vp.x - 24.0, "the full table runs off a phone landscape sheet at %s" % vp)

func test_the_full_header_names_its_three_groups() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var captions: Array = []
	for item in view.layout(Vector2(913, 411), {"table": _table(), "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "caption":
			captions.append(str(item["label"]))
	assert_eq(captions, ["OVERALL", "HOME", "AWAY"], "the full header lost a group caption")

func test_the_table_defaults_to_compact_on_a_phone_and_full_on_desktop() -> void:
	var phone := LeagueTableView.new()
	var heads: Array = []
	for item in phone.layout(Vector2(913, 411), {"table": _table(), "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "head":
			heads.append(str(item["id"]))
	assert_eq(phone.mode, LeagueTableView.COMPACT, "a phone did not open the compact table")
	assert_eq(heads.size(), 10, "the compact header should be #, club and the whole overall record")
	for key in ["played", "won", "drawn", "lost", "gf", "ga", "gd", "points"]:
		assert_true(heads.has("tbl:sort:" + key),
			"compact does not offer a %s column to sort by (#102)" % key)
	var desktop := LeagueTableView.new()
	desktop.layout(Vector2(1600, 900), {"table": _table(), "rules": LeagueRules.defaults()})
	assert_eq(desktop.mode, LeagueTableView.FULL, "a desktop did not open the full table")


func test_the_compact_strip_sorts_by_the_overall_columns_it_shows() -> void:
	var rows: Array = _table()
	rows[0]["gf"] = 3
	rows[1]["gf"] = 30
	rows[2]["gf"] = 10
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	for key in ["won", "drawn", "lost", "gf", "ga"]:
		assert_true(view.press("tbl:sort:" + key, null), "compact did not take a %s sort" % key)
	view.order.key = "gf"
	view.order.dir = -1
	var goals: Array = []
	for item in view.layout(Vector2(913, 411), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			goals.append(int((item["row"] as Dictionary)["gf"]))
	assert_eq(goals[0], 30, "the compact strip did not sort by goals scored")


func test_the_caption_and_the_legend_name_every_band() -> void:
	assert_eq(LeagueTableChrome.caption({}, ""), "", "an empty sheet grew a caption")
	assert_eq(LeagueTableChrome.caption({"name": "S"}, ""), "S", "the season name left the caption")
	assert_eq(LeagueTableChrome.caption({}, "15 AUG"), "15 AUG", "the day left the caption")
	assert_eq(LeagueTableChrome.caption({"name": "S"}, "15 AUG"), "S · 15 AUG",
		"the caption lost its separator")
	assert_eq(LeagueTableChrome.BANDS.size(), LeagueTableChrome.SHORT_LABELS.size(),
		"a legend band has no label")
	assert_eq(LeagueTableChrome.BANDS.size(), LeagueTableChrome.WIDE_LABELS.size(),
		"the wide legend lost a label")
	assert_eq(str(LeagueTableChrome.BANDS[LeagueTableChrome.BANDS.size() - 1]), "relegation",
		"the legend no longer ends on the drop")
	for band in LeagueTableChrome.BANDS:
		assert_true(LeagueChrome.zone_color(band).a > 0.0, "legend band %s paints nothing" % band)


func test_the_legend_paints_the_barrage_below_the_promotion_playoff() -> void:
	var barrage := {"relegation_places": 2, "relegation_playoff_places": 1, "clubs": 18,
		"ucl_places": 4, "uel_places": 1, "uecl_places": 1}
	assert_eq(LeagueTableChrome.bands_for(barrage),
		["ucl", "uel", "uecl", "barrage", "relegation"], "the barrage band is missing")
	assert_eq(LeagueTableChrome.labels_for(["barrage"], true), ["BARR"],
		"the barrage phone label is wrong")
	assert_eq(LeagueTableChrome.labels_for(["barrage"], false), ["BARRAGE"],
		"the barrage wide label is wrong")
	assert_eq(LeagueRules.zone_label("barrage"), "BARR", "the barrage zone label is wrong")
	assert_true(LeagueChrome.zone_color("barrage").a > 0.0, "the barrage band paints nothing")
	assert_ne(LeagueChrome.zone_color("barrage"), LeagueChrome.zone_color("playoff"),
		"the barrage band wears the promotion play-off colour")


func test_the_sort_sentence_names_the_pointer() -> void:
	var desk := LeagueTableChrome.sentence(false)
	var phone := LeagueTableChrome.sentence(true)
	assert_true(desk.begins_with("CLICK"), "a desktop sheet tells a mouse user to tap: %s" % desk)
	assert_true(phone.begins_with("TAP"), "a touch sheet tells a finger to click: %s" % phone)
	assert_false(desk.contains("TAP"), "the desktop sentence still says TAP: %s" % desk)
	assert_eq(desk.replace("CLICK", "TAP"), phone, "the two readings say different sentences")


func test_the_legend_moves_up_on_a_phone_sheet() -> void:
	assert_true(LeagueTableChrome.narrow(Vector2(360, 780)), "a portrait phone is not narrow")
	assert_false(LeagueTableChrome.narrow(Vector2(1600, 900)), "a desktop sheet was called narrow")
	assert_lte(float(LeagueTableChrome.NARROW_VP), float(LeagueTableChrome.SENTENCE_VP),
		"the sort sentence outlives the bar it rides")
	for vp in [Vector2(360, 300), Vector2(300, 280)]:
		assert_gt(LeagueTableChrome.legend_rect(vp).position.y, 0.0,
			"a phone legend left the sheet at %s" % vp)
		assert_lte(LeagueTableChrome.legend_rect(vp).end.x, vp.x - 24.0 + 0.01,
			"a phone legend runs off the sheet at %s" % vp)
		assert_eq(LeagueTableChrome.sentence_rect(vp), Rect2(),
			"a phone sheet still promises the sort sentence at %s" % vp)
	for vp in [Vector2(760, 640), Vector2(1600, 900)]:
		var strip := LeagueTableChrome.legend_rect(vp)
		assert_lte(strip.end.y, vp.y - 0.01,
			"the wide legend left the window at %s" % vp)
		var sentence := LeagueTableChrome.sentence_rect(vp)
		assert_almost_eq(sentence.end.x, vp.x - 24.0, 0.01, "the sentence left the sheet at %s" % vp)
		assert_lte(sentence.end.y, vp.y - LeagueChrome.BAR_H + 0.01,
			"the sort sentence rides into the mode buttons at %s" % vp)
		assert_almost_eq(strip.position.y, sentence.position.y + 9.0, 2.0,
			"the wide legend does not share the sort line at %s" % vp)

	var bold: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var short_w := LeagueTableChrome.legend_width(bold, LeagueTableChrome.SHORT_LABELS, 8)
	var wide_w := LeagueTableChrome.legend_width(bold, LeagueTableChrome.WIDE_LABELS, 9)
	assert_gt(short_w, 0.0, "the legend measured nothing")
	assert_gt(wide_w, short_w, "the wide legend is not wider than the phone one")
	assert_lte(short_w, 360.0 - 24.0, "the legend cannot fit beside a phone title")


func test_a_mode_press_flips_the_reading_and_a_header_press_sorts() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	assert_true(view.press("tbl:mode:compact", null), "the compact door did nothing")
	assert_eq(view.mode, LeagueTableView.COMPACT, "the compact door did not take")
	assert_false(view.press("tbl:mode:compact", null), "the reading already on screen was taken again")
	assert_true(view.press("tbl:mode:full", null), "the full door did nothing")
	assert_eq(view.mode, LeagueTableView.FULL, "the full door did not take")
	assert_false(view.press("tbl:mode:sideways", null), "an unknown reading was taken")
	assert_true(view.press("tbl:sort:points", null), "a header press did nothing")
	assert_eq(view.order.key, "points", "the header press did not sort")
	assert_eq(view.order.dir, -1, "a numeric column should start on the high side")
	view.press("tbl:sort:points", null)
	assert_eq(view.order.dir, 1, "a second tap did not reverse")
	view.press("tbl:sort:club", null)
	assert_eq(view.order.dir, 1, "the club column should start A-Z")
	assert_false(view.press("tbl:sort:position", null), "the place column is not sortable")
	assert_false(view.press("nope", null), "an unknown door was taken")

func test_the_full_table_pans_sideways_on_a_portrait_phone() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var vp := Vector2(360.0, 780.0)
	var items: Array = view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults()})
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_hscroll(), 0.0, "the full table does not offer a sideways pan")
	body.pan_by(Vector2(1000.0, 0.0))
	assert_almost_eq(body.hscroll, body.max_hscroll(), 0.5, "the pan did not reach the last column")
	var last: Dictionary = {}
	for item in body.doors():
		if str(item["id"]) == "tbl:sort:away_ga":
			last = item
	assert_false(last.is_empty(), "the away goals column has no door")
	var rect: Rect2 = last["rect"]
	assert_lte(rect.end.x, vp.x + 0.5, "the last column is still off the window after the pan")
	body.pan_by(Vector2(-1.0e7, 0.0))
	assert_eq(body.hscroll, 0.0, "the pan ran past the first column")
	body.free()


func test_the_place_number_clears_the_zone_band_in_the_full_reading() -> void:
	var med: Font = load("res://fonts/BarlowCondensed-Medium.ttf")
	var digit_w: float = med.get_string_size("20", HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
	for vp in [Vector2(1600, 900), Vector2(3024, 1648), Vector2(913, 411),
			Vector2(873, 393), Vector2(360, 780)]:
		var view := LeagueTableView.new()
		view.mode = LeagueTableView.FULL
		var banded := 0
		for item in view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults()}):
			if str(item["kind"]) != "table_row":
				continue
			var rect: Rect2 = item["rect"]
			var places: Dictionary = item["places"]
			var band_w: float = LeagueTableView.ZONE_BAND_W


			assert_gte(float(places["pos_x"]), rect.position.x + band_w,
				"the place number lands on the zone band at %s" % vp)
			assert_lte(float(places["pos_x"]) + digit_w, float(places["club_x"]),
				"the place number runs into the club name at %s" % vp)
			if str(item["zone"]) != "":
				banded += 1
		assert_gte(banded, 6, "the zone bands left the full table at %s" % vp)


		var hash_cell := {}
		var club_cell := {}
		for item in view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults()}):
			if str(item["kind"]) != "head":
				continue
			if str(item["label"]) == "#":
				hash_cell = item
			elif str(item["label"]) == "CLUB":
				club_cell = item
		assert_false(hash_cell.is_empty(), "the full table lost its place caption at %s" % vp)
		assert_lte((hash_cell["rect"] as Rect2).end.x, (club_cell["rect"] as Rect2).position.x,
			"the place caption runs over the club caption at %s" % vp)


func test_sorting_orders_the_rows_but_keeps_the_official_place() -> void:
	var rows: Array = _table()
	rows[0]["points"] = 10
	rows[1]["points"] = 30
	rows[2]["points"] = 20
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	view.order.key = "points"
	view.order.dir = -1
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": rows, "rules": LeagueRules.defaults()})
	var points: Array = []
	var by_position := {}
	for item in items:
		if str(item["kind"]) == "table_row":
			var row: Dictionary = item["row"]
			points.append(int(row["points"]))
			by_position[int(row["position"])] = str(item["zone"])
	assert_eq(points[0], 30, "the high side did not come first")
	assert_eq(points[1], 20, "the rows are not sorted by points")
	assert_eq(points[2], 10, "the rows are not sorted by points")
	assert_eq(by_position[1], "ucl", "the champion's band left its place")
	assert_eq(by_position[20], "relegation", "the drop lost its band")
	view.order.dir = 1
	var ascending: Array = []
	for item in view.layout(Vector2(1600, 900), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			ascending.append(int((item["row"] as Dictionary)["points"]))
	assert_eq(ascending[0], 0, "the low side did not come first when reversed")


func test_a_hidden_sort_column_leaves_the_compact_strip_in_place() -> void:
	var rows: Array = _table()
	rows[0]["home_gf"] = 3
	rows[1]["home_gf"] = 30
	rows[2]["home_gf"] = 10
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	view.order.key = "home_gf"
	view.order.dir = -1
	var positions: Array = []
	for item in view.layout(Vector2(913, 411), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			positions.append(int((item["row"] as Dictionary)["position"]))
	assert_eq(positions[0], 1, "the compact strip sorted by a column it does not show")
	view.mode = LeagueTableView.FULL
	var by_home: Array = []
	for item in view.layout(Vector2(1600, 900), {"table": rows, "rules": LeagueRules.defaults()}):
		if str(item["kind"]) == "table_row":
			by_home.append(int((item["row"] as Dictionary)["home_gf"]))
	assert_eq(by_home[0], 30, "the full reading lost the sort it was given")

func test_attach_clears_a_reading_without_a_save() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	view.order.key = "points"
	view.order.dir = 1
	view.attach(null)
	assert_eq(view.mode, "", "a table with no save kept a reading")
	assert_eq(view.order.key, "", "a table with no save kept a sort")
	assert_eq(view.order.dir, -1, "a table with no save kept a direction")

	var order := LeagueTableSort.new()
	order.attach(null)
	order.press("points", null)
	var one: Array = [{"position": 1, "points": 3}]
	assert_eq(order.ordered(one, LeagueTableView.COMPACT_COLS), one,
		"a one-row table was sorted")
	var two: Array = [{"position": 2, "points": 1, "club_name": "B"},
		{"position": 1, "points": 2, "club_name": "A"}]
	assert_eq(int(order.ordered(two, LeagueTableView.COMPACT_COLS)[0]["position"]), 1,
		"the higher points did not sort first")
	order.key = "club"
	order.dir = 1
	var names: Array = order.ordered(two, LeagueTableView.COMPACT_COLS)
	assert_eq(str(names[0]["club_name"]), "A", "the club column did not sort A-Z")
	assert_eq(LeagueTableSort.sortable("gd"), true, "goal difference cannot be sorted by")
	assert_false(LeagueTableSort.sortable(""), "the official order can be sorted by")
	assert_eq(LeagueTableSort.cell({"gf": 5, "ga": 2}, "gd"), 3, "goal difference is not derived")
	assert_eq(LeagueTableSort.cell({"points": 7}, "points"), 7, "a saved count was not read")
	assert_eq(LeagueTableView.columns(LeagueTableView.FULL), LeagueTableView.FULL_COLS,
		"the full reading lost its columns")
	assert_eq(LeagueTableLayout.columns(LeagueTableLayout.FORM), LeagueFormColumns.FORM_COLS,
		"the form reading lost its columns")
	assert_eq(LeagueTableView.FULL_COLS, LeagueColumns.FULL_COLS,
		"the full columns left the shared rail")


func test_full_places_keep_the_home_and_away_groups() -> void:
	var places := LeagueColumns.full_of(Rect2(24.0, 0.0, 900.0, 22.0), 150.0)
	var groups: Array = []
	for col in places["cols"]:
		var group := str(col.get("group", ""))
		if group != "" and (groups.is_empty() or groups[groups.size() - 1] != group):
			groups.append(group)
	assert_eq(groups, ["OVERALL", "HOME", "AWAY"],
		"the full rail lost its home and away groups")
	assert_gt(float(places["club_w"]), 0.0, "the club lane has no width")
	assert_eq(LeagueColumns.numeric(LeagueColumns.FULL_COLS), (places["cols"] as Array).size(),
		"the full rail dropped a numeric column")


func test_mode_bar_marks_the_active_reading() -> void:
	var items: Array = LeagueTableLayout.mode_bar(LeagueTableLayout.FORM, Vector2(800.0, 600.0),
		false)
	var labels: Array = []
	var primary := ""
	for item in items:
		labels.append(str(item["label"]))
		if bool(item.get("primary", false)):
			primary = str(item["label"])
	assert_eq(labels, ["COMPACT", "FULL", "FORM"], "the mode doors left the bar")
	assert_eq(primary, "FORM", "the form door is not the active reading")


func test_a_touch_table_lays_finger_sized_rows_and_headers() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.COMPACT
	var vp := Vector2(913, 411)
	var items: Array = view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults(),
		"touch": true})
	var rows := 0
	var heads := 0
	for item in items:
		var rect: Rect2 = item["rect"]
		if str(item["kind"]) == "table_row":
			rows += 1
			assert_gte(rect.size.y, 48.0, "a touch table row is shorter than 48 units")
		elif str(item["kind"]) == "head" and str(item["id"]) != "":
			heads += 1
			assert_gte(rect.size.y, 48.0, "a touch sortable header is shorter than 48 units")
	assert_eq(rows, 20, "the touch table lost rows")
	assert_gt(heads, 8, "the touch table lost sortable headers")

	var previous := -1.0
	for item in items:
		if str(item["kind"]) == "table_row":
			var rect: Rect2 = item["rect"]
			assert_gt(rect.position.y, previous, "two touch rows share a pixel")
			previous = rect.end.y

	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_scroll(), 0.0, "the touch table does not scroll its rows")
	body.free()

func test_a_touch_header_press_still_sorts_while_it_sits_above_its_rows() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(913, 411), {"table": _table(),
		"rules": LeagueRules.defaults(), "touch": true})
	var head: Dictionary = {}
	var first_row: Dictionary = {}
	for item in items:
		if str(item["id"]) == "tbl:sort:points":
			head = item
		elif str(item["kind"]) == "table_row" and first_row.is_empty():
			first_row = item
	assert_false(head.is_empty(), "the touch table has no points header")
	assert_false(first_row.is_empty(), "the touch table has no rows")
	assert_lte((head["rect"] as Rect2).end.y, (first_row["rect"] as Rect2).position.y,
		"the touch header band overlaps the first row")
	assert_true(view.press("tbl:sort:points", null), "the touch header press did nothing")
	assert_eq(view.order.key, "points", "the touch header press did not sort")

func test_a_desktop_table_keeps_its_dense_pitch() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": _table(), "rules": LeagueRules.defaults()})
	var pitches: Array = []
	for item in items:
		if str(item["kind"]) == "table_row":
			pitches.append((item["rect"] as Rect2).position.y)
	assert_almost_eq(float(pitches[1]) - float(pitches[0]), 22.0, 0.01,
		"the desktop table pitch moved: it must stay the dense 22-unit reading")
	assert_almost_eq(LeagueTableHead.height(false), 12.0, 0.01,
		"the desktop header band grew past its one caption line")

	assert_almost_eq(LeagueTableView.row_height({}), 22.0, 0.01,
		"a pose with no touch reading did not default to the desktop pitch")
	assert_gte(LeagueTableView.row_height({"touch": true}), 49.0,
		"a touch pose did not ask for a pitch that clears 48 units of hit area")
	assert_gte(LeagueTableHead.height(true), 48.0,
		"a touch pose did not ask for a finger-sized header band")

func test_a_retina_desktop_lifts_the_header_bands_to_its_type() -> void:
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var head_line: float = LeagueTableHead.line_h(TableBoard.HEAD_SIZE)
	var caption_line: float = LeagueTableHead.line_h(TableBoard.CAPTION_SIZE)
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var items: Array = view.layout(Vector2(1600, 900),
		{"table": _table(), "rules": LeagueRules.defaults()})
	var caption_bottom := -1.0
	var caption_band := 0.0
	var head_top := 100000.0
	var head_band := 0.0
	var row_top := 100000.0
	for item in items:
		var rect: Rect2 = item["rect"]
		match str(item["kind"]):
			"caption":
				caption_bottom = maxf(caption_bottom, rect.end.y)
				caption_band = maxf(caption_band, rect.size.y)
			"head":
				head_top = minf(head_top, rect.position.y)
				head_band = maxf(head_band, rect.size.y)
			"table_row":
				row_top = minf(row_top, rect.position.y)
	assert_gte(caption_band, caption_line,
		"a group caption band is thinner than the type it paints")
	assert_gte(head_band, head_line,
		"a header band is thinner than the type it paints")
	assert_lte(caption_bottom, head_top + 0.01,
		"the group caption grew onto the header row")
	assert_gte(head_top - (caption_bottom - caption_band + caption_line), ChromeRhythm.CLEAR,
		"the group caption and the header heads stack tighter than the clear floor")
	assert_lte(head_top + head_band, row_top,
		"the header row grew onto the first club row")
	var board := TableBoard.new()
	board.settle(items, LeagueTableView.FULL)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var captions := 0
	var heads := 0
	var painted_caption_bottom := -1.0
	var painted_head_top := 100000.0
	for child in board.get_children():
		if not (child as Control).visible:
			continue
		var node_name := str(child.name)
		var control := child as Control
		var band: float = control.size.y
		if node_name.begins_with("Caption"):
			captions += 1
			painted_caption_bottom = maxf(painted_caption_bottom, control.position.y + caption_line)
		elif node_name.begins_with("Head"):
			heads += 1
			var label := control.get_node("Text") as Label
			assert_gte(label.position.y, 0.0, "a header label climbed out of its band")
			assert_lte(label.position.y + head_line, band + LeagueTableHead.GAP,
				"a header label grew into a neighbouring row")
			painted_head_top = minf(painted_head_top, control.position.y + label.position.y)
	assert_gte(painted_head_top - painted_caption_bottom, ChromeRhythm.CLEAR,
		"the painted caption and head glyph boxes stack tighter than the clear floor")
	assert_eq(captions, 3, "the full table lost a group caption on a dense desktop")
	assert_eq(heads, 22, "the full header lost a column on a dense desktop")
	board.free()

func test_the_panel_drawer_door_is_a_finger_sized_header_door() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	for vp in [Vector2(411, 914), Vector2(640, 360), Vector2(913, 411)]:
		var door := panel.tab_rect(vp)
		assert_eq(door, LeagueExtra.nav_rect(vp), "the drawer door left the header lane at %s" % vp)
		assert_gte(door.size.x, UiChrome.TAP_H, "the drawer door is narrower than a finger at %s" % vp)
		assert_gte(door.size.y, UiChrome.TAP_H, "the drawer door is shorter than a finger at %s" % vp)
		assert_gte(door.position.x, LeagueExtra.back_rect(true).end.x,
			"the drawer door sits on BACK at %s" % vp)
		assert_lte(door.end.y, LeagueChrome.HEADER, "the drawer door left the header band at %s" % vp)
		assert_lte(door.end.x, LeagueExtra.primary_rect(vp).position.x,
			"the drawer door sits under the primary door at %s" % vp)
		assert_eq(panel.hit(door.get_center(), vp), "panel",
			"the drawer door centre does not open it at %s" % vp)
		assert_eq(panel.hit(Vector2(door.position.x + 40.0, door.get_center().y), vp), "panel",
			"the inboard half of the drawer door does not open it at %s" % vp)
		assert_eq(panel.hit(Vector2(door.end.x + 8.0, door.get_center().y), vp), "",
			"a press beside the drawer door opened the panel at %s" % vp)


func test_a_window_too_narrow_for_the_header_door_keeps_the_edge_plate() -> void:
	var panel := LeaguePanel.new()
	panel.touch = true
	var vp := Vector2(280, 240)
	assert_eq(LeagueExtra.nav_rect(vp), Rect2(), "a narrow window still claims a header lane")
	var door := panel.tab_rect(vp)
	assert_gte(door.size.x, 48.0, "the edge plate is narrower than a finger")
	assert_gte(door.size.y, 48.0, "the edge plate is shorter than a finger")
	assert_gte(door.position.x, 16.0, "the edge plate starts in the system gesture strip")
	assert_eq(panel.hit(door.get_center(), vp), "panel", "the edge plate answers no press")


func test_the_desktop_drawer_door_keeps_its_edge_sliver() -> void:
	var panel := LeaguePanel.new()
	var vp := Vector2(913, 411)
	var door := panel.tab_rect(vp)
	assert_almost_eq(door.position.x, 0.0, 0.01, "the desktop door left the sheet edge")
	assert_almost_eq(door.size.x, 24.0, 0.01, "the desktop door grew into the club rows")
	assert_almost_eq(door.size.y, 104.0, 0.01, "the desktop door lost its tall strip")


	assert_eq(panel.hit(Vector2(6.0, door.get_center().y), vp), "panel",
		"the desktop door no longer answers the edge")
	assert_lte(door.end.x, 24.0, "the desktop door now covers the club rows")


func test_a_touch_full_table_still_pans_to_its_last_column() -> void:
	var view := LeagueTableView.new()
	view.mode = LeagueTableView.FULL
	var vp := Vector2(360.0, 780.0)
	var items: Array = view.layout(vp, {"table": _table(), "rules": LeagueRules.defaults(),
		"touch": true})
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	assert_gt(body.max_hscroll(), 0.0, "the touch full table does not offer a sideways pan")
	body.pan_by(Vector2(1.0e7, 0.0))
	var last: Dictionary = {}
	for item in body.doors():
		if str(item["id"]) == "tbl:sort:away_ga":
			last = item
	assert_false(last.is_empty(), "the away goals column has no door")
	assert_lte((last["rect"] as Rect2).end.x, vp.x + 0.5,
		"the last column is still off the window after the pan")
	body.free()
