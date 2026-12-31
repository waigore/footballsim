extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const VIEWPORTS := [DESKTOP, PHONE]

var sheet := LeagueStartSheet.new()
var load_sheet := LeagueLoadSheet.new()


func before_all() -> void:
	add_child(sheet.wizard_board)
	add_child(load_sheet.board)


func after_all() -> void:
	if is_instance_valid(sheet.wizard_board):
		sheet.wizard_board.queue_free()
	if is_instance_valid(load_sheet.board):
		load_sheet.board.queue_free()


func _wizard_view(extra: Dictionary = {}) -> Dictionary:
	var view := {"name": "Save", "competitions": ["PL"], "calendar_mode": "generated",
		"error": "", "touch": false, "focus": ""}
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


func test_every_cups_tick_lands_as_a_control() -> void:
	var items: Array = sheet.wizard_layout(DESKTOP, _wizard_view())
	var ticks := _shown(sheet.wizard_board.controls("tick"))
	assert_eq(ticks.size(), LeagueTiers.countries().size(),
		"a nation lost its cups tick Control")
	var index := 0
	for item in items:
		if str(item.get("kind", "")) != "tick":
			continue
		var tick := ticks[index] as TickButton
		assert_true(tick.has_node("Box"), "the tick lost its box")
		assert_eq((tick.get_node("Text") as Label).text, str(item.get("label", "")),
			"a cups tick lost its count label")
		assert_eq((tick.get_node("Text") as Label).text_overrun_behavior,
			TextServer.OVERRUN_TRIM_ELLIPSIS, "the tick label stopped ellipsizing")
		assert_eq((tick.get_node("Reason") as Label).text_overrun_behavior,
			TextServer.OVERRUN_TRIM_ELLIPSIS, "the tick reason stopped ellipsizing")
		index += 1
	assert_eq(index, ticks.size(), "a cups tick item left the layout")


func test_a_nations_floor_lands_as_a_select_control() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var selects := _shown(sheet.wizard_board.controls("floor"))
	assert_eq(selects.size(), LeagueTiers.countries().size(),
		"a nation lost its floor select Control")
	var england := selects[0] as FloorSelect
	assert_eq(england.value(), "1 LEAGUE · PREMIER LEAGUE",
		"the floor control does not print what its floor buys")
	assert_true(england.has_node("Row/Value"), "the select lost its value label")
	assert_true(england.has_node("Row/Caret"), "the select lost its caret")


func test_a_control_answers_the_rect_it_paints() -> void:
	for vp in VIEWPORTS:
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": vp == PHONE}))
		for kind in ["nation", "floor", "tick"]:
			var nodes := _shown(sheet.wizard_board.controls(kind))
			var index := 0
			for item in items:
				if str(item.get("kind", "")) != kind:
					continue
				var rect: Rect2 = item["rect"]
				var node := nodes[index] as Control
				assert_true(node.position.is_equal_approx(rect.position),
					"%s %d left its rect at %s" % [kind, index, vp])
				assert_true(node.size.is_equal_approx(rect.size),
					"%s %d lost its size at %s" % [kind, index, vp])
				index += 1


func test_a_choice_label_sits_on_the_row_baseline() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var shown := _shown(sheet.wizard_board.controls("choice"))
	assert_true(not shown.is_empty(), "the wizard laid out no choice")
	var bold := UiTheme.bold()
	for node in shown:
		var panel := node as Panel
		var label := panel.get_node("Text") as Label
		var base := label.position.y + ChromeRhythm.ascent(bold, StartBoard.CHOICE_SIZE)
		var want := ChromeRhythm.row_baseline(panel.size.y, bold, StartBoard.CHOICE_SIZE)
		assert_lte(absf(base - want), 0.51,
			"choice %s left the row baseline" % label.text)


func test_the_wizard_states_its_fixtures_caption() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var labels: Array = []
	for node in _shown(sheet.wizard_board.controls("inline")):
		labels.append((node as Label).text)
	assert_true(labels.has("FIXTURES"), "the fixture-mode caption went missing")
	assert_false(labels.has("ADVANCE"), "the retired advance caption still shows")


