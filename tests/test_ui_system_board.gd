extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueSystemSheet.new()


func before_all() -> void:
	add_child(sheet.board)


func after_all() -> void:
	if is_instance_valid(sheet.board):
		sheet.board.queue_free()


func _view(extra: Dictionary = {}) -> Dictionary:
	var view := {"naming": false, "save_name": "", "advance_mode": "fixture_days",
		"name": "My League", "date": "2026-09-05", "touch": false, "focus": ""}
	view.merge(extra, true)
	return view


func _open(vp: Vector2, payload: Dictionary) -> Array:
	sheet.board.size = vp
	return sheet.layout(vp, payload)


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
		var items := _open(vp, _view())
		var rows := _of_kind(items, "row")
		var shown := _shown(sheet.board._rows)
		assert_eq(rows.size(), 6, "the System sheet lost an action at %s" % vp)
		assert_eq(shown.size(), rows.size(), "an action row lost its Control at %s" % vp)
		for i in range(rows.size()):
			var rect: Rect2 = (rows[i] as Dictionary)["rect"]
			var node := shown[i] as Control
			assert_eq(node.position, rect.position, "row %d left its rect at %s" % [i, vp])
			assert_eq(node.size, rect.size, "row %d lost its size at %s" % [i, vp])


func test_a_row_reads_its_action_and_hint() -> void:
	var items := _open(DESKTOP, _view())
	var row: Dictionary = _of_kind(items, "row")[0]
	var panel := _shown(sheet.board._rows)[0] as Panel
	assert_eq((panel.get_node("Label") as Label).text, str(row["label"]),
		"the row lost its action label")
	assert_eq((panel.get_node("Hint") as Label).text, str(row["hint"]),
		"the row lost its hint")
	assert_eq((panel.get_node("Label") as Label).get_theme_font_size("font_size"),
		ChromeDensity.read_size(SystemBoard.ROW_LABEL_SIZE), "the row lost its readable label")
	var style := panel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(style.bg_color, UiTheme.color(&"panel"), "the row left its panel ground")


func test_the_advance_row_names_the_next_mode() -> void:
	for mode in ["fixture_days", "every_day"]:
		var items := _open(DESKTOP, _view({"advance_mode": mode}))
		var advance: Dictionary = {}
		for item in _of_kind(items, "row"):
			if str(item["id"]) == "sys:advance":
				advance = item
		var expected := "FIXTURE DAYS" if mode == "fixture_days" else "EVERY DAY"
		assert_eq(str(advance["label"]), "ADVANCE: " + expected,
			"the advance row reads another mode")
		var panel := _shown(sheet.board._rows)[5] as Panel
		assert_true((panel.get_node("Hint") as Label).text.contains("click"),
			"a desktop advance row lost its pointer hint")


func test_a_naming_sheet_reads_its_field_and_doors() -> void:
	var items := _open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	assert_eq(_of_kind(items, "field").size(), 1, "SAVE AS drew no field")
	var doors := _of_kind(items, "button")
	assert_eq(doors.size(), 3, "SAVE AS lost a door")
	assert_true(sheet.board._field.visible, "the field stayed hidden")
	assert_eq(sheet.board._value.text, "My copy", "the field lost the suggested name")
	assert_eq(sheet.board._caption.text, "SAVE NAME", "the field lost its caption")
	assert_eq(_shown(sheet.board._doors).size(), 2, "a door lost its Control")
	var save := _shown(sheet.board._doors)[0] as Panel
	var cancel := _shown(sheet.board._doors)[1] as Panel
	assert_eq((save.get_node("Text") as Label).text, "SAVE", "SAVE lost its label")
	assert_eq((cancel.get_node("Text") as Label).text, "CANCEL", "CANCEL lost its label")
	var lit := save.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(lit.bg_color, UiTheme.color(&"gold"), "the primary door left its gold")
	var dim := cancel.get_theme_stylebox("panel") as StyleBoxFlat
	assert_eq(dim.bg_color, UiTheme.color(&"panel_light"), "CANCEL left its panel")


func test_the_caret_only_shows_while_the_field_holds_focus() -> void:
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	assert_false(sheet.board._caret.visible, "a resting field drew a caret")
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy",
		"focus": LeagueFieldFocus.SYSTEM}))
	assert_true(sheet.board._caret.visible, "a focused field drew no caret")
	assert_gte(sheet.board._caret.size.y, 1.0, "the caret collapsed to nothing")
	_open(DESKTOP, _view({"naming": true}))
	assert_false(sheet.board._caret.visible, "the caret outlived the focus")


func test_the_board_keeps_its_status_and_error_off_the_rows() -> void:
	var items := _open(DESKTOP, _view({"naming": true}))
	var top: float = 9999.0
	for item in items:
		if str(item.get("kind", "")) == "row":
			top = minf(top, (item["rect"] as Rect2).position.y)
	assert_gt(top, LeagueSystemSheet.HEADER + 26.0,
		"a naming sheet did not leave room for its status line")


func test_a_second_layout_reuses_the_pool() -> void:
	_open(DESKTOP, _view({"naming": true, "save_name": "My copy"}))
	var nodes: int = sheet.board.get_child_count()
	_open(DESKTOP, _view())
	assert_eq(sheet.board.get_child_count(), nodes, "a second layout minted new Controls")
	assert_false(sheet.board._field.visible, "a naming-free sheet kept its field")
	assert_false(sheet.board._caption.visible, "a naming-free sheet kept its caption")
	assert_eq(_shown(sheet.board._doors).size(), 0, "a naming-free sheet kept a door")


func test_the_board_stays_inside_both_viewports() -> void:
	for vp in VIEWPORTS:
		_open(vp, _view({"naming": true, "save_name": "My copy"}))
		var controls: Array = []
		controls.append_array(_shown(sheet.board._rows))
		controls.append_array(_shown(sheet.board._doors))
		controls.append(sheet.board._field)
		for node in controls:
			var rect: Rect2 = (node as Control).get_rect()
			assert_true(rect.position.x >= 0.0 and rect.end.x <= vp.x + 0.5,
				"a Control crossed the viewport edge at %s: %s" % [vp, rect])
