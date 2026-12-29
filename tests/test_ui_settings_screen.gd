extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PORTRAIT, TABLET]

var sheet: SettingsScreen = null
var P := TestScratch.file("test_prefs_issue36.cfg")
var A := TestScratch.file("test_prefs_attrs_issue411.cfg")

func before_all() -> void:
	sheet = SettingsScreen.new()
	add_child(sheet)

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func after_each() -> void:
	for path in [P, A]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _open(vp: Vector2, touch: bool = false, currency: String = Prefs.DEFAULT_CURRENCY) -> void:
	sheet.open(0.7, true, Prefs.DEFAULT_MODE, currency, touch, vp)


func _currency_ids() -> Array:
	var ids: Array = []
	for code in sheet.card.prefs.currency_codes:
		ids.append("currency:%s" % str(code))
	return ids


func test_the_sheet_is_hidden_until_it_is_opened() -> void:
	assert_false(sheet.visible, "the sheet started visible")
	assert_false(sheet.is_open(), "a hidden sheet reported open")
	assert_eq(sheet.button_at(Vector2(100, 100)), "", "a closed sheet answered a hit")


func test_every_door_is_hittable_and_meets_the_tap_floor() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for id in ["minus", "plus", "track", "hud", "back"]:
			var rect: Rect2 = sheet.rect_for(id)
			assert_gt(rect.size.y, 0.0, "the %s door has no height at %s" % [id, vp])
			assert_eq(sheet.button_at(rect.get_center()), id,
				"the %s door did not hit at %s" % [id, vp])
		assert_gte(sheet.rect_for("back").size.y, 44.0, "BACK is under the tap floor at %s" % vp)
		assert_gte(sheet.rect_for("hud").size.y, 44.0, "the HUD switch is too short at %s" % vp)
		for id in _currency_ids():
			var rect: Rect2 = sheet.rect_for(str(id))
			assert_gte(rect.size.y, 44.0, "the %s door is under the tap floor at %s" % [id, vp])
			assert_eq(sheet.button_at(rect.get_center()), id,
				"the %s door did not hit at %s" % [id, vp])


func test_the_mode_segments_are_hittable_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		for mode in Prefs.MODES:
			var id: String = "mode:" + mode
			assert_eq(sheet.button_at(sheet.rect_for(id).get_center()), id,
				"%s did not hit at %s" % [id, vp])


func test_the_card_holds_its_doors_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var card: Rect2 = sheet.rect_for("card")
		var ids: Array = ["minus", "plus", "hud", "mode:highlights", "mode:goals", "mode:full"]
		ids.append_array(_currency_ids())
		for id in ids:
			assert_true(card.encloses(sheet.rect_for(str(id))),
				"%s left the card at %s" % [id, vp])
		assert_true(card.encloses(sheet.rect_for("track")), "the track left the card at %s" % vp)


func test_the_doors_do_not_overlap() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var doors: Array = []
		var ids: Array = ["minus", "plus", "hud", "back", "mode:highlights", "mode:goals", "mode:full"]
		ids.append_array(_currency_ids())
		for id in ids:
			doors.append([id, sheet.rect_for(str(id))])
		for i in range(doors.size()):
			for j in range(i + 1, doors.size()):
				var a: Rect2 = doors[i][1]
				var b: Rect2 = doors[j][1]
				assert_false(a.intersects(b), "%s overlaps %s at %s" % [doors[i][0], doors[j][0], vp])


func test_the_stepper_steps_the_slider_value() -> void:
	_open(DESKTOP)
	assert_almost_eq(sheet.volume, 0.7, 0.001, "the sheet did not take the given volume")
	sheet.show_values()
	assert_eq(sheet.card.prefs.music_value.text, "70%", "the value caption did not follow the volume")
	sheet.volume = 1.0
	sheet.show_values()
	assert_eq(sheet.card.prefs.music_value.text, "100%", "the value caption did not round")


func test_the_slider_reads_a_point_and_refuses_empty_space() -> void:
	_open(DESKTOP)
	var bar: Rect2 = sheet.rect_for("track")
	var y := bar.get_center().y
	assert_almost_eq(sheet.value_at(Vector2(bar.position.x + 1.0, y)), 0.0, 0.02,
		"the bar's left edge did not read 0")
	assert_almost_eq(sheet.value_at(Vector2(bar.end.x - 1.0, y)), 1.0, 0.02,
		"the bar's right edge did not read 1")
	assert_lt(sheet.value_at(Vector2(bar.position.x, bar.position.y - 400.0)), 0.0,
		"a point above the bar still read a value")


