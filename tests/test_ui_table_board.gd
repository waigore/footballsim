extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var view := LeagueTableView.new()


func before_all() -> void:
	add_child(view.board)


func after_all() -> void:
	if is_instance_valid(view.board):
		view.board.queue_free()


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
			"form": ["W", "D", "L", "W", "W"],
		})
	return out


func _open(vp: Vector2, mode: String = LeagueTableView.FULL, extra: Dictionary = {}) -> Array:
	view.mode = mode
	view.board.size = vp
	var payload := {"table": _table(), "rules": LeagueRulesTemplates.defaults()}
	payload.merge(extra, true)
	return view.layout(vp, payload)


func _of_kind(items: Array, kind: String) -> Array:
	var out: Array = []
	for item in items:
		if str(item.get("kind", "")) == kind:
			out.append(item)
	return out


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_every_row_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp)
		var rows := _of_kind(items, "table_row")
		var shown := _shown(view.board._rows)
		assert_eq(shown.size(), rows.size(), "a row lost its Control at %s" % vp)
		for i in range(rows.size()):
			var rect: Rect2 = (rows[i] as Dictionary)["rect"]
			var row := shown[i] as Control
			assert_eq(row.position, rect.position, "row %d left its rect at %s" % [i, vp])
			assert_eq(row.size, rect.size, "row %d lost its size at %s" % [i, vp])


func test_the_split_divider_lands_between_the_sixth_and_seventh_rows() -> void:
	var rows := _table(12)
	view.mode = LeagueTableView.FULL
	view.order.key = ""
	view.board.size = DESKTOP
	var items := view.layout(DESKTOP, {"table": rows, "rules": LeagueRules.template("SPL")})
	var dividers := _of_kind(items, "divider")
	assert_eq(dividers.size(), 1, "the split table emits no divider")
	var shown := _shown(view.board._dividers)
	assert_eq(shown.size(), 1, "the divider has no Control")
	var rect: Rect2 = (dividers[0] as Dictionary)["rect"]
	assert_eq((shown[0] as Control).position, rect.position, "the divider left its rect")
	var table_rows := _of_kind(items, "table_row")
	assert_true(rect.position.y > (table_rows[5] as Dictionary)["rect"].position.y,
		"the divider is not after the sixth row")
	assert_eq((table_rows[6] as Dictionary)["rect"].position.y, rect.position.y + rect.size.y,
		"the seventh row did not move below the divider")


