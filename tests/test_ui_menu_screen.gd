extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PORTRAIT, TABLET]

var sheet: MenuScreen = null

func before_all() -> void:
	sheet = MenuScreen.new()
	add_child(sheet)

func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()


func _open(vp: Vector2, has_match: bool = false) -> void:
	sheet.show_menu(has_match, 0.7, vp.y < 620.0, vp)


func test_the_menu_is_hidden_until_it_is_opened() -> void:
	assert_false(sheet.visible, "the menu started visible")
	assert_eq(sheet.button_at(Vector2(100, 100), DESKTOP), "", "a hidden menu answered a hit")


func test_every_door_is_hittable_and_meets_the_tap_floor() -> void:
	for vp in VIEWPORTS:
		for has_match in [false, true]:
			_open(vp, has_match)
			for id in MenuLayout.door_ids(has_match):
				var rect: Rect2 = sheet.rect_for(str(id))
				assert_gt(rect.size.y, 0.0, "the %s door has no height at %s" % [id, vp])
				assert_gte(rect.size.y, MenuLayout.DOOR_MIN,
					"the %s door is under the tap floor at %s" % [id, vp])
				assert_eq(sheet.button_at(rect.get_center(), vp), id,
					"the %s door did not hit at %s" % [id, vp])


func test_the_doors_sit_inside_the_viewport() -> void:
	for vp in VIEWPORTS:
		for has_match in [false, true]:
			_open(vp, has_match)
			for id in MenuLayout.door_ids(has_match):
				var r: Rect2 = sheet.rect_for(str(id))
				assert_gte(r.position.x, 0.0, "the %s door starts off-screen at %s" % [id, vp])
				assert_lte(r.end.x, vp.x + 0.01, "the %s door runs off the right at %s" % [id, vp])
				assert_lte(r.end.y, vp.y + 0.01, "the %s door runs off the bottom at %s" % [id, vp])


func test_the_doors_do_not_overlap() -> void:
	for vp in VIEWPORTS:
		_open(vp, true)
		var doors: Array = []
		for id in MenuLayout.door_ids(true):
			doors.append([id, sheet.rect_for(str(id))])
		for i in range(doors.size()):
			for j in range(i + 1, doors.size()):
				var a: Rect2 = doors[i][1]
				var b: Rect2 = doors[j][1]
				assert_false(a.intersects(b), "%s overlaps %s at %s" % [doors[i][0], doors[j][0], vp])


func test_the_title_block_never_crosses_the_door_column() -> void:
	for vp in VIEWPORTS:
		_open(vp, false)
		var first_top := 1e9
		for id in MenuLayout.door_ids(false):
			first_top = minf(first_top, sheet.rect_for(str(id)).position.y)
		if sheet._brand.visible:
			assert_lte(sheet._brand.position.y + sheet._brand.size.y,
				first_top, "the wordmark crosses the first door at %s" % vp)
		if sheet._tagline.visible:
			assert_lte(sheet._rule.position.y, first_top,
				"the tagline rule crosses the first door at %s" % vp)


func test_only_the_primary_door_is_gold() -> void:
	_open(DESKTOP, true)
	assert_eq((sheet._by_id["resume"] as MenuDoor).role, MenuDoor.PRIMARY,
		"a waiting match did not make Resume primary")
	assert_eq((sheet._by_id["start"] as MenuDoor).role, MenuDoor.PLAIN,
		"Start Sim stayed gold beside Resume")
	_open(DESKTOP, false)
	assert_eq((sheet._by_id["start"] as MenuDoor).role, MenuDoor.PRIMARY,
		"a cold start lost Start Sim's gold")


func test_the_touch_pose_drops_the_key_hints() -> void:
	sheet.show_menu(false, 0.7, false, DESKTOP)
	assert_eq((sheet._by_id["start"] as MenuDoor).hint, "ENTER", "desktop lost the Enter hint")
	assert_false(sheet._foot_hint.text.begins_with("TAP"), "the desktop footer offered a tap")
	sheet.show_menu(false, 0.7, true, PORTRAIT)
	for id in MenuLayout.door_ids(false):
		assert_eq((sheet._by_id[id] as MenuDoor).hint, "", "touch kept a key hint on %s" % id)
	assert_true(sheet._foot_hint.text.begins_with("TAP"), "the touch footer did not offer a tap")