func test_the_switch_reports_the_hud_pref() -> void:
	_open(DESKTOP)
	assert_true(sheet.card.prefs.switch.on, "the switch did not take the shown HUD pref")
	assert_eq(sheet.card.prefs.switch.text, "ON", "the switch did not label itself ON")
	sheet.hud_on = false
	sheet.show_values()
	assert_false(sheet.card.prefs.switch.on, "the switch did not follow the HUD pref")
	assert_eq(sheet.card.prefs.switch.text, "OFF", "the switch did not label itself OFF")


func test_the_chosen_segment_is_the_only_one_lit() -> void:
	_open(DESKTOP)
	sheet.match_mode = "goals"
	sheet.show_values()
	for i in range(sheet.card.prefs.segments.size()):
		var seg: SegmentButton = sheet.card.prefs.segments[i]
		assert_eq(seg.chosen, Prefs.MODES[i] == "goals",
			"segment %s lit wrongly" % Prefs.MODES[i])


func test_the_currency_row_lists_the_configured_codes_in_order() -> void:
	_open(DESKTOP)
	var prefs: SettingsPrefsCard = sheet.card.prefs
	var expected_codes: Array = ["GBP", "EUR", "USD", "AUD"]
	var expected_labels: Array = ["£ GBP", "€ EUR", "$ USD", "A$ AUD"]
	assert_eq(prefs.currency_codes, MarketCurrency.ordered_codes(),
		"the currency row did not use the shared order")
	assert_eq(prefs.currency_codes, expected_codes, "the currency order is not default-first")
	assert_eq(prefs.currency_segments.size(), expected_codes.size(),
		"the settings do not list every configured currency")
	for i in range(expected_labels.size()):
		var seg: SegmentButton = prefs.currency_segments[i]
		assert_eq(seg.text, expected_labels[i], "currency button %d reads wrong" % i)


func test_only_the_chosen_currency_is_lit() -> void:
	_open(DESKTOP, false, "EUR")
	var prefs: SettingsPrefsCard = sheet.card.prefs
	for i in range(prefs.currency_segments.size()):
		var seg: SegmentButton = prefs.currency_segments[i]
		assert_eq(seg.chosen, str(prefs.currency_codes[i]) == "EUR",
			"currency %s lit wrongly" % str(prefs.currency_codes[i]))
	sheet.currency = "AUD"
	sheet.show_values()
	for i in range(prefs.currency_segments.size()):
		var seg: SegmentButton = prefs.currency_segments[i]
		assert_eq(seg.chosen, str(prefs.currency_codes[i]) == "AUD",
			"currency %s did not follow the setting" % str(prefs.currency_codes[i]))


