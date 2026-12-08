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


func _open(vp: Vector2, touch: bool = false) -> void:
	sheet.open(0.7, true, Prefs.DEFAULT_MODE, touch, vp)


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
		for id in ["minus", "plus", "hud", "mode:highlights", "mode:goals", "mode:full"]:
			assert_true(card.encloses(sheet.rect_for(id)),
				"%s left the card at %s" % [id, vp])
		assert_true(card.encloses(sheet.rect_for("track")), "the track left the card at %s" % vp)


func test_the_doors_do_not_overlap() -> void:
	for vp in VIEWPORTS:
		_open(vp, vp.y < 620.0)
		var doors: Array = []
		for id in ["minus", "plus", "hud", "back", "mode:highlights", "mode:goals", "mode:full"]:
			doors.append([id, sheet.rect_for(id)])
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


func test_the_compact_pose_drops_the_dense_captions() -> void:
	_open(DESKTOP)
	assert_true(sheet.card.prefs.music_caption.visible, "the desktop pose dropped its music caption")
	assert_true(sheet.card.prefs.audio_hint.visible, "the desktop pose dropped its audio hint")
	_open(PHONE, true)
	assert_false(sheet.card.prefs.music_caption.visible, "the phone pose kept its music caption")
	assert_false(sheet.card.prefs.audio_hint.visible, "the phone pose kept its audio hint")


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