func test_every_save_row_lands_on_its_layout_rect() -> void:
	var saves := [{"slug": "a", "name": "First", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off"},
		{"slug": "b", "name": "Second", "status": "complete", "current_date": "",
			"competitions": "PL,CH", "uefa": "on"}]
	for vp in VIEWPORTS:
		load_sheet.load_layout(vp, {"saves": saves, "touch": vp == PHONE})
		var rows := _shown(load_sheet.board.controls("save_row"))
		assert_eq(rows.size(), saves.size(), "a save row lost its Control at %s" % vp)
		var deletes := _shown(load_sheet.board.controls("delete"))
		assert_eq(deletes.size(), saves.size(), "a delete door lost its Control at %s" % vp)


func test_a_save_row_carries_the_short_badge_and_its_last_play() -> void:
	var now := int(Time.get_unix_time_from_system())
	var saves := [
		{"slug": "a", "name": "First", "status": "in_progress", "current_date": "2026-09-05",
			"competitions": "PL,CH,L1", "uefa": "off", "modified": now - 20,
			"saved_at": Time.get_datetime_string_from_unix_time(now - 7200)},
		{"slug": "b", "name": "Second", "status": "complete", "current_date": "2026-07-07",
			"competitions": "PL", "uefa": "on", "modified": now - 30,
			"saved_at": Time.get_datetime_string_from_unix_time(now - 10)}]
	load_sheet.load_layout(DESKTOP, {"saves": saves, "touch": false, "current": "b"})
	var rows := _shown(load_sheet.board.controls("save_row"))
	assert_eq(rows.size(), 2, "the load sheet lost a save row")
	var first := (rows[0] as Control).get_node("Line") as Label
	assert_true(first.text.contains("PL+CH+L1"), "the row lost its short league badge: " + first.text)
	assert_true(first.text.contains("2H AGO"), "the row ignored the save stamp: " + first.text)
	assert_false(first.text.contains("PREMIER LEAGUE"), "the row kept the full league name: " + first.text)
	var second := (rows[1] as Control).get_node("Line") as Label
	assert_true(second.text.contains("CURRENT"), "the open save carries no mark: " + second.text)
	assert_true(second.text.contains("PL+UCL+UEL+UECL"),
		"the uefa ids left the badge: " + second.text)

func test_the_league_badge_names_the_active_set() -> void:
	assert_eq(LeagueLoadSheet.league_badges("PL"), "PL", "a single league lost its badge")
	assert_eq(LeagueLoadSheet.league_badges(""), "PL", "an empty badge lost its fallback")
	assert_eq(LeagueLoadSheet.league_badges("PL,LL"), "PL+LL", "two leagues lost their join")
	assert_eq(LeagueLoadSheet.league_badges("BL,BL2"), "BL+BL2", "the second tier lost its badge")
	assert_eq(LeagueLoadSheet.league_badges("PL", "on"), "PL+UCL+UEL+UECL",
		"the uefa toggle did not append its ids")
	assert_eq(LeagueLoadSheet.league_badges("PL,CH,L1,L2,NL"), "PL+CH+L1+L2+NL",
		"a pyramid lost its id list")


func test_a_save_stamp_beats_the_file_clock() -> void:
	var stamp := Time.get_datetime_string_from_unix_time(1800000000)
	assert_eq(LeagueLoadSheet.stamp_epoch(stamp, 42), 1800000000,
		"a save stamp did not parse back to its unix time")
	assert_eq(LeagueLoadSheet.stamp_epoch("", 42), 42, "an empty stamp did not fall back")
	assert_eq(LeagueLoadSheet.stamp_epoch("2026-12", 42), 42,
		"a broken stamp did not fall back to the file clock")


func test_the_last_played_label_counts_back_from_now() -> void:
	var now := 1800000000
	assert_eq(LeagueLoadSheet.ago_label(now - 10, now), "JUST NOW", "a fresh save lost its clock")
	assert_eq(LeagueLoadSheet.ago_label(now - 300, now), "5M AGO", "minutes did not count")
	assert_eq(LeagueLoadSheet.ago_label(now - 7200, now), "2H AGO", "hours did not count")
	assert_eq(LeagueLoadSheet.ago_label(now - 90000, now), "1D AGO", "days did not count")
	assert_eq(LeagueLoadSheet.ago_label(now - 900000, now), "", "a week-old save kept a clock")
	assert_eq(LeagueLoadSheet.ago_label(0, now), "JUST NOW", "a save with no stamp lost its label")


func test_an_empty_load_sheet_names_the_menu() -> void:
	load_sheet.load_layout(DESKTOP, {"saves": [], "touch": false})
	var labels: Array = []
	for node in _shown(load_sheet.board.controls("inline")):
		labels.append((node as Label).text)
	var found := false
	for text in labels:
		if str(text).begins_with("No saves yet"):
			found = true
	assert_true(found, "the empty Load sheet lost its hint")


func test_the_layer_follows_the_last_layout() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	assert_is(sheet.start_layer(), sheet.wizard_board, "the wizard did not publish its board")
	load_sheet.load_layout(DESKTOP, {"saves": [], "touch": false})
	assert_is(load_sheet.start_layer(), load_sheet.board, "the load sheet did not publish its board")


func test_the_scrolling_board_leaves_the_pinned_tail_to_the_strip() -> void:
	for vp in [Vector2(913, 411), Vector2(640, 360)]:
		var items: Array = sheet.wizard_layout(vp, _wizard_view())
		var tail: Array = []
		for item in items:
			if bool(item.get("pinned", false)):
				tail.append(str((item as Dictionary).get("label", "")))
		assert_gte(tail.size(), 2, "the wizard pinned no door at %s" % vp)
		for node in _painted(sheet.wizard_board):
			var text := ""
			if node.has_node("Text"):
				text = (node.get_node("Text") as Label).text
			elif node is Label:
				text = (node as Label).text
			assert_false(tail.has(text), "%s rode the scroll at %s" % [text, vp])


func test_the_custom_clubs_cue_renders_as_controls() -> void:
	var view := _wizard_view({"custom_club_count": 2, "placement_count": 1})
	var items: Array = sheet.wizard_layout(DESKTOP, view)
	var cue_item := {}
	var place_item := {}
	for item in items:
		if str(item.get("kind", "")) == "cue":
			cue_item = item
		elif str(item.get("id", "")) == "wplace":
			place_item = item
	assert_false(cue_item.is_empty(), "the wizard laid out no cue row")
	assert_false(place_item.is_empty(), "the wizard laid out no cue action")
	var cues := _shown(sheet.wizard_board.controls("cue"))
	assert_eq(cues.size(), 1, "the cue row did not paint one Control")
	var panel := cues[0] as Panel
	assert_eq(panel.position, (cue_item["rect"] as Rect2).position, "the cue panel left its rect")
	assert_eq(panel.size, (cue_item["rect"] as Rect2).size, "the cue panel lost its size")
	assert_false((panel.get_node("Caption") as Label).visible,
		"the wide cue drew a second caption line")
	assert_eq((panel.get_node("Value") as Label).text,
		"CUSTOM CLUBS · 2 SAVED · 1 PLACED · Custom clubs can only be placed in Full leagues.",
		"the cue panel lost its counts")
	var action := _button_named("EDIT SWAPS")
	assert_not_null(action, "the cue action did not land as a button Control")
	assert_eq(action.position, (place_item["rect"] as Rect2).position,
		"the cue action left its rect")
	assert_eq(action.size, (place_item["rect"] as Rect2).size, "the cue action lost its size")
	var compact := Vector2(400, 820)
	var phone_view := _wizard_view({"custom_club_count": 2, "placement_count": 1, "touch": true})
	sheet.wizard_layout(compact, phone_view)
	var stacked := _shown(sheet.wizard_board.controls("cue"))
	assert_eq(stacked.size(), 1, "the compact cue lost its Control")
	var card := stacked[0] as Panel
	var caption := card.get_node("Caption") as Label
	assert_true(caption.visible, "the compact cue hid its caption")
	assert_eq(caption.text, "CUSTOM CLUBS", "the compact cue lost its caption")
	assert_eq((card.get_node("Value") as Label).text,
		"2 SAVED · 1 PLACED · Full leagues only.",
		"the compact cue lost its counts")
	var compact_action := _button_named("EDIT SWAPS")
	assert_not_null(compact_action, "the compact cue action painted no Control")
	assert_gte(compact_action.size.y, 44.0, "the compact cue action is under a finger")
	assert_true(Rect2(card.position, card.size).encloses(Rect2(compact_action.position,
		compact_action.size)), "the compact cue action spilled out of its card")
	var empty_view := _wizard_view({"custom_club_count": 2, "competitions": []})
	sheet.wizard_layout(DESKTOP, empty_view)
	var off := _button_named("PLACE CLUBS")
	assert_not_null(off, "the disabled cue action painted no Control")
	var ink := (off.get_node("Text") as Label).get_theme_color("font_color")
	assert_lt(ink.a, 0.9, "a disabled cue action painted at full strength")


func _button_named(text: String) -> Panel:
	for node in _shown(sheet.wizard_board.controls("button")):
		var panel := node as Panel
		var label := panel.get_node("Text") as Label
		if label.text == text:
			return panel
	return null


func test_the_pinned_tail_band_stays_out_of_the_scrolling_board() -> void:
	var vp := Vector2(913, 411)
	var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": true}))
	assert_eq(_shown(sheet.wizard_board._buttons).size(), 0,
		"the scrolling board painted CREATE SEASON beside the header")
	var pinned: Array = []
	var ids: Array = []
	for item in items:
		if bool(item.get("pinned", false)):
			pinned.append(item)
			ids.append(str(item.get("id", "")))
	assert_eq(ids, ["create", "back"], "the wizard pins more than its two header doors")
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
			board._choices, board._buttons, board._switches, board.controls("inline")]:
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