func test_the_card_fits_below_the_title_on_every_viewport() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var card: Rect2 = sheet.rect_for("card")
		var title: Rect2 = sheet._title.get_global_rect()
		assert_gte(card.position.y, title.end.y + 8.0 - 0.01,
			"the card crowded the SETTINGS title at %s" % vp)
		assert_lte(card.end.y, vp.y - 12.0 + 0.01,
			"the card ran past the bottom margin at %s" % vp)
		assert_gte(card.position.x, 0.0, "the card left the screen at %s" % vp)
		assert_lte(card.end.x, vp.x + 0.01, "the card ran off the right at %s" % vp)
		var prefs: SettingsPrefsCard = sheet.card.prefs
		var rows: Array = [prefs._music_head_row, prefs._music_row, prefs._hud_row,
			prefs._mode_row, prefs._currency_row]
		for row in rows:
			var row_ctrl: Control = row
			assert_true(row_ctrl.visible, "a settings row hid at %s" % vp)
			assert_true(card.encloses(row_ctrl.get_global_rect()),
				"%s left the card at %s" % [row_ctrl.name, vp])
		var ids: Array = ["minus", "plus", "hud"]
		for mode in Prefs.MODES:
			ids.append("mode:" + str(mode))
		ids.append_array(_currency_ids())
		for id in ids:
			var r: Rect2 = sheet.rect_for(str(id))
			assert_gte(r.size.y, 44.0, "%s is under the tap floor at %s" % [id, vp])
			assert_true(card.encloses(r), "%s left the card at %s" % [id, vp])
		var track: Rect2 = sheet.rect_for("track")
		assert_true(card.encloses(track), "the track left the card at %s" % vp)
		var ctitle: Rect2 = prefs.currency_title.get_global_rect()
		assert_true(card.encloses(ctitle), "the CURRENCY title left the card at %s" % vp)
		var first: Rect2 = sheet.rect_for(str(_currency_ids()[0]))
		var cols: int = int(ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W,
			ResponsiveGrid.MAX_COLS)["cols"])
		if cols >= 2 or vp == PORTRAIT:
			assert_gte(first.position.y, ctitle.end.y - 0.01,
				"the card did not stack the CURRENCY title at %s" % vp)
		else:
			assert_gte(first.position.x, ctitle.end.x - 0.01,
				"the first currency button overlapped the CURRENCY title at %s" % vp)
			assert_lt(first.position.y, ctitle.end.y,
				"the wide single card stacked the CURRENCY title at %s" % vp)
		for lbl in [prefs.music_title, prefs.hud_title, prefs.mode_title, prefs.currency_title]:
			var label: Label = lbl
			if not label.visible or label.text == "":
				continue
			var font := label.get_theme_font("font")
			var px := label.get_theme_font_size("font_size")
			assert_lte(font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x,
				label.size.x + 0.5, "%s clipped at %s" % [label.name, vp])


func test_the_three_field_cards_follow_the_shared_grid() -> void:
	var cases := [
		[Vector2(1600, 900), 3],
		[Vector2(1649, 900), 3],
		[Vector2(1280, 720), 2],
		[Vector2(1024, 600), 2],
		[Vector2(913, 411), 1],
		[Vector2(411, 914), 1],
	]
	for entry in cases:
		var vp: Vector2 = entry[0]
		var cols: int = int(entry[1])
		_open(vp, vp.y < 620.0)
		var grid := ResponsiveGrid.layout(vp, ResponsiveGrid.MIN_COL_W,
			ResponsiveGrid.MAX_COLS)
		assert_eq(int(grid["cols"]), cols,
			"Settings chose the wrong column count at %s" % vp)
		var cell_w: float = float(grid["cell_w"])
		var gutter: float = float(grid["gutter"])
		var box: Rect2 = sheet.rect_for("card")
		assert_almost_eq(box.position.x, 24.0, 0.01,
			"the settings card lost its left margin at %s" % vp)
		assert_almost_eq(box.end.x, vp.x - 24.0, 0.01,
			"the settings card lost its right margin at %s" % vp)
		var prefs: SettingsPrefsCard = sheet.card.prefs
		var panels: Array = [prefs._audio_card, prefs._match_card, prefs._display_card]
		if cols == 1:
			for raw in panels:
				assert_false((raw as Panel).visible,
					"a field card showed in the single stacked pose at %s" % vp)
			for card_id in ["audio", "match", "display"]:
				assert_eq(sheet.rect_for("card:%s" % card_id), Rect2(),
					"card:%s returned a rect in the single pose at %s" % [card_id, vp])
			continue
		for i in range(panels.size()):
			var panel := panels[i] as Panel
			assert_true(panel.visible, "field card %d hid at %s" % [i, vp])
			var col: int = i % cols
			var rect := panel.get_global_rect()
			var named: Rect2 = sheet.rect_for("card:%s" % ["audio", "match", "display"][i])
			assert_almost_eq(named.position.x, rect.position.x, 0.01,
				"card:%d rect x at %s" % [i, vp])
			assert_almost_eq(named.position.y, rect.position.y, 0.01,
				"card:%d rect y at %s" % [i, vp])
			assert_almost_eq(named.size.x, rect.size.x, 0.01,
				"card:%d rect width at %s" % [i, vp])
			assert_almost_eq(named.size.y, rect.size.y, 0.01,
				"card:%d rect height at %s" % [i, vp])
			assert_almost_eq(rect.position.x,
				24.0 + float(col) * (cell_w + gutter), 0.5,
				"card %d left its column at %s" % [i, vp])
			assert_almost_eq(rect.size.x, cell_w, 0.5,
				"card %d lost its cell width at %s" % [i, vp])
			assert_lte(rect.end.x, vp.x - 24.0 + 0.5,
				"card %d crossed the right margin at %s" % [i, vp])
			assert_true(box.encloses(rect),
				"card %d escaped the card box at %s" % [i, vp])
		for i in range(panels.size()):
			for j in range(i + 1, panels.size()):
				assert_false((panels[i] as Panel).get_global_rect().intersects(
					(panels[j] as Panel).get_global_rect()),
					"cards %d and %d overlap at %s" % [i, j, vp])
		assert_true(prefs._audio_card.get_global_rect().encloses(
			prefs._music_row.get_global_rect()), "AUDIO card lost the music row at %s" % vp)
		assert_true(prefs._match_card.get_global_rect().encloses(
			prefs._hud_row.get_global_rect()), "MATCH card lost the HUD row at %s" % vp)
		assert_true(prefs._match_card.get_global_rect().encloses(
			prefs._mode_row.get_global_rect()), "MATCH card lost the match-view row at %s" % vp)
		assert_true(prefs._display_card.get_global_rect().encloses(
			prefs._currency_row.get_global_rect()),
			"DISPLAY card lost the currency row at %s" % vp)


