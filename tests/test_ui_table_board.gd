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


func test_a_sortable_header_reads_gold_over_its_rule_and_the_rest_dim() -> void:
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
		UiTheme.color(&"dim"), "an unsorted header left its dim ink")
	assert_false((plain.get_node("Rule") as ColorRect).visible,
		"an unsorted header kept a sort rule")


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
