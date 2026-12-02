extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueStartSheet.new()


func before_all() -> void:
	add_child(sheet.wizard_board)
	add_child(sheet.load_board)


func after_all() -> void:
	if is_instance_valid(sheet.wizard_board):
		sheet.wizard_board.queue_free()
	if is_instance_valid(sheet.load_board):
		sheet.load_board.queue_free()


func _wizard_view(extra: Dictionary = {}) -> Dictionary:
	var view := {"name": "Save", "competitions": ["PL"], "calendar_mode": "generated",
		"advance_mode": "fixture_days", "error": "", "touch": false, "focus": ""}
	view.merge(extra, true)
	return view


func _shown(pool: Array) -> Array:
	var out: Array = []
	for node in pool:
		if (node as Control).visible:
			out.append(node)
	return out


func test_every_wizard_choice_lands_on_its_layout_rect() -> void:
	for vp in VIEWPORTS:
		var items: Array = sheet.wizard_layout(vp, _wizard_view())
		var choices: Array = []
		for item in items:
			if str(item.get("kind", "")) == "choice" and not bool(item.get("pinned", false)):
				choices.append(item)
		var shown := _shown(sheet.wizard_board.controls("choice"))
		assert_eq(shown.size(), choices.size(), "a choice lost its Control at %s" % vp)
		for i in range(choices.size()):
			var rect: Rect2 = (choices[i] as Dictionary)["rect"]
			var panel := shown[i] as Control
			assert_eq(panel.position, rect.position, "choice %d left its rect at %s" % [i, vp])
			assert_eq(panel.size, rect.size, "choice %d lost its size at %s" % [i, vp])


func test_the_name_field_shows_its_value_and_only_carets_when_live() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view({"name": "Derby"}))
	var field := _shown(sheet.wizard_board.controls("field"))[0] as Panel
	assert_eq((field.get_node("Value") as Label).text, "Derby", "the field lost its value")
	assert_false((field.get_node("Caret") as ColorRect).visible,
		"a resting field drew a caret")
	sheet.wizard_layout(DESKTOP, _wizard_view({"name": "Derby", "focus": LeagueFieldFocus.WIZARD}))
	assert_true((field.get_node("Caret") as ColorRect).visible, "a focused field drew no caret")


func test_a_domestic_cups_switch_lands_as_a_control() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var switches := _shown(sheet.wizard_board.controls("switch"))
	assert_eq(switches.size(), 1, "the England cups switch has no Control")
	assert_true((switches[0] as Control).has_node("Track"), "the switch lost its track")
	assert_true((switches[0] as Control).has_node("Dot"), "the switch lost its knob")


func test_the_wizard_states_its_fixtures_and_advance_captions() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var labels: Array = []
	for node in _shown(sheet.wizard_board.controls("inline")):
		labels.append((node as Label).text)
	assert_true(labels.has("FIXTURES"), "the fixture-mode caption went missing")
	assert_true(labels.has("ADVANCE"), "the advance caption went missing")