func _ink(label: Label) -> Rect2:
	var width := UiTheme.bold().get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT,
		-1, label.get_theme_font_size("font_size")).x
	return Rect2(label.position, Vector2(width, label.size.y))


func test_the_wide_wizard_places_two_nation_rows_per_line() -> void:
	for vp in [Vector2(1600, 900), Vector2(1649, 900), Vector2(1280, 720)]:
		var items: Array = sheet.wizard_layout(vp, _wizard_view())
		var xs := _nation_xs(items)
		assert_eq(xs.size(), 2, "the wide wizard did not keep two nation columns at %s" % vp)
		var row_w: float = LeagueWizardNationsMetrics.row_width(
			LeagueStartSheet.form_width(vp), xs.size())
		assert_almost_eq(row_w, ResponsiveGrid.cell_width(
			LeagueStartSheet.form_width(vp), xs.size()), 0.01,
			"a wide nation cell left the shared helper at %s" % vp)
		var last_x: float = float(xs[xs.size() - 1])
		assert_almost_eq(last_x + row_w, vp.x - 24.0, 0.01,
			"the wide nation grid stopped short of the right margin at %s" % vp)
		for item in items:
			if str(item.get("kind", "")) in ["nation", "floor", "tick"]:
				var rect: Rect2 = (item as Dictionary)["rect"]
				assert_lte(rect.end.x, vp.x - 24.0 + 0.01,
					"%s ran past the right margin at %s" % [str(item.get("id", "")), vp])
	for vp in [Vector2(913, 411), Vector2(640, 360), Vector2(411, 914)]:
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": true}))
		assert_eq(_nation_xs(items).size(), 1,
			"the phone wizard did not keep one nation column at %s" % vp)


