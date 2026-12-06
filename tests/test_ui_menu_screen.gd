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


func _ids_from_doors(rects: Array) -> Array:
	var out: Array = []
	for b in rects:
		out.append(str(b["id"]))
	return out

func _assert_not_weaker(desktop: Array, handheld: Array, label: String) -> void:
	for id in desktop:
		assert_true(handheld.has(id), "%s: handheld lost intent '%s'" % [label, id])

func _settings_ids(vp: Vector2) -> Array:
	var sheet := SettingsScreen.new()
	add_child(sheet)
	sheet.open(0.7, true, Prefs.DEFAULT_MODE, vp != DESKTOP, vp)
	var ids: Array = []
	for id in ["minus", "plus", "track", "hud", "back"]:
		assert_gt(sheet.button_at(sheet.rect_for(id).get_center()).length(), 0,
			"settings door %s empty at %s" % [id, vp])
		if not ids.has(id):
			ids.append(id)
	for mode in Prefs.MODES:
		var sid: String = sheet.button_at(sheet.rect_for("mode:" + mode).get_center())
		assert_true(sid.begins_with("mode:"), "settings mode segment empty at %s" % vp)
		if not ids.has(sid):
			ids.append(sid)
	sheet.queue_free()
	return ids

func _panel_nav_ids(vp: Vector2, touch: bool) -> Array:
	var panel := LeaguePanel.new()
	panel.touch = touch
	panel.cups = true
	panel.europe_on = true
	panel.conmebol_on = true
	panel.open()
	panel.settle()
	var ids: Array = []
	var list: Array = panel.items()
	for i in range(list.size()):
		var item: Dictionary = list[i]
		var hit: String = panel.hit(panel.item_rect(vp, i).get_center(), vp)
		assert_eq(hit, str(item["id"]), "panel row %s missed at %s (touch=%s)" % [item["id"], vp, touch])
		ids.append(hit)
	return ids

func _control_ids(vp: Vector2, touch: bool) -> Array:
	var band := HudControlsBand.new()
	var paint := HudPaint.new(HudChrome.new(), vp)
	var game := {"paused": false, "mode": Prefs.DEFAULT_MODE, "speed": 1.0,
		"fast_mode": false, "camera_follow": true}
	var ids: Array = []
	for spec in band.control_specs(paint, game, touch):
		ids.append(str(spec[0]))
	return ids


func test_menu_door_intents_match_across_viewports() -> void:
	for has_match in [false, true]:
		var desk: Array = MenuLayout.door_ids(has_match)
		for vp in [PHONE, PORTRAIT, TABLET]:
			var doors: Array = _ids_from_doors(MenuLayout.door_rects(vp, has_match))
			assert_eq(doors, desk, "menu door set drifted at %s (match=%s)" % [vp, has_match])
			for b in MenuLayout.door_rects(vp, has_match):
				var r: Rect2 = b["rect"]
				assert_gte(r.size.y, MenuLayout.DOOR_MIN, "menu door too short at %s" % vp)
				assert_gte(r.size.x, 44.0, "menu door too narrow at %s" % vp)


func test_settings_intents_match_across_viewports() -> void:
	var desk := _settings_ids(DESKTOP)
	assert_true(desk.has("track"), "desktop settings lost volume track")
	assert_true(desk.has("hud"), "desktop settings lost HUD switch")
	assert_true(desk.has("back"), "desktop settings lost back")
	assert_eq(Prefs.MODES.size(), 3, "match-view modes drifted")
	for mode in Prefs.MODES:
		assert_true(desk.has("mode:%s" % mode), "desktop settings lost mode %s" % mode)
	for vp in [PHONE, PORTRAIT, TABLET]:
		_assert_not_weaker(desk, _settings_ids(vp), "settings@%s" % vp)


func test_confirm_intents_match_across_viewports() -> void:
	var desk_ids: Array = []
	for vp: Vector2 in [DESKTOP, PHONE, PORTRAIT, TABLET]:
		var sheet := ConfirmSheet.new()
		add_child(sheet)
		sheet.open("QUIT?", "The game will close.", "QUIT", "CANCEL", vp, vp != DESKTOP)
		var ids: Array = []
		for id in ["confirm", "cancel"]:
			var rect: Rect2 = sheet.rect_for(id)
			assert_gte(rect.size.y, 44.0, "confirm door too short at %s" % vp)
			assert_true(Rect2(Vector2.ZERO, vp).encloses(rect), "confirm door outside %s" % vp)
			ids.append(sheet.button_at(rect.get_center()))
		assert_eq(ids, ["confirm", "cancel"], "confirm intents drifted at %s" % vp)
		if desk_ids.is_empty():
			desk_ids = ids
		else:
			assert_eq(ids, desk_ids, "confirm intents drifted at %s" % vp)
		sheet.queue_free()


func test_league_panel_intents_match_across_viewports() -> void:
	var desk := _panel_nav_ids(DESKTOP, false)
	assert_eq(desk.size(), LeaguePanel.ITEMS.size(), "desktop panel lost a nav row")
	for vp in [PHONE, TABLET]:
		_assert_not_weaker(desk, _panel_nav_ids(vp, true), "league panel@%s" % vp)

	for pair in [[DESKTOP, false], [PHONE, true], [PORTRAIT, true]]:
		var vp: Vector2 = pair[0]
		var touch: bool = pair[1]
		var panel := LeaguePanel.new()
		panel.touch = touch
		panel.close()
		panel.settle()
		var tab: Rect2 = panel.tab_rect(vp)
		assert_gte(minf(tab.size.x, tab.size.y), 24.0, "panel tab collapsed at %s" % vp)
		assert_eq(panel.hit(tab.get_center(), vp), "panel",
			"closed panel tab is not hittable at %s (touch=%s)" % [vp, touch])


func test_hud_control_intents_are_not_weaker_on_phone() -> void:
	var desk := _control_ids(DESKTOP, false)
	var phone := _control_ids(PHONE, true)
	_assert_not_weaker(desk, phone, "HUD controls")

	assert_true(phone.has("teams"), "phone HUD lost the teams door")
	assert_false(desk.has("teams"), "desktop HUD unexpectedly gained teams on the bar")


func test_weekday_reveal_is_not_hover_only_on_touch() -> void:
	var over := DateOverlay.new()
	over.screen = {
		"mouse": Vector2.ZERO, "hints": DateHints.new(), "rows_hints": DateHints.new(),
		"touch": false, "holding": false,
	}
	assert_true(over.showing(), "desktop hover should reveal the weekday")
	over.screen["touch"] = true
	assert_false(over.showing(), "touch revealed the weekday without a hold")
	over.screen["holding"] = true
	assert_true(over.showing(), "touch hold did not reveal the weekday")