func test_every_save_row_lands_on_its_layout_rect() -> void:
	var saves := [{"slug": "a", "name": "First", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off"},
		{"slug": "b", "name": "Second", "status": "complete", "current_date": "",
			"competitions": "PL,CH", "uefa": "on"}]
	for vp in VIEWPORTS:
		sheet.load_layout(vp, {"saves": saves, "touch": vp == PHONE})
		var rows := _shown(sheet.load_board.controls("save_row"))
		assert_eq(rows.size(), saves.size(), "a save row lost its Control at %s" % vp)
		var deletes := _shown(sheet.load_board.controls("delete"))
		assert_eq(deletes.size(), saves.size(), "a delete door lost its Control at %s" % vp)


func test_an_empty_load_sheet_names_the_menu() -> void:
	sheet.load_layout(DESKTOP, {"saves": [], "touch": false})
	var labels: Array = []
	for node in _shown(sheet.load_board.controls("inline")):
		labels.append((node as Label).text)
	var found := false
	for text in labels:
		if str(text).begins_with("No saves yet"):
			found = true
	assert_true(found, "the empty Load sheet lost its hint")


func test_the_layer_follows_the_last_layout() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	assert_is(sheet.start_layer(), sheet.wizard_board, "the wizard did not publish its board")
	sheet.load_layout(DESKTOP, {"saves": [], "touch": false})
	assert_is(sheet.start_layer(), sheet.load_board, "the load sheet did not publish its board")


func test_the_scrolling_board_leaves_the_pinned_tail_to_the_strip() -> void:
	for vp in [Vector2(1280, 720), Vector2(960, 540), Vector2(913, 411)]:
		var items: Array = sheet.wizard_layout(vp, _wizard_view())
		var pinned: Array = []
		for item in items:
			if bool(item.get("pinned", false)):
				pinned.append(item["rect"])
		assert_gte(pinned.size(), 2, "the wizard pinned no door at %s" % vp)
		for node in _painted(sheet.wizard_board):
			for rect in pinned:
				assert_false((node as Control).position.is_equal_approx((rect as Rect2).position),
					"%s rode the scroll at %s" % [(node as Control).name, vp])


func test_the_pinned_tail_band_stays_out_of_the_scrolling_board() -> void:
	var vp := Vector2(1280, 720)
	var items: Array = sheet.wizard_layout(vp, _wizard_view())
	assert_gte(LeagueStartSheet.bar_of(items), LeagueStartSheet.bar_h(false) * 2.0,
		"the 720-unit wizard kept its fixture rows in the scroll")
	assert_eq(_shown(sheet.wizard_board._buttons).size(), 0,
		"the scrolling board painted CREATE SEASON beside the pinned bar")
	var pinned: Array = []
	for item in items:
		if bool(item.get("pinned", false)):
			pinned.append(item)
	var strip := PinnedStrip.new()
	add_child(strip)
	strip.size = vp
	strip.settle(pinned, vp)
	await get_tree().process_frame
	var bars := 0
	for node in strip._doors:
		if (node as Control).visible:
			bars += 1
	assert_eq(bars, pinned.size(), "the strip painted %d of %d pinned rows" % [bars, pinned.size()])
	strip.queue_free()


func _painted(board: StartBoard) -> Array:
	var out: Array = []
	for pool in [board._countries, board._country_rules, board._captions, board._fields,
			board._choices, board._buttons, board._switches, board._inline]:
		for node in pool:
			if (node as Control).visible:
				out.append(node)
	return out


func test_a_centered_label_stays_inside_its_rect() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var shown := _shown(sheet.wizard_board.controls("choice"))
	assert_true(not shown.is_empty(), "the wizard laid out no choice")
	for node in shown:
		var panel := node as Panel
		var rect := Rect2(panel.position, panel.size)
		var label := panel.get_node("Text") as Label
		var width := UiTheme.bold().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
			-1, label.get_theme_font_size("font_size")).x
		var ink := Rect2(panel.position + label.position, Vector2(width, label.size.y))
		assert_true(ink.size.x <= rect.size.x + 1.0,
			"a choice label ran wider than its control")
		assert_gte(ink.position.x, rect.position.x - 1.0,
			"a centered choice label started left of its control")
		assert_lte(ink.end.x, rect.end.x + 1.0,
			"a centered choice label ran off its control")


func _label_ink(label: Label, origin: Vector2) -> Rect2:
	var width := UiTheme.bold().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, label.get_theme_font_size("font_size")).x
	return Rect2(origin + label.position, Vector2(width, label.size.y))


func test_the_name_caption_sits_on_its_own_line_above_the_field() -> void:
	for vp in VIEWPORTS:
		sheet.wizard_layout(vp, _wizard_view())
		var field := _shown(sheet.wizard_board._fields)[0] as Panel
		var caption := _label_ink(field.get_node("Caption") as Label, field.position)
		assert_eq((field.get_node("Caption") as Label).text, "SAVE NAME",
			"the field lost its caption at %s" % vp)
		assert_lte(caption.end.y, field.position.y,
			"the name caption ran into its field at %s" % vp)
		var leagues := _shown(sheet.wizard_board._captions)[0] as Label
		var leagues_ink := _label_ink(leagues, Vector2.ZERO)
		assert_false(caption.intersects(leagues_ink),
			"the name caption stacked on the LEAGUES heading at %s" % vp)
		var england := _shown(sheet.wizard_board._countries)[0] as Label
		var england_ink := _label_ink(england, Vector2.ZERO)
		assert_false(caption.intersects(england_ink),
			"the name caption stacked on the ENGLAND heading at %s" % vp)