func test_the_field_cards_share_row_height_and_stack_their_segments() -> void:
	for entry in [[Vector2(1600, 900), 3], [Vector2(1280, 720), 2],
			[Vector2(1024, 600), 2]]:
		var vp: Vector2 = entry[0]
		var cols: int = int(entry[1])
		_open(vp, vp.y < 620.0)
		var prefs: SettingsPrefsCard = sheet.card.prefs
		var cards: Array = [prefs._audio_card, prefs._match_card, prefs._display_card]
		var accents: Array = [prefs._audio_accent, prefs._match_accent, prefs._display_accent]
		for i in range(cards.size()):
			var panel := cards[i] as Panel
			var accent := accents[i] as ColorRect
			assert_true(accent.visible, "card %d lost its gold accent at %s" % [i, vp])
			assert_almost_eq(accent.position.x, panel.position.x + 1.0, 0.5,
				"card %d accent left its left edge at %s" % [i, vp])
			assert_almost_eq(accent.size.x, 3.0, 0.5,
				"card %d accent width at %s" % [i, vp])
		for row_start in range(0, cards.size(), cols):
			var row: Array = cards.slice(row_start, mini(row_start + cols, cards.size()))
			var first := row[0] as Panel
			for raw in row:
				var panel := raw as Panel
				assert_almost_eq(panel.get_global_rect().position.y,
					first.get_global_rect().position.y, 0.5,
					"row cards did not share a top at %s" % vp)
				assert_almost_eq(panel.size.y, first.size.y, 0.5,
					"row cards did not share height at %s" % vp)
		var mode_title: Rect2 = prefs.mode_title.get_global_rect()
		var mode_seg: Rect2 = (prefs.segments[0] as SegmentButton).get_global_rect()
		assert_gte(mode_seg.position.y, mode_title.end.y - 0.01,
			"MATCH VIEW did not stack above its strip at %s" % vp)
		assert_almost_eq(mode_seg.position.x, mode_title.position.x, 0.5,
			"MATCH VIEW strip left the title edge at %s" % vp)
		var ctitle: Rect2 = prefs.currency_title.get_global_rect()
		for raw in prefs.currency_segments:
			var seg := raw as SegmentButton
			var rect := seg.get_global_rect()
			assert_gte(rect.position.y, ctitle.end.y - 0.01,
				"CURRENCY did not stack above its strip at %s" % vp)
			assert_gte(rect.size.x, 102.0,
				"currency segment clipped under 102 units at %s" % vp)
		assert_true(prefs._match_card.get_global_rect().encloses(mode_seg),
			"MATCH VIEW strip left the MATCH card at %s" % vp)
		assert_true(prefs._display_card.get_global_rect().encloses(
			(prefs.currency_segments[0] as SegmentButton).get_global_rect()),
			"CURRENCY strip left the DISPLAY card at %s" % vp)