func test_the_split_divider_reads_its_label_and_sort_gate() -> void:
	var rows: Array = []
	for i in range(12):
		rows.append({"club_id": "T%d" % i, "position": i + 1, "played": 0, "won": 0,
			"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0, "club_name": "T%d" % i})
	var view := {"rules": {"split_after": 33}}
	var split := LeagueTableView._split_divider(view, LeagueTableSort.new(), rows)
	assert_eq(int(split.get("after", -1)), 6, "the default sort lost its divider")
	assert_eq(str(split.get("label", "")), "TOP 6 / BOTTOM 6 SPLIT AFTER MD 33",
		"the unlocked divider lost its caption")
	var sorted := LeagueTableSort.new()
	sorted.key = "points"
	assert_true(LeagueTableView._split_divider(view, sorted, rows).is_empty(),
		"a non-position sort kept the divider")


func _blank_rows(count: int) -> Array:
	var rows: Array = []
	for i in range(count):
		rows.append({"club_id": "G%d" % i, "position": i + 1, "played": 0, "won": 0,
			"drawn": 0, "lost": 0, "gf": 0, "ga": 0, "points": 0, "club_name": "G%d" % i})
	return rows


func test_greece_emits_dividers_after_four_and_eight() -> void:
	var rows := _blank_rows(14)
	var view := {"rules": {"split_after": 26, "split_bands": [4, 4, 6]}}
	var marks := LeagueTableView._split_dividers(view, LeagueTableSort.new(), rows)
	assert_eq(marks.size(), 2, "Super League 1 did not emit two dividers")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 4,
		"the first divider is not after four")
	assert_eq(int((marks[1] as Dictionary).get("after", -1)), 8,
		"the second divider is not after eight")
	assert_true(str((marks[0] as Dictionary).get("label", "")).contains("5-8"),
		"the Europe band lost its halved-points cue")


func test_czechia_emits_dividers_after_six_and_ten() -> void:
	var view := {"rules": {"split_after": 30, "split_bands": [6, 4, 6]}}
	var marks := LeagueTableView._split_dividers(view, LeagueTableSort.new(), _blank_rows(16))
	assert_eq(marks.size(), 2, "Chance Liga did not emit two dividers")
	assert_eq(int((marks[0] as Dictionary).get("after", -1)), 6,
		"the first divider is not after six")
	assert_eq(int((marks[1] as Dictionary).get("after", -1)), 10,
		"the second divider is not after ten")
	assert_eq(str((marks[1] as Dictionary).get("label", "")), "SPLIT AFTER MD 30 · 7-10 / 11-16",
		"the Czech lower divider lost its caption")
	assert_false(str((marks[0] as Dictionary).get("label", "")).contains("HALVED"),
		"Czechia borrowed the Greek halved-points cue")


func test_locked_bands_read_locked_and_only_greece_halves() -> void:
	var czech := LeagueTableView.band_marks([6, 4, 6], 16, 30, true, true)
	assert_eq(str((czech[0] as Dictionary)["label"]), "1-6 / 7-10 LOCKED",
		"the Czech top divider did not lock")
	assert_eq(str((czech[1] as Dictionary)["label"]), "7-10 LOCKED / 11-16",
		"the Czech lower divider did not lock")
	assert_true(bool((czech[0] as Dictionary)["locked"]), "the Czech divider is not locked")
	var greek := LeagueTableView.band_marks([4, 4, 6], 14, 26, true, false)
	assert_eq(str((greek[0] as Dictionary)["label"]), "1-4 / 5-8 LOCKED · 5-8 HALVED PTS",
		"the Greek locked divider lost its halved-points cue")


func test_the_divider_card_reads_both_states() -> void:
	var board := TableBoard.new()
	add_child(board)
	board.settle([
		{"kind": "divider", "label": "TOP SIX / BOTTOM SIX", "locked": true,
			"rect": Rect2(0.0, 0.0, 200.0, 18.0)},
		{"kind": "divider", "label": "", "locked": false,
			"rect": Rect2(0.0, 18.0, 200.0, 18.0)},
	], LeagueTableLayout.COMPACT)
	var shown := _shown(board._dividers)
	assert_eq(shown.size(), 2, "a divider lost its Control")
	assert_eq((shown[0] as Control).size, Vector2(200.0, 18.0), "the divider lost its size")
	if is_instance_valid(board):
		board.queue_free()


func test_every_header_cell_and_group_caption_lands_on_its_rect() -> void:
	for vp in VIEWPORTS:
		var items := _open(vp)
		var heads := _of_kind(items, "head")
		var captions := _of_kind(items, "caption")
		assert_eq(_shown(view.board._heads).size(), heads.size(),
			"a header lost its Control at %s" % vp)
		assert_eq(_shown(view.board._captions).size(), captions.size(),
			"a group caption lost its Control at %s" % vp)
		for i in range(heads.size()):
			var rect: Rect2 = (heads[i] as Dictionary)["rect"]
			var head := _shown(view.board._heads)[i] as Control
			assert_eq(head.position, rect.position, "header %d left its rect at %s" % [i, vp])
			assert_eq(head.size, rect.size, "header %d lost its size at %s" % [i, vp])


func test_every_group_caption_sits_over_its_own_columns() -> void:
	for vp in [DESKTOP, PHONE, Vector2(2560, 1440)]:
		var items := _open(vp)
		var specs := _of_kind(items, "caption")
		var shown := _shown(view.board._captions)
		assert_eq(shown.size(), specs.size(), "a group caption lost its Control at %s" % vp)
		for i in range(specs.size()):
			var spec: Dictionary = specs[i]
			var rect: Rect2 = spec["rect"]
			var caption := shown[i] as Label
			assert_eq(caption.text, str(spec["label"]),
				"a group caption lost its label at %s" % vp)
			assert_true(rect.encloses(caption.get_rect()),
				"the %s caption left its band at %s: %s vs %s" % [
					str(spec["label"]), vp, caption.get_rect(), rect])


func test_a_row_reads_its_place_its_club_and_its_numeric_columns() -> void:
	var items := _open(DESKTOP, LeagueTableView.COMPACT)
	var row: Dictionary = (_of_kind(items, "table_row")[0] as Dictionary)
	var node := _shown(view.board._rows)[0] as TableRow
	var r: Dictionary = row["row"]
	assert_eq((node.get_node("Pos") as Label).text, "1", "the row lost its place")
	assert_eq((node.get_node("Club") as Label).text, str(r["club_name"]),
		"the row lost its club name")
	var nums := _shown_labels(node._nums)
	assert_eq(nums.size(), (row["places"] as Dictionary)["cols"].size(),
		"the row lost a numeric column")
	assert_eq((nums[0] as Label).text, LeagueColumns.text(r, "played"),
		"the first numeric column lost its value")


func _shown_labels(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Label).visible:
			out.append(node)
	return out


func test_a_full_row_shows_every_home_and_away_column() -> void:
	var items := _open(DESKTOP, LeagueTableView.FULL)
	var row: Dictionary = (_of_kind(items, "table_row")[0] as Dictionary)
	var node := _shown(view.board._rows)[0] as TableRow
	var nums := _shown_labels(node._nums)
	assert_eq(nums.size(), (row["places"] as Dictionary)["cols"].size(),
		"the full row lost a column")
	assert_eq(nums.size(), LeagueColumns.numeric(LeagueColumns.FULL_COLS),
		"the full row does not show every overall, home and away number")


func test_the_full_club_column_is_capped_by_its_content() -> void:
	for vp in [Vector2(411, 780), Vector2(913, 411), Vector2(1600, 900)]:
		var rows := _table()
		rows[0]["club_name"] = "Borussia Monchengladbach"
		view.order.key = ""
		var items := _open(vp, LeagueTableView.FULL, {"table": rows})
		var places: Dictionary = (_of_kind(items, "table_row")[0] as Dictionary)["places"]
		var row_w: float = maxf(vp.x - 48.0, LeagueTableLayout.min_row(LeagueTableView.FULL))
		var widest := LeagueColumns.widest_club(rows)
		var cap: float = row_w * LeagueColumns.FULL_CLUB_CAP
		var floor_room: float = maxf((row_w - LeagueColumns.CLUB_INDENT)
			- float(LeagueColumns.numeric(LeagueColumns.FULL_COLS)) * LeagueColumns.FULL_PITCH_FLOOR,
			LeagueTableLayout.CLUB_MIN)
		var expected: float = minf(maxf(widest + LeagueColumns.FULL_CLUB_PAD,
			LeagueTableLayout.CLUB_MIN), minf(cap, floor_room))
		assert_almost_eq(float(places["club_w"]), snappedf(expected, 0.25), 0.26,
			"the club column is not capped by its measured content at %s" % vp)
		var cols: Array = places["cols"]
		for i in range(1, cols.size()):
			var pitch: float = float(cols[i]["right"]) - float(cols[i - 1]["right"])
			assert_gte(pitch, LeagueColumns.FULL_PITCH_FLOOR - 0.01,
				"a number column fell under the floor pitch at %s" % vp)
			assert_almost_eq(float(cols[i]["w"]), pitch - LeagueColumns.FULL_NUM_GAP, 0.26,
				"a number column lost its gap at %s" % vp)


func test_a_wide_club_name_never_eats_more_than_its_share() -> void:
	var rows := _table()
	rows[0]["club_name"] = "W".repeat(80)
	view.order.key = ""
	var items := _open(DESKTOP, LeagueTableView.FULL, {"table": rows})
	var places: Dictionary = (_of_kind(items, "table_row")[0] as Dictionary)["places"]
	var row_w: float = maxf(DESKTOP.x - 48.0, LeagueTableLayout.min_row(LeagueTableView.FULL))
	assert_almost_eq(float(places["club_w"]), snappedf(row_w * LeagueColumns.FULL_CLUB_CAP, 0.25),
		0.26, "a very wide club name broke the club cap")


func test_full_zebra_follows_the_displayed_row_index() -> void:
	view.order.key = "points"
	var rows := _table()
	for i in range(rows.size()):
		rows[i]["points"] = rows.size() - i
	var items := _open(DESKTOP, LeagueTableView.FULL, {"table": rows})
	var shown := _of_kind(items, "table_row")
	for i in range(shown.size()):
		assert_eq(bool((shown[i] as Dictionary).get("zebra", false)), i % 2 == 1,
			"zebra did not follow the displayed row index at row %d" % i)
	view.order.key = ""


func test_the_full_ink_ladder_drops_dim() -> void:
	view.order.key = ""
	_open(DESKTOP, LeagueTableView.FULL)
	for head in _shown(view.board._heads):
		var label := (head as Control).get_node("Text") as Label
		assert_ne(label.get_theme_color("font_color"), UiTheme.color(&"dim"),
			"a full header still paints dim ink")
	for caption in _shown(view.board._captions):
		assert_eq((caption as Label).get_theme_color("font_color"), UiTheme.color(&"soft"),
			"a full group caption left the soft ink")
	for row in _shown(view.board._rows):
		for num in _shown_labels((row as TableRow)._nums):
			assert_eq((num as Label).get_theme_color("font_color"), UiTheme.color(&"text"),
				"a full number left the text ink")


func test_compact_keeps_its_dim_heads_and_soft_numbers() -> void:
	view.order.key = ""
	_open(DESKTOP, LeagueTableView.COMPACT)
	var head := _shown(view.board._heads)[0] as Control
	assert_eq((head.get_node("Text") as Label).get_theme_color("font_color"),
		UiTheme.color(&"dim"), "a compact header left its dim ink")
	var row := _shown(view.board._rows)[0] as TableRow
	var nums := _shown_labels(row._nums)
	assert_eq((nums[1] as Label).get_theme_color("font_color"), UiTheme.color(&"soft"),
		"a compact number left its soft ink")
	for item in _of_kind(view.layout(DESKTOP, {"table": _table(),
			"rules": LeagueRulesTemplates.defaults()}), "table_row"):
		assert_false(bool((item as Dictionary).get("zebra", false)),
			"a compact row painted a zebra band")


func test_the_table_tabs_paint_codes_that_fit_their_plates() -> void:
	var comps: Array = [
		{"id": "PL", "short": "PREMIER LEAGUE", "name": "Premier League"},
		{"id": "LL", "short": "LA LIGA", "name": "La Liga"},
		{"id": "BL2", "short": "2. BUNDESLIGA", "name": "2. Bundesliga"},
	]
	view.order.key = ""
	var items := _open(DESKTOP, LeagueTableView.FULL, {"competitions": comps})
	var codes: Array = []
	var hints: Array = []
	for item in _of_kind(items, "choice"):
		var chip: Dictionary = item
		if not str(chip["id"]).begins_with("tbl:league:"):
			continue
		var rect: Rect2 = chip["rect"]
		codes.append(str(chip["label"]))
		hints.append(str(chip.get("hint", "")))
		assert_true(ChromeRhythm.inscribed(str(chip["label"]), UiTheme.bold(),
			PinnedStrip.SWITCH_SIZE, rect), "a code was ellipsized in its chip")
	assert_eq(codes, ["PL", "LL", "2.BL"], "the strip did not paint short codes")
	assert_eq(hints, ["Premier League", "La Liga", "2. Bundesliga"],
		"a tab lost the full competition name")


func test_the_pinned_strip_leaves_sticky_heads_to_the_board() -> void:
	var strip := PinnedStrip.new()
	add_child(strip)
	strip.settle([
		{"kind": "head", "label": "PTS", "sticky": true, "rect": Rect2(0.0, 0.0, 50.0, 20.0)},
		{"kind": "choice", "label": "PL", "selected": true,
			"rect": Rect2(60.0, 0.0, 50.0, 20.0)},
	], DESKTOP)
	assert_false((strip.get_node("Door0") as Panel).visible,
		"the pinned strip repainted a sticky table head")
	assert_true((strip.get_node("Door1") as Panel).visible,
		"the pinned strip dropped a competition chip")
	strip.queue_free()


func test_a_single_competition_draws_no_tab_strip() -> void:
	assert_true((LeagueTableStrips.tabs([], "", DESKTOP)["items"] as Array).is_empty(),
		"an empty catalogue drew a tab strip")
	var one := LeagueTableStrips.tabs([{"id": "PL"}], "PL", DESKTOP)
	assert_true((one["items"] as Array).is_empty(), "a single competition drew a tab strip")


func test_the_tab_strip_scrolls_and_keeps_the_selected_chip_in_view() -> void:
	var comps: Array = []
	for cid in ["PL", "LL", "BL", "BL2", "SA", "SB", "ER", "ED", "FL", "FL2", "LL2",
			"LP1", "LP2", "SPL", "SCH", "CC", "BSC", "JP", "CPL", "LIB"]:
		comps.append({"id": cid, "short": cid, "name": cid + " NAME"})
	view.order.key = ""
	view.league_tab = "LIB"
	view.board.size = PHONE
	var items: Array = view.layout(PHONE, {"table": _table(), "competitions": comps,
		"rules": LeagueRulesTemplates.defaults()})
	assert_gt(view.strips.tab_max, 0.0, "a busy strip did not offer a sideways scroll")
	var last := _chip(items, "tbl:league:LIB")
	assert_gte((last["rect"] as Rect2).position.x, view.strips.tab_band.position.x - 0.5,
		"the selected chip sat before the strip view")
	assert_lte((last["rect"] as Rect2).end.x, view.strips.tab_band.end.x + 0.5,
		"the selected chip sat past the strip view")
	view.league_tab = "PL"
	view.layout(PHONE, {"table": _table(), "competitions": comps,
		"rules": LeagueRulesTemplates.defaults()})
	var first := _chip(view.layout(PHONE, {"table": _table(), "competitions": comps,
		"rules": LeagueRulesTemplates.defaults()}), "tbl:league:PL")
	assert_gte((first["rect"] as Rect2).position.x, view.strips.tab_band.position.x - 0.5,
		"the first chip was left off the strip")
	view.league_tab = ""


func _chip(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_the_tab_strip_does_not_pan_with_the_table() -> void:
	var comps: Array = []
	for cid in ["PL", "LL", "BL", "BL2", "SA", "SB", "ER", "ED", "FL", "FL2", "LL2",
			"LP1", "LP2", "SPL", "SCH", "CC", "BSC", "JP", "CPL", "LIB"]:
		comps.append({"id": cid, "short": cid, "name": cid + " NAME"})
	var vp := Vector2(360, 780)
	view.order.key = ""
	view.mode = LeagueTableView.FULL
	view.board.size = vp
	var items: Array = view.layout(vp, {"table": _table(), "competitions": comps,
		"rules": LeagueRulesTemplates.defaults()})
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true)
	var before: Dictionary = _door(body.doors(), "tbl:league:PL")
	assert_false(before.is_empty(), "the strip painted no first chip door")
	body.pan_by(Vector2(1000.0, 0.0))
	assert_gt(body.hscroll, 0.0, "the full table did not pan sideways")
	var after: Dictionary = _door(body.doors(), "tbl:league:PL")
	assert_almost_eq(float((after["rect"] as Rect2).position.x),
		float((before["rect"] as Rect2).position.x), 0.01,
		"the tab strip panned with the table columns")
	body.free()


func _door(doors: Array, id: String) -> Dictionary:
	for door in doors:
		if str(door.get("id", "")) == id:
			return door
	return {}


func test_a_sortable_header_reads_gold_over_its_rule_and_the_rest_soft() -> void:
	view.order.key = "points"
	var items := _open(DESKTOP)
	var heads := _of_kind(items, "head")
	var shown := _shown(view.board._heads)
	var sorted_index := -1
	for i in range(heads.size()):
		if bool((heads[i] as Dictionary)["sorted"]):
			sorted_index = i
	assert_gte(sorted_index, 0, "no header read as sorted")
	var sorted_head := shown[sorted_index] as Control
	var label := sorted_head.get_node("Text") as Label
	assert_eq(label.get_theme_color("font_color"), UiTheme.color(&"gold"),
		"the sorted header lost its gold ink")
	assert_true((sorted_head.get_node("Rule") as ColorRect).visible,
		"the sorted header lost its rule")
	var plain := shown[sorted_index - 1] as Control
	assert_eq((plain.get_node("Text") as Label).get_theme_color("font_color"),
		UiTheme.color(&"soft"), "an unsorted full header left its soft ink")
	var plain_rule := plain.get_node("Rule") as ColorRect
	assert_true(plain_rule.visible, "an unsorted sortable header lost its faint underline")
	assert_ne(plain_rule.color, UiTheme.color(&"gold"), "an unsorted header drew a gold rule")
	var fixed := -1
	for i in range(heads.size()):
		if not bool((heads[i] as Dictionary).get("sortable", false)):
			fixed = i
			break
	assert_gte(fixed, 0, "no header read as fixed")
	assert_false((shown[fixed].get_node("Rule") as ColorRect).visible,
		"a fixed header showed a sort underline")


func test_the_special_form_reading_shows_a_pip_per_mark() -> void:
	var view_form := _open(DESKTOP, LeagueTableView.FORM)
	var row: Dictionary = (_of_kind(view_form, "table_row")[0] as Dictionary)
	var node := _shown(view.board._rows)[0] as TableRow
	var pips := 0
	for pip in node._pips:
		if ((pip as Dictionary)["panel"] as Panel).visible:
			pips += 1
	assert_eq(pips, (row["row"] as Dictionary)["form"].size(), "the form reading lost a pip")
	assert_false(node.get_node("Empty").visible, "a full form row kept its empty dash")


func test_an_empty_form_row_reads_a_dash() -> void:
	view.mode = LeagueTableView.FORM
	view.board.size = DESKTOP
	var rows := _table()
	rows[0]["form"] = []
	var items: Array = view.layout(DESKTOP, {"table": rows, "rules": LeagueRulesTemplates.defaults()})
	var node := _shown(view.board._rows)[0] as TableRow
	assert_true((node.get_node("Empty") as Label).visible, "an empty form row lost its dash")
	assert_eq((node.get_node("Empty") as Label).text, LeagueFormColumns.EMPTY,
		"the empty form row shows the wrong glyph")


func test_a_followed_club_reads_gold_on_its_name() -> void:
	var items := _open(DESKTOP, LeagueTableView.FULL, {"interests": ["C0"]})
	var node := _shown(view.board._rows)[0] as TableRow
	assert_eq((node.get_node("Club") as Label).get_theme_color("font_color"),
		UiTheme.color(&"gold"), "a followed club left its gold name")
	var plain := _shown(view.board._rows)[1] as TableRow
	assert_eq((plain.get_node("Club") as Label).get_theme_color("font_color"),
		UiTheme.color(&"text"), "an unfollowed club picked up the mark")


func test_every_row_publishes_a_name_zone_for_the_long_press() -> void:
	var items := _open(DESKTOP)
	var rows := _of_kind(items, "table_row")
	var zones := view.board.name_zones()
	assert_eq(zones.size(), rows.size(), "a row published no name zone")
	for zone in zones:
		var rect: Rect2 = zone["rect"]
		assert_gt(rect.size.x, 0.0, "a name zone has no width")
		assert_gt(rect.size.y, 0.0, "a name zone has no height")


func test_the_instances_persist_a_second_layout() -> void:
	_open(DESKTOP)
	var nodes: int = view.board.get_child_count()
	var rows: int = view.board._rows.size()
	_open(DESKTOP)
	assert_eq(view.board.get_child_count(), nodes, "a second layout minted new Controls")
	assert_eq(view.board._rows.size(), rows, "a second layout grew the row pool")
	_open(DESKTOP, LeagueTableView.COMPACT)
	assert_eq(view.board._rows.size(), rows, "a compact reading grew the row pool")


func test_the_board_stays_inside_both_viewports() -> void:
	for vp in VIEWPORTS:
		_open(vp)
		var controls: Array = []
		controls.append_array(_shown(view.board._rows))
		controls.append_array(_shown(view.board._heads))
		controls.append_array(_shown(view.board._captions))
		for node in controls:
			var rect: Rect2 = (node as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x + 0.5,
				"a Control crossed the viewport edge at %s: %s" % [vp, rect])


func test_the_table_pose_settles_its_board_as_the_layer() -> void:
	var book := LeagueBook.new()
	var items: Array = book.table_layout(DESKTOP,
		{"table": _table(), "rules": LeagueRulesTemplates.defaults()})
	assert_eq(book.table_layer(), book.table.board, "the table pose does not mount its board")
	assert_eq(_of_kind(items, "table_row").size(), 20, "the table lost its rows")
	assert_false(book.names.zones.is_empty(), "the table layout published no long-press zones")


func test_a_finals_league_offers_a_finals_door_beside_rules() -> void:
	for vp in VIEWPORTS:
		var rules: Dictionary = LeagueRulesTemplates.defaults()
		rules["finals"] = {"qualifiers": 6}
		var items := _open(vp, LeagueTableView.FULL, {"rules": rules, "league_tab": "ALM"})
		var finals := {}
		var rules_door := {}
		for item in items:
			if str(item.get("id", "")) == "cupbracket:ALM":
				finals = item
			elif str(item.get("id", "")) == "rules:open":
				rules_door = item
		assert_false(finals.is_empty(), "the finals league has no FINALS door at %s" % vp)
		assert_lt((finals["rect"] as Rect2).end.x, (rules_door["rect"] as Rect2).position.x,
			"the FINALS door overlaps RULES at %s" % vp)
		assert_gte((finals["rect"] as Rect2).position.x, 0.0, "the FINALS door left the window")
	for item in _open(DESKTOP):
		assert_false(str(item.get("id", "")).begins_with("cupbracket:"),
			"an open league drew a FINALS door")


func test_the_sorted_heading_shows_its_arrow_and_direction() -> void:
	view.order.key = "points"
	view.order.dir = 1
	var asc := _open(DESKTOP)
	var up := {}
	for item in _of_kind(asc, "head"):
		if bool((item as Dictionary).get("sorted", false)):
			up = item
	assert_eq(str(up.get("arrow_glyph", "")), "▲", "an ascending sort lost its up arrow")
	assert_eq(int(up.get("sort_dir", 0)), 1, "the ascending sort lost its direction")
	view.order.dir = -1
	var desc := _open(DESKTOP)
	var down := {}
	for item in _of_kind(desc, "head"):
		if bool((item as Dictionary).get("sorted", false)):
			down = item
	assert_eq(str(down.get("arrow_glyph", "")), "▼", "a descending sort lost its down arrow")
	assert_eq(int(down.get("sort_dir", 0)), -1, "the descending sort lost its direction")
	view.order.key = "club"
	view.order.dir = 1
	var named := {}
	for item in _of_kind(_open(DESKTOP), "head"):
		if str((item as Dictionary).get("id", "")) == "tbl:sort:club":
			named = item
	assert_true(bool(named.get("sorted", false)), "the club heading lost its sort state")
	assert_eq(str(named.get("arrow_glyph", "")), "▲", "the name sort lost its A-Z arrow")
	view.mode = LeagueTableView.FORM
	view.order.key = "gd"
	view.order.dir = -1
	var form := _open(DESKTOP, LeagueTableView.FORM)
	var checked := 0
	for item in _of_kind(form, "head"):
		var entry: Dictionary = item
		assert_false(bool(entry.get("sorted", false)),
			"a hidden or fixed column drew an arrow: %s" % str(entry.get("label", "")))
		if str(entry.get("label", "")) in ["#", "FORM"]:
			assert_false(bool(entry.get("sortable", false)),
				"a fixed heading claimed to sort")
			checked += 1
	assert_gte(checked, 2, "the form reading lost its fixed headings")
	view.order.key = ""
	view.mode = LeagueTableView.COMPACT


func test_the_sort_arrow_drops_below_a_tight_heading_without_cutting_it() -> void:
	var tight := LeagueTableHead.cell(0.0, 0.0, 16.0, "PTS", "points", true, "points", 12.0,
		false, 1)
	assert_true(bool(tight.get("arrow_below", false)),
		"a tight heading kept the arrow beside it")
	assert_eq(str(tight.get("arrow_glyph", "")), "▲", "the tight heading lost its arrow")
	var places := LeagueTableLayout.places(Rect2(0.0, 0.0, 120.0, 22.0),
		LeagueTableLayout.COMPACT, _table())
	var extra := LeagueTableHead.arrow_extra(places, false, "points", -1, false)
	assert_gte(extra, 0.0, "the arrow extra measured negative")
	var roomy := LeagueTableHead.cell(0.0, 0.0, 80.0, "PTS", "points", true, "points", 12.0,
		false, 1)
	assert_false(bool(roomy.get("arrow_below", false)),
		"a roomy heading pushed its arrow below")
	var cells := LeagueTableHead.cells(places, false, "points", false, 0.0, -1, extra)
	for item in cells:
		if bool((item as Dictionary).get("sorted", false)):
			assert_eq((item["rect"] as Rect2).size.y, LeagueTableHead.height(false) + extra,
				"the sorted heading did not get room for its arrow")