func _nation_xs(items: Array) -> Array:
	var xs: Array = []
	for item in items:
		if str(item.get("kind", "")) != "nation":
			continue
		var x: float = (item["rect"] as Rect2).position.x
		if not xs.has(x):
			xs.append(x)
	return xs


func test_the_nation_grid_columns_follow_the_viewport_breakpoint() -> void:
	var groups := LeagueWizardNations.nation_groups({})
	var name_w := LeagueWizardNationsMetrics.name_column(groups, false, false)
	assert_lte(name_w, LeagueWizardNationsMetrics.NAME_MAX,
		"the nation name column outgrew its design-unit cap")
	assert_gte(name_w, LeagueWizardNationsMetrics.NAME_MIN,
		"the nation name column fell under its floor")
	for entry in [[Vector2(1600, 900), 2], [Vector2(1649, 900), 2],
			[Vector2(1280, 720), 2], [Vector2(1024, 600), 2],
			[Vector2(1000, 600), 2], [Vector2(999, 600), 1],
			[Vector2(913, 411), 1], [Vector2(640, 360), 1], [Vector2(411, 914), 1]]:
		var vp: Vector2 = entry[0]
		var usable := LeagueStartSheet.form_width(vp)
		var expected: int = int(entry[1])
		var cols: int = LeagueWizardNationsMetrics.columns(usable)
		assert_eq(cols, expected, "New League chose the wrong columns at %s" % vp)
		assert_eq(ResponsiveGrid.columns(usable, LeagueWizardNationsMetrics.NATION_COL_MIN,
			LeagueWizardNationsMetrics.ROW_MAX_COLS), expected,
			"the shared helper disagreed with New League at %s" % vp)
		assert_eq(LeagueWizardNationsMetrics.row_cols(usable), cols,
			"the nation metrics disagreed with the helper at %s" % vp)
		assert_almost_eq(LeagueWizardNationsMetrics.row_width(usable, cols),
			ResponsiveGrid.cell_width(usable, cols), 0.01,
			"the nation cell width disagreed with the helper at %s" % vp)
	var items: Array = sheet.wizard_layout(Vector2(1649, 900), _wizard_view())
	var spain := _item_rect(items, "wcups:Spain")
	assert_almost_eq(spain.size.x, LeagueWizardNationsMetrics.CUPS_W, 0.01,
		"the cups tick left its fixed design-unit budget")
	assert_eq(_nation_xs(items).size(), 2, "the wide nation grid lost its second column")


func test_nation_and_floor_labels_ellipsize_instead_of_clipping() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var names := _shown(sheet.wizard_board.controls("nation"))
	assert_true(not names.is_empty(), "the wizard laid out no nation names")
	var first := names[0] as NationLabel
	assert_true(first != null, "a nation name is not a NationLabel")
	assert_eq((first.get_node("Text") as Label).text_overrun_behavior,
		TextServer.OVERRUN_TRIM_ELLIPSIS, "a nation name clips without an ellipsis")
	var floors := _shown(sheet.wizard_board.controls("floor"))
	var value := (floors[0] as FloorSelect).get_node("Row/Value") as Label
	assert_eq(value.text_overrun_behavior, TextServer.OVERRUN_TRIM_ELLIPSIS,
		"a floor select clips without an ellipsis")


func test_the_wizard_names_its_nations_with_flags_and_drops_to_codes_when_narrow() -> void:
	var wide: Array = sheet.wizard_layout(DESKTOP, _wizard_view())
	var item := _item_by_id(wide, "wname:Netherlands")
	assert_eq(str(item.get("label", "")), "NETHERLANDS", "a wide nation lost its full name")
	assert_false(bool(item.get("compact", true)), "a wide nation dropped to its code")
	assert_not_null(item.get("flag"), "a wide nation lost its flag")
	var node := sheet.wizard_board.controls("nation")[4] as NationLabel
	var flag := node.get_node("Flag") as TextureRect
	var text := node.get_node("Text") as Label
	assert_true(flag.visible, "a nation label hid its flag")
	assert_eq(text.text, "NETHERLANDS", "a nation label painted the wrong name")
	assert_almost_eq(text.position.x, flag.size.x + NationLabel.FLAG_GAP, 0.01,
		"the name did not clear the flag")
	assert_almost_eq(flag.position.x, 0.0, 0.01, "the flag did not sit at the row start")
	var narrow: Array = sheet.wizard_layout(Vector2(411, 914),
		_wizard_view({"touch": true}))
	var compact := _item_by_id(narrow, "wname:Netherlands")
	assert_eq(str(compact.get("label", "")), "NED",
		"a narrow nation did not drop to its code")
	assert_true(bool(compact.get("compact", false)), "a narrow nation was not marked compact")
	assert_not_null(compact.get("flag"), "a narrow nation lost its flag")
	var narrow_node := sheet.wizard_board.controls("nation")[4] as NationLabel
	assert_eq((narrow_node.get_node("Text") as Label).text, "NED",
		"a narrow nation label painted the wrong code")