func test_the_field_cards_ignore_display_density() -> void:
	var boxes: Array = []
	for density in [1.0, 2.0]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		_open(Vector2(1600, 900))
		var prefs: SettingsPrefsCard = sheet.card.prefs
		var row: Array = []
		for node in [prefs._audio_card, prefs._match_card, prefs._display_card]:
			var rect := (node as Panel).get_global_rect()
			row.append([rect.position, rect.size])
		for mode in Prefs.MODES:
			assert_gte(sheet.rect_for("mode:" + mode).size.y, 44.0,
				"mode segment fell under the tap floor at density %s" % density)
		for code in _currency_ids():
			assert_gte(sheet.rect_for(str(code)).size.y, 44.0,
				"currency segment fell under the tap floor at density %s" % density)
		boxes.append(row)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(boxes[0], boxes[1], "the settings card boxes moved with display density")


func test_saving_a_currency_changes_only_the_currency_pref() -> void:
	Prefs._currency_cache = ""
	assert_true(Prefs.save_bgm(0.33, P), "could not write the volume")
	assert_true(Prefs.save_hud(false, P), "could not write the HUD choice")
	assert_true(Prefs.save_mode("goals", P), "could not write the match view")
	assert_true(Prefs.save_currency("EUR", P), "could not write the currency")
	assert_eq(Prefs.load_currency(P), "EUR", "the currency did not survive a reload")
	assert_almost_eq(Prefs.load_bgm(P), 0.33, 0.001, "switching currency moved the volume")
	assert_false(Prefs.load_hud(P), "switching currency moved the HUD choice")
	assert_eq(Prefs.load_mode(P), "goals", "switching currency moved the match view")
	assert_true(Prefs.save_currency("ZZZ", P), "an unknown currency was refused a save")
	assert_eq(Prefs.load_currency(P), "GBP", "an unknown currency did not fall back to GBP")
	if FileAccess.file_exists(P):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(P))
	Prefs._currency_cache = ""
	assert_eq(Prefs.load_currency(P), "GBP", "a missing currency did not fall back to GBP")
	var f := FileAccess.open(P, FileAccess.WRITE)
	assert_not_null(f, "could not write the corrupt prefs probe")
	f.store_string("this is not a config file\n")
	f.close()
	Prefs._currency_cache = ""
	assert_eq(Prefs.load_currency(P), "GBP", "a corrupt currency did not fall back to GBP")


func test_the_compact_pose_drops_the_dense_captions() -> void:
	_open(DESKTOP)
	assert_true(sheet.card.prefs.music_caption.visible, "the desktop pose dropped its music caption")
	assert_true(sheet.card.prefs.audio_hint.is_inside_tree(),
		"the audio line was never put on the screen")
	assert_true(sheet.card.prefs.audio_hint.visible, "the desktop pose dropped its audio hint")
	assert_eq(sheet.card.prefs.audio_hint.text, SettingsPrefsCard.AUDIO_HINT,
		"the desktop audio line drifted")
	assert_true(sheet.rect_for("card").encloses(sheet.card.prefs.audio_hint.get_global_rect()),
		"the desktop audio line left the card")
	_open(PORTRAIT, true)
	assert_true(sheet.card.prefs.audio_hint.visible,
		"the tall touch pose dropped the shared audio line")
	assert_eq(sheet.card.prefs.audio_hint.text, SettingsPrefsCard.AUDIO_HINT,
		"the tall touch pose replaced the shared audio line")
	assert_false(sheet.card.prefs.audio_hint.text.contains("DRAG THE BAR"),
		"the tall touch pose kept the drag instruction")
	_open(PHONE, true)
	assert_false(sheet.card.prefs.music_caption.visible, "the phone pose kept its music caption")
	assert_false(sheet.card.prefs.audio_hint.visible, "the phone pose kept its audio hint")
	assert_eq(sheet.card.prefs.audio_hint.text, SettingsPrefsCard.AUDIO_HINT,
		"the touch pose replaced the shared audio line")
	assert_false(sheet.card.prefs.audio_hint.text.contains("DRAG THE BAR"),
		"the touch pose kept the drag instruction")