func test_hover_lights_only_the_pointered_door() -> void:
	_open(DESKTOP, false)
	sheet.set_mouse(sheet.rect_for("settings").get_center())
	assert_true((sheet._by_id["settings"] as MenuDoor).hover, "the settings door did not light")
	sheet.set_mouse(sheet.rect_for("start").get_center())
	assert_false((sheet._by_id["settings"] as MenuDoor).hover, "the settings door stayed lit")
	assert_true((sheet._by_id["start"] as MenuDoor).hover, "the start door did not light")
	sheet.set_mouse(Vector2(-10, -10))
	assert_false((sheet._by_id["start"] as MenuDoor).hover, "the start door stayed lit off the doors")


func test_a_press_on_empty_space_answers_nothing() -> void:
	_open(DESKTOP, false)
	assert_eq(sheet.button_at(Vector2(2.0, 2.0), DESKTOP), "", "the corner answered a hit")


func test_the_footer_names_the_primary_door() -> void:
	for vp in [DESKTOP, PHONE]:
		_open(vp, true)
		if sheet._foot_hint.visible:
			assert_true(sheet._foot_hint.text.begins_with("ENTER  RESUME MATCH"),
				"the footer named the wrong door at %s: %s" % [vp, sheet._foot_hint.text])
		_open(vp, false)
		if sheet._foot_hint.visible:
			assert_true(sheet._foot_hint.text.begins_with("ENTER  START SIM"),
				"a cold start's footer named the wrong door at %s" % vp)


func test_the_volume_caption_follows_the_setting() -> void:
	sheet.show_menu(false, 0.42, false, DESKTOP)
	if sheet._foot_music.visible:
		assert_true(sheet._foot_music.text.contains("42%"), "the music caption did not follow the volume")


func test_hiding_clears_the_hover() -> void:
	_open(DESKTOP, false)
	sheet.set_mouse(sheet.rect_for("quit").get_center())
	sheet.hide_menu()
	assert_false((sheet._by_id["quit"] as MenuDoor).hover, "hiding left a door lit")
	assert_eq(sheet.button_at(sheet.rect_for("quit").get_center(), DESKTOP), "",
		"a hidden menu still answered a hit")

func test_the_backdrop_falls_back_to_a_flat_colour_with_no_stills() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [], 0.0, null, Vector2(1600, 900))
	assert_true(backdrop._fallback.visible, "the empty-still backdrop drew nothing")
	assert_false(backdrop._still_a.visible, "the empty-still backdrop drew a still")
	backdrop.queue_free()


func test_the_backdrop_crossfades_between_two_stills() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	var a := GradientTexture2D.new()
	var b := GradientTexture2D.new()
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [a, b],
		MenuStills.SLOT - 0.2, null, Vector2(1600, 900))
	assert_true(backdrop._still_a.visible, "the backdrop drew no current still")
	assert_true(backdrop._still_b.visible, "the crossfade drew no incoming still")
	assert_true(backdrop._still_b.modulate.a > 0.0, "the incoming still was fully transparent")
	backdrop.settle(AppShell.SCREEN_MENU, AppShell.SCREEN_NONE, [a, b], 0.0, null,
		Vector2(1600, 900))
	assert_false(backdrop._still_b.visible, "a fresh pose kept the incoming still")
	backdrop.queue_free()


func test_a_confirm_dims_but_keeps_the_menu_backdrop() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	var still := GradientTexture2D.new()
	backdrop.settle(AppShell.SCREEN_CONFIRM, AppShell.SCREEN_MENU, [still], 0.0, null,
		Vector2(1600, 900))
	assert_true(backdrop._still_a.visible, "the confirm dropped the menu backdrop")
	assert_true(backdrop._dim.visible, "the confirm did not dim the pitch")
	backdrop.queue_free()


func test_a_confirm_over_the_match_dims_only() -> void:
	var backdrop := AppShellBackdrop.new()
	add_child(backdrop)
	backdrop.settle(AppShell.SCREEN_CONFIRM, AppShell.SCREEN_NONE, [], 0.0, null,
		Vector2(1600, 900))
	assert_true(backdrop._dim.visible, "the match-side confirm did not dim the pitch")
	assert_false(backdrop._fallback.visible, "the match-side confirm painted a menu backdrop")
	backdrop.queue_free()


func test_the_backdrop_paints_nothing_by_hand() -> void:
	var text := FileAccess.get_file_as_string("res://scripts/ui/app_shell.gd")
	assert_false(text.is_empty(), "app_shell.gd did not load")
	assert_eq(text.find("func _draw("), -1, "the shell still owns a _draw")
	assert_eq(text.find("AppShellPaint"), -1, "the shell still references the painted backdrop")
	var backdrop := FileAccess.get_file_as_string("res://scripts/ui/app_shell_backdrop.gd")
	assert_eq(backdrop.find("func _draw("), -1, "the backdrop owns a _draw")
	assert_eq(backdrop.find("draw_rect"), -1, "the backdrop draws rectangles by hand")