func test_the_narrow_wizard_keeps_one_nation_column() -> void:
	for vp in VIEWPORTS:
		if vp == DESKTOP:
			continue
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": true}))
		var xs: Array = []
		for item in items:
			if str(item.get("kind", "")) != "nation":
				continue
			var x: float = (item["rect"] as Rect2).position.x
			if not xs.has(x):
				xs.append(x)
		assert_eq(xs.size(), 1, "the narrow wizard split its nation rows at %s" % vp)


func test_the_league_heading_and_the_first_country_never_share_pixels() -> void:
	for vp in VIEWPORTS:
		sheet.wizard_layout(vp, _wizard_view({"touch": vp == PHONE}))
		var head := _shown(sheet.wizard_board._captions)[0] as Label
		var region := _shown(sheet.wizard_board.controls("region_head"))[0] as LeagueRegionHead
		var first := region.get_node("Label") as Label
		assert_eq(head.text, "FULL SIMULATION",
			"the full simulation caption went missing at %s" % vp)
		assert_eq(first.text, "EUROPE", "the region header went missing at %s" % vp)
		var head_ink := _ink(head)
		var first_ink := Rect2(region.position + first.position,
			Vector2(UiTheme.bold().get_string_size(first.text, HORIZONTAL_ALIGNMENT_LEFT,
				-1, first.get_theme_font_size("font_size")).x, first.size.y))
		assert_false(head_ink.intersects(first_ink),
			"COMPETITIONS stacked on EUROPE at %s" % vp)
		assert_lt(head_ink.end.y, first_ink.position.y,
			"COMPETITIONS and EUROPE shared a line at %s" % vp)


func test_region_headers_paint_chevron_summary_and_a_full_width_rule() -> void:
	var items: Array = sheet.wizard_layout(DESKTOP, _wizard_view({
		"uefa": true, "regions_closed": ["south_america", "asia_oceania"]}))
	var heads := _shown(sheet.wizard_board.controls("region_head"))
	assert_eq(heads.size(), 3, "the wizard painted the wrong number of region headers")
	var europe := heads[0] as LeagueRegionHead
	assert_eq(europe.label, "EUROPE", "Europe's header lost its label")
	assert_eq(europe.summary, "1/19 FULL · UEFA FULL",
		"Europe's header lost its live summary")
	assert_true(europe.expanded, "the active region header read collapsed")
	assert_eq((europe.get_node("Chevron") as Label).text, "▾", "the expanded chevron is wrong")
	assert_eq(europe.position, _item_rect(items, "wfold:europe").position,
		"Europe's header left its layout rect")
	assert_eq(europe.size, _item_rect(items, "wfold:europe").size,
		"Europe's header lost its layout size")
	var south := heads[1] as LeagueRegionHead
	assert_eq(south.summary, "0/6 FULL · CONMEBOL FAST",
		"South America's header summary is wrong")
	assert_false(south.expanded, "the inactive region header read expanded")
	assert_eq((south.get_node("Chevron") as Label).text, "▸", "the collapsed chevron is wrong")
	assert_eq((heads[2] as LeagueRegionHead).summary, "0/3 FULL · AFC FAST",
		"Asia-Oceania's header summary is wrong")
	var rule := europe.get_node("Rule") as ColorRect
	assert_eq(rule.position, Vector2(0.0, europe.size.y + 4.0),
		"the region hairline left its 4-unit drop")
	assert_eq(rule.size, Vector2(LeagueStartSheet.form_width(DESKTOP), 1.0),
		"the region hairline stopped short of the form width")
	var label := europe.get_node("Label") as Label
	var summary := europe.get_node("Summary") as Label
	assert_true(summary.visible, "Europe's summary label is hidden")
	assert_eq(summary.text, "1/19 FULL · UEFA FULL", "Europe's painted summary is wrong")
	assert_gte(summary.position.x, label.position.x + label.size.x + 8.0 - 0.01,
		"Europe's summary sits less than 8 units from its label")
	assert_lte(summary.position.x + summary.size.x, europe.size.x + 0.01,
		"Europe's summary ran past its header lane")


func test_a_narrow_region_header_shortens_the_label_before_the_summary() -> void:
	var head := LeagueRegionHead.new()
	add_child(head)
	head.setup("ASIA-OCEANIA PACIFIC", "19/19 · UEFA", true)
	head.settle(Rect2(24.0, 0.0, 120.0, 34.0), 300.0)
	var label := head.get_node("Label") as Label
	var summary := head.get_node("Summary") as Label
	assert_ne(label.text, "ASIA-OCEANIA PACIFIC", "a long region label did not shorten")
	assert_true(label.text.ends_with("…"), "a shortened region label has no ellipsis")
	assert_true(summary.visible, "the summary vanished when the label shortened")
	assert_eq(summary.text, "19/19 · UEFA", "the summary lost its text")
	assert_gte(summary.position.x, label.position.x + label.size.x + 8.0 - 0.01,
		"the summary crowded the shortened label")
	assert_lte(summary.position.x + summary.size.x, 120.0 + 0.01,
		"the summary ran past its header lane")
	head.queue_free()