func test_hover_lights_only_the_pointered_door() -> void:
	_open(DESKTOP)
	sheet.set_mouse(sheet.rect_for("hud").get_center())
	assert_true(sheet.card.prefs.switch.hover, "the HUD switch did not light")
	sheet.set_mouse(sheet.rect_for("mode:goals").get_center())
	assert_false(sheet.card.prefs.switch.hover, "the HUD switch stayed lit")
	assert_true((sheet.card.prefs.segments[1] as SegmentButton).hover, "the goals segment did not light")
	assert_false((sheet.card.prefs.segments[0] as SegmentButton).hover, "an unpointed segment lit")


func test_a_press_on_the_track_starts_a_drag() -> void:
	_open(DESKTOP)
	var bar: Rect2 = sheet.rect_for("track")
	assert_eq(sheet.click(bar.get_center()), "track", "the track did not answer a press")
	assert_true(sheet.dragging, "pressing the track did not start a drag")
	sheet.close()
	assert_false(sheet.dragging, "closing left the slider dragging")


func test_a_press_on_empty_space_answers_nothing() -> void:
	_open(DESKTOP)
	assert_eq(sheet.button_at(Vector2(2.0, 2.0)), "", "the corner answered")
	assert_eq(sheet.click(Vector2(2.0, 2.0)), "", "empty space answered a click")
	assert_false(sheet.dragging, "empty space started a drag")


func test_a_missing_file_falls_back_to_a_sensible_default() -> void:
	assert_false(FileAccess.file_exists(P), "the probe file should start absent")
	assert_almost_eq(Prefs.load_bgm(P), Prefs.DEFAULT_BGM, 0.0001, "a missing prefs file did not default")
	assert_between(Prefs.DEFAULT_BGM, 0.5, 1.0, "the default is not a mid-high level")

func test_volume_survives_a_save_and_load() -> void:
	assert_true(Prefs.save_bgm(0.42, P), "saving the volume failed")
	assert_almost_eq(Prefs.load_bgm(P), 0.42, 0.0001, "the saved volume did not load back")

func test_out_of_range_values_are_clamped() -> void:
	Prefs.save_bgm(3.0, P)
	assert_almost_eq(Prefs.load_bgm(P), 1.0, 0.0001, "a loud value was not clamped to 1.0")
	Prefs.save_bgm(-2.0, P)
	assert_almost_eq(Prefs.load_bgm(P), 0.0, 0.0001, "a negative value was not clamped to 0.0")
	assert_almost_eq(Prefs.clamp_volume(0.35), 0.35, 0.0001, "an in-range value was changed")

func test_zero_is_a_real_mute_and_persists() -> void:
	assert_true(Prefs.save_bgm(0.0, P), "saving mute failed")
	assert_almost_eq(Prefs.load_bgm(P), 0.0, 0.0001, "mute did not survive a relaunch")

func test_a_corrupt_file_does_not_take_the_menu_down() -> void:
	var f := FileAccess.open(P, FileAccess.WRITE)
	assert_not_null(f, "could not write the corrupt probe")
	f.store_string("this is not a config file\n")
	f.close()
	assert_almost_eq(Prefs.load_bgm(P), Prefs.DEFAULT_BGM, 0.0001, "a corrupt file did not default")

func test_a_wrong_value_type_falls_back() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value(Prefs.SECTION, Prefs.KEY_BGM, "loud")
	assert_eq(cfg.save(P), OK, "could not write the type probe")
	assert_almost_eq(Prefs.load_bgm(P), Prefs.DEFAULT_BGM, 0.0001, "a string volume did not default")

func test_the_attribute_view_defaults_to_simplified() -> void:
	assert_eq(Prefs.load_attrs(A), "SIMPLIFIED", "a missing preference did not default to Simplified")
	assert_eq(Prefs.DEFAULT_ATTRS, "SIMPLIFIED", "the shipped default moved")

func test_the_attribute_view_survives_a_save_and_load() -> void:
	assert_true(Prefs.save_attrs("FULL", A), "saving the attribute view failed")
	assert_eq(Prefs.load_attrs(A), "FULL", "the Full view did not survive a relaunch")

func test_a_junk_attribute_view_falls_back_to_simplified() -> void:
	Prefs.save_attrs("TINY", A)
	assert_eq(Prefs.load_attrs(A), "SIMPLIFIED", "an unknown mode was not normalised")
	assert_eq(Prefs.normalize_attrs("full"), "SIMPLIFIED", "case folding invented a mode")