func test_the_fixtures_caption_clears_its_chips() -> void:
	for vp in VIEWPORTS:
		var items: Array = sheet.wizard_layout(vp, _wizard_view({"touch": vp == PHONE}))
		var caption := Rect2()
		var rows: Array = items.duplicate()
		rows.append_array(sheet.wizard_board.extras)
		for row in rows:
			var label := str((row as Dictionary).get("label", ""))
			if label == "FIXTURES" \
					and str((row as Dictionary).get("kind", "")) in ["inline", "caption"]:
				caption = (row as Dictionary)["rect"]
		var chips: Array = []
		for item in items:
			if str(item.get("id", "")).begins_with("mode:"):
				chips.append(item)
		assert_eq(chips.size(), 2, "the wizard lost a fixture chip at %s" % vp)
		assert_true(caption.size.y > 0.0, "the FIXTURES caption went missing at %s" % vp)
		for item in chips:
			var hit: Rect2 = (item as Dictionary)["rect"]
			assert_lte(caption.end.y, hit.position.y,
				"FIXTURES ran into %s at %s" % [str(item.get("id", "")), vp])


func test_the_load_grid_spans_every_viewport_and_new_league_uses_the_usable_width() -> void:
	var saves := [{"slug": "a", "name": "First", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off"}]
	for spec in [[DESKTOP, false], [Vector2(1280, 720), false], [PHONE, true],
			[Vector2(560, 820), true], [Vector2(400, 820), true]]:
		var vp: Vector2 = spec[0]
		var touch: bool = spec[1]
		load_sheet.load_layout(vp, {"saves": saves, "touch": touch})
		var grid := ResponsiveGrid.layout(vp)
		var row: Rect2 = (load_sheet.board.controls("save_row")[0] as Control).get_rect()
		assert_almost_eq(row.position.x, 24.0, 0.01, "a load row left its left margin at %s" % vp)
		assert_almost_eq(row.size.x, float(grid["cell_w"]), 0.01,
			"a load row left its grid cell at %s" % vp)
		assert_almost_eq(LeagueLoadSheet.load_width(vp), maxf(vp.x - 48.0, 1.0), 0.01,
			"the load width left the usable width at %s" % vp)
		var delete := load_sheet.board.controls("delete")[0] as Control
		assert_lte(delete.get_rect().end.x, row.end.x, "the delete door ran past its save row at %s" % vp)
		assert_gte(delete.position.x, row.end.x - 100.0, "the delete door left its save row at %s" % vp)
	assert_eq(LeagueStartSheet.form_width(DESKTOP), 1552.0,
		"New League did not span the desktop width")
	assert_eq(LeagueStartSheet.form_width(Vector2(1280, 720)), 1232.0,
		"New League did not span the tablet width")
	assert_eq(LeagueStartSheet.form_width(PHONE), 865.0,
		"New League did not span the phone width")
	assert_eq(LeagueStartSheet.form_width(Vector2(1649, 900)), 1601.0,
		"New League did not span the widest desktop width")
	assert_eq(LeagueStartSheet.form_width(Vector2(411, 914)), 363.0,
		"New League did not span the portrait phone width")
	assert_eq(LeagueStartSheet.form_width(Vector2(400, 820)), 352.0,
		"New League's narrow form width moved")


func test_new_league_form_items_span_the_usable_width() -> void:
	for vp in [DESKTOP, Vector2(1280, 720), Vector2(1649, 900), PHONE, Vector2(411, 914)]:
		var touch: bool = vp.x < LeagueStartSheet.WIDE_AT
		var view := _wizard_view({"touch": touch, "custom_club_count": 2,
			"placement_count": 1})
		var items: Array = sheet.wizard_layout(vp, view)
		var w: float = LeagueStartSheet.form_width(vp)
		assert_almost_eq(_item_rect(items, "name").position.x, 24.0, 0.01,
			"the name field left its margin at %s" % vp)
		assert_almost_eq(_item_rect(items, "name").size.x, w, 0.01,
			"the name field did not fill the form at %s" % vp)
		var comps := _item_by_label(items, "FULL SIMULATION")
		assert_almost_eq((comps["rect"] as Rect2).position.x, 24.0, 0.01,
			"COMPETITIONS left its margin at %s" % vp)
		assert_almost_eq((comps["rect"] as Rect2).size.x, w, 0.01,
			"COMPETITIONS did not fill the form at %s" % vp)
		for region_id in ["europe", "south_america", "asia_oceania"]:
			var fold := _item_rect(items, "wfold:" + region_id)
			var all := _item_rect(items, "wregion:" + region_id)
			assert_almost_eq(fold.position.x, 24.0, 0.01,
				"a region header left its margin at %s" % vp)
			assert_almost_eq(all.end.x, 24.0 + w, 0.01,
				"a region header stopped short of the right margin at %s" % vp)
			assert_lte(fold.end.x, all.position.x, "ALL covers a region header at %s" % vp)
		for id in ["wuefa", "wconmebol", "wafc"]:
			var rect := _item_rect(items, id)
			assert_almost_eq(rect.position.x, 24.0, 0.01,
				"%s left its margin at %s" % [id, vp])
			assert_almost_eq(rect.size.x, w, 0.01,
				"%s did not fill the form at %s" % [id, vp])
		var cue := _item_by_kind(items, "cue")
		assert_almost_eq((cue["rect"] as Rect2).size.x, w, 0.01,
			"the custom club cue did not fill the form at %s" % vp)
		for caption in ["SEASON START", "FIXTURES"]:
			var rows: Array = items.duplicate()
			rows.append_array(sheet.wizard_board.extras)
			var cap := _item_by_label(rows, caption)
			assert_false(cap.is_empty(), "%s went missing at %s" % [caption, vp])
			assert_almost_eq((cap["rect"] as Rect2).position.x, 24.0, 0.01,
				"%s left its margin at %s" % [caption, vp])
			assert_almost_eq((cap["rect"] as Rect2).size.x, w, 0.01,
				"%s did not fill the form at %s" % [caption, vp])
		for prefix in ["start:", "mode:"]:
			var pair: Array = []
			for item in items:
				if str(item.get("id", "")).begins_with(prefix):
					pair.append(item)
			assert_eq(pair.size(), 2, "a choice pair lost a chip at %s" % vp)
			var first: Rect2 = pair[0]["rect"]
			var second: Rect2 = pair[1]["rect"]
			assert_almost_eq(first.position.x, 24.0, 0.01,
				"a %s choice left its margin at %s" % [prefix, vp])
			assert_almost_eq(maxf(first.end.x, second.end.x), 24.0 + w, 0.01,
				"a %s choice pair stopped short at %s" % [prefix, vp])
			if touch:
				assert_eq(first.position.y, second.position.y - first.size.y
					- LeagueStartSheet.CHOICE_GAP,
					"the phone %s choices did not stack at %s" % [prefix, vp])
				assert_almost_eq(second.size.x, w, 0.01,
					"a phone %s choice did not fill the form at %s" % [prefix, vp])
			else:
				assert_eq(first.position.y, second.position.y,
					"the wide %s choices did not share a line at %s" % [prefix, vp])


func _item_rect(items: Array, id: String) -> Rect2:
	for item in items:
		if str((item as Dictionary).get("id", "")) == id:
			return (item as Dictionary)["rect"] as Rect2
	return Rect2()


func _item_by_id(items: Array, id: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("id", "")) == id:
			return item
	return {}


func _item_by_label(items: Array, label: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("label", "")) == label:
			return item
	return {}


func _item_by_kind(items: Array, kind: String) -> Dictionary:
	for item in items:
		if str((item as Dictionary).get("kind", "")) == kind:
			return item
	return {}


func _load_item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_delete_all_sits_in_the_header_only_while_saves_exist() -> void:
	var bold: Font = UiTheme.fonts()["bold"]
	var saves := [{"slug": "a", "name": "First", "status": "in_progress",
		"current_date": "2026-09-05", "competitions": "PL", "uefa": "off"}]
	var empty: Array = load_sheet.load_layout(DESKTOP, {"saves": [], "touch": false})
	assert_true(_load_item(empty, "delete:all").is_empty(), "an empty list offered DELETE ALL SAVES")
	assert_eq(LeagueLoadSheet.header_right(DESKTOP, false, false), 0.0,
		"an empty header reserved the button lane")
	for spec in [[DESKTOP, false, "DELETE ALL SAVES"], [Vector2(1280, 720), false, "DELETE ALL SAVES"],
			[PHONE, true, "DELETE ALL SAVES"], [Vector2(560, 820), true, "DELETE ALL SAVES"],
			[Vector2(400, 820), true, "DELETE ALL"], [Vector2(320, 480), true, "DELETE ALL"]]:
		var vp: Vector2 = spec[0]
		var touch: bool = spec[1]
		var items: Array = load_sheet.load_layout(vp, {"saves": saves, "touch": touch})
		var button := _load_item(items, "delete:all")
		assert_false(button.is_empty(), "the header lost DELETE ALL SAVES at %s" % vp)
		assert_eq(str(button.get("kind", "")), "button", "DELETE ALL SAVES is not a button at %s" % vp)
		assert_true(bool(button.get("pinned", false)), "DELETE ALL SAVES scrolls away at %s" % vp)
		assert_true(bool(button.get("danger", false)), "DELETE ALL SAVES lost its danger role at %s" % vp)
		assert_eq(str(button.get("label", "")), str(spec[2]), "the button label is wrong at %s" % vp)
		var rect: Rect2 = button["rect"]
		assert_eq(rect, LeagueExtra.primary_rect(vp, LeagueLoadSheet.DELETE_ALL_W, touch),
			"DELETE ALL SAVES left the top-right corner at %s" % vp)
		assert_almost_eq(rect.end.x, vp.x - 24.0, 0.01,
			"DELETE ALL SAVES left the right margin at %s" % vp)
		assert_lte(rect.end.y, LeagueExtra.HEADER, "DELETE ALL SAVES left the header at %s" % vp)
		var row: Rect2 = _load_item(items, "open:a")["rect"]
		assert_lte(rect.end.y, row.position.y, "DELETE ALL SAVES sits on the first save row at %s" % vp)
		var right := LeagueLoadSheet.header_right(vp, touch, true)
		assert_almost_eq(right, rect.size.x + LeagueExtra.PRIMARY_GAP, 0.01,
			"the header reserve does not match the button at %s" % vp)
		var band := LeagueExtra.header_band(vp, bold, "LOAD LEAGUE", "NAMED SEASONS", right,
			true, touch, false)
		var title: Rect2 = band["title_rect"]
		assert_lte(title.end.x, rect.position.x - 10.0,
			"the title runs under DELETE ALL SAVES at %s" % vp)
		if str(band["caption"]) != "":
			var caption: Rect2 = band["caption_rect"]
			assert_lte(caption.end.x, rect.position.x - 10.0,
				"the caption runs under DELETE ALL SAVES at %s" % vp)


func test_the_pinned_strip_paints_delete_all_with_the_danger_plate() -> void:
	var vp := Vector2(1280, 720)
	var item := LeagueLoadSheet.delete_all_item(vp, false)
	var strip := PinnedStrip.new()
	add_child(strip)
	strip.size = vp
	strip.settle([item], vp)
	var painted := false
	for node in strip._doors:
		var panel := node as Panel
		if not panel.visible:
			continue
		var text := panel.get_node("Text") as Label
		assert_eq(text.text, "DELETE ALL SAVES", "the strip painted another door")
		var box := panel.get_theme_stylebox("panel") as StyleBoxFlat
		assert_eq(box.bg_color, UiTheme.color(&"danger").darkened(0.35),
			"DELETE ALL SAVES lost its danger plate")
		assert_eq(box.border_color, UiTheme.color(&"danger"), "DELETE ALL SAVES lost its danger edge")
		assert_eq(box.corner_radius_top_left, 7, "DELETE ALL SAVES lost its plate radius")
		assert_eq(text.get_theme_color("font_color"), UiTheme.color(&"text"),
			"DELETE ALL SAVES lost its label ink")
		painted = true
	assert_true(painted, "the strip painted no DELETE ALL SAVES door")
	strip.queue_free()


func test_the_name_caption_sits_on_its_own_line_above_the_field() -> void:
	for vp in VIEWPORTS:
		sheet.wizard_layout(vp, _wizard_view())
		var field := _shown(sheet.wizard_board._fields)[0] as Panel
		var caption := Rect2(field.position + (field.get_node("Caption") as Label).position,
			(field.get_node("Caption") as Label).size)
		assert_eq((field.get_node("Caption") as Label).text, "SAVE NAME",
			"the field lost its caption at %s" % vp)
		assert_lte(caption.end.y, field.position.y,
			"the name caption ran into its field at %s" % vp)
		var leagues := _shown(sheet.wizard_board._captions)[0] as Label
		var leagues_ink := _ink(leagues)
		assert_false(caption.intersects(leagues_ink),
			"the name caption stacked on the LEAGUES heading at %s" % vp)
		var region := _shown(sheet.wizard_board.controls("region_head"))[0] as LeagueRegionHead
		var first := region.get_node("Label") as Label
		var first_ink := Rect2(region.position + first.position,
			Vector2(UiTheme.bold().get_string_size(first.text, HORIZONTAL_ALIGNMENT_LEFT,
				-1, first.get_theme_font_size("font_size")).x, first.size.y))
		assert_false(caption.intersects(first_ink),
			"the name caption stacked on the region header at %s" % vp)


func test_a_switch_ride_lands_as_a_control() -> void:
	sheet.wizard_layout(DESKTOP, _wizard_view())
	var board := sheet.wizard_board
	var items: Array = [
		{"kind": "switch", "rect": Rect2(0.0, 0.0, 240.0, 22.0), "label": "UEFA",
			"selected": true},
		{"kind": "switch", "rect": Rect2(0.0, 30.0, 240.0, 22.0), "label": "CUPS",
			"selected": false},
	]
	board.settle(items, false)
	var switches := _shown(board.controls("switch"))
	assert_eq(switches.size(), items.size(), "a switch ride lost its Control")
	for i in range(items.size()):
		var rect: Rect2 = (items[i] as Dictionary)["rect"]
		var panel := switches[i] as Control
		assert_eq(panel.position, rect.position, "switch %d left its rect" % i)
		assert_eq(panel.size, rect.size, "switch %d lost its size" % i)
		assert_eq((panel.get_node("Text") as Label).text, str((items[i] as Dictionary)["label"]),
			"switch %d lost its label" % i)
	board.settle(items.slice(0, 1), false)
	assert_eq(_shown(board.controls("switch")).size(), 1, "a retired switch ride stayed painted")
