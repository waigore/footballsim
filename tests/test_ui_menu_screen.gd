extends GdToolsTest


const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const PORTRAIT := Vector2(411, 914)
const TABLET := Vector2(1024, 600)
const VIEWPORTS := [DESKTOP, PHONE, PORTRAIT, TABLET]

var SAVE_DIR := TestScratch.dir("saves_test_menu_screen")
var CACHE_DIR := TestScratch.dir("cache_test_menu_screen")
var PREFS := TestScratch.file("test_menu_screen.cfg")
const SEED := 805
const SLUG := "menu-season"

var sheet: MenuScreen = null
var game = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonStateDoor.create("_menu_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the menu season pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	var minted := TestSeasonMint.restore(SAVE_DIR, SLUG)
	assert_not_null(minted, "the menu season save was not minted")
	minted.close()
	sheet = MenuScreen.new()
	add_child(sheet)
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.shell.prefs_path = PREFS
	game.menus.restore_hud()
	game.menus.open_menu()


func after_all() -> void:
	if is_instance_valid(sheet):
		sheet.queue_free()
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
		game.queue_free()
	LeagueSeasonStateDoor.active = null
	LeagueSaveBoot.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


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


func test_the_menu_doors_follow_the_shared_grid() -> void:
	var cases := [
		[Vector2(1600, 900), 3],
		[Vector2(1649, 900), 3],
		[Vector2(1280, 720), 3],
		[Vector2(1024, 600), 3],
		[Vector2(913, 411), 2],
		[Vector2(411, 914), 1],
	]
	for entry in cases:
		var vp: Vector2 = entry[0]
		var cols: int = int(entry[1])
		var grid := ResponsiveGrid.layout(vp, MenuLayout.MIN_COL_W, MenuLayout.MAX_COLS)
		assert_eq(int(grid["cols"]), cols,
			"the menu chose the wrong column count at %s" % vp)
		var cell_w: float = float(grid["cell_w"])
		_open(vp, false)
		var ids := MenuLayout.door_ids(false, false)
		for i in range(ids.size()):
			var r: Rect2 = sheet.rect_for(str(ids[i]))
			assert_almost_eq(r.position.x,
				ResponsiveGrid.cell_x(i, cols, cell_w, ResponsiveGrid.GUTTER, 24.0), 0.01,
				"door %d left its column at %s" % [i, vp])
			assert_almost_eq(r.size.x, cell_w, 0.01,
				"door %d lost its cell width at %s" % [i, vp])
			assert_lte(r.end.x, vp.x - 24.0 + 0.01,
				"door %d crossed the right margin at %s" % [i, vp])
			if i % cols == 0:
				continue
			var prior: Rect2 = sheet.rect_for(str(ids[i - 1]))
			assert_almost_eq(r.position.y, prior.position.y, 0.01,
				"door %d wrapped early at %s" % [i, vp])
		var first: Rect2 = sheet.rect_for(str(ids[0]))
		var last: Rect2 = sheet.rect_for(str(ids[cols - 1]))
		assert_almost_eq(first.position.x, 24.0, 0.01, "the first door lost the left margin")
		assert_almost_eq(last.end.x, vp.x - 24.0, 0.01, "the last column lost the right margin")


func test_the_wordmark_block_aligns_to_the_left_margin() -> void:
	for vp in VIEWPORTS:
		_open(vp, false)
		assert_almost_eq(sheet._brand.position.x, 24.0, 0.5,
			"the wordmark left the 24-unit margin at %s" % vp)
		assert_gt(sheet._brand_tail.position.x, sheet._brand.position.x,
			"the gold tail led the wordmark at %s" % vp)
		if not sheet._tagline.visible:
			continue
		assert_eq(sheet._tagline.horizontal_alignment, HORIZONTAL_ALIGNMENT_LEFT,
			"the tagline centred at %s" % vp)
		assert_almost_eq(sheet._tagline.position.x, 24.0, 0.5,
			"the tagline left the 24-unit margin at %s" % vp)
		assert_almost_eq(sheet._rule.position.x, 24.0, 0.5,
			"the gold rule left the 24-unit margin at %s" % vp)


func test_a_short_landscape_window_falls_back_to_two_columns() -> void:
	var bold: Font = UiTheme.fonts()["bold"]
	for vp in [Vector2(640, 360), Vector2(640, 300)]:
		var laid := MenuLayout.layout(vp, true, true, bold)
		assert_eq(int(laid["cols"]), 2,
			"the short landscape fallback left two columns at %s" % vp)
		var doors: Array = laid["doors"]
		assert_eq(doors.size(), 9, "the fallback dropped a door at %s" % vp)
		for i in range(doors.size()):
			var r: Rect2 = (doors[i] as Dictionary)["rect"]
			assert_almost_eq(r.size.x, 290.0, 0.5,
				"door %d lost the 290-unit fallback width at %s" % [i, vp])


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


func test_the_wordmark_descent_clears_the_tagline() -> void:
	var bold := UiTheme.bold()
	for vp in VIEWPORTS:
		_open(vp, false)
		if not sheet._tagline.visible:
			continue
		var px: int = sheet._brand.get_theme_font_size("font_size")
		var brand_foot: float = sheet._brand.position.y + bold.get_height(px)
		assert_lte(brand_foot, sheet._tagline.position.y,
			"the wordmark runs into the tagline at %s" % vp)
		assert_lte(sheet._tagline.position.y + bold.get_height(MenuLayout.TAGLINE_SIZE),
			sheet._rule.position.y, "the tagline runs into its rule at %s" % vp)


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
	sheet.show_menu(false, 0.7, true, PORTRAIT)
	for id in MenuLayout.door_ids(false):
		assert_eq((sheet._by_id[id] as MenuDoor).hint, "", "touch kept a key hint on %s" % id)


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


func test_the_footer_rule_hint_and_music_are_gone() -> void:
	assert_false(sheet.has_method("_lay_foot"), "the menu still lays out the old footer")
	sheet.show_menu(false, 0.42, false, DESKTOP)
	for node in sheet.find_children("*", "Label", true, false):
		var label := node as Label
		assert_false(label.text.contains("MENU MUSIC"), "the menu still paints a music footer")
		assert_false(label.text.contains("ENTER  START SIM"), "the menu still paints a footer hint")


func test_the_menu_bar_names_the_snapshot_or_save_and_lines_up_with_doors() -> void:
	for vp in [DESKTOP, PHONE]:
		for has_match in [false, true]:
			sheet.show_menu(has_match, 0.7, vp.y < 620.0, vp)
			assert_true(sheet._bar.shown(), "the menu bar hid at %s" % vp)
			assert_eq(sheet._bar._tip.text, "", "the menu bar added a tip at %s" % vp)
			assert_true(sheet._bar._context.text.begins_with("SNAPSHOT · "),
				"a menu with no season lost the snapshot at %s" % vp)
			var left := 1e9
			var lowest := 0.0
			for b in MenuLayout.door_ids(has_match, false):
				var dr: Rect2 = sheet.rect_for(str(b))
				left = minf(left, dr.position.x)
				lowest = maxf(lowest, dr.end.y)
			assert_almost_eq(sheet._bar._context.position.x, left, 0.5,
				"the bar text left the door column at %s" % vp)
			assert_gte(sheet._bar.position.y - lowest, 8.0,
				"the doors crowd the bar at %s" % vp)
			assert_lte(sheet._bar.position.y + sheet._bar.size.y, vp.y - 56.0 + 0.5,
				"the bar entered the reserved band at %s" % vp)


func test_the_menu_and_bar_clear_the_band_and_each_other_at_every_size() -> void:
	var sizes: Array = [Vector2(1280, 720), Vector2(1920, 1080), Vector2(844, 390),
		Vector2(800, 360), Vector2(1097, 507), Vector2(411, 914)]
	var ctx := {"save_open": true, "name": "My Save", "season_label": "2026-27",
		"date": "2026-07-12"}
	for inset in [0.0, 24.0]:
		DisplayCaps.simulate_safe_margins(Vector4(0.0, 0.0, 0.0, inset))
		for vp in sizes:
			for touch in [false, true]:
				for has_match in [false, true]:
					sheet.show_menu(has_match, 0.7, touch, vp, false, ctx)
					var band := Rect2(0.0, vp.y - DisplayCaps.safe_bottom(vp) - 56.0, vp.x, 56.0)
					var rects: Array = []
					for id in MenuLayout.door_ids(has_match, false):
						var r: Rect2 = sheet.rect_for(str(id))
						rects.append([str(id), r])
						assert_false(r.intersects(band),
							"the %s door entered the band at %s" % [id, vp])
						assert_lte(r.end.y, band.position.y + 0.5,
							"the %s door crossed the band at %s" % [id, vp])
					var bar_rect := Rect2(sheet._bar.position, sheet._bar.size)
					if sheet._bar.shown():
						assert_false(bar_rect.intersects(band),
							"the menu bar entered the band at %s" % vp)
						assert_lte(bar_rect.end.y, band.position.y + 0.5,
							"the menu bar crossed the band at %s" % vp)
						for entry in rects:
							assert_lte((entry[1] as Rect2).end.y + 8.0, bar_rect.position.y + 0.01,
								"the %s door crowded the bar at %s" % [entry[0], vp])
					for i in range(rects.size()):
						for j in range(i + 1, rects.size()):
							assert_false((rects[i][1] as Rect2).intersects(rects[j][1] as Rect2),
								"%s overlaps %s at %s" % [rects[i][0], rects[j][0], vp])
	DisplayCaps.clear_simulated_safe_margins()


func test_the_menu_bar_hides_before_the_doors_shrink_on_a_short_window() -> void:
	sheet.show_menu(true, 0.7, false, Vector2(640, 300), false,
		{"save_open": false, "name": "", "season_label": "", "date": "2026-12-10"})
	assert_false(sheet._bar.shown(), "the bar stayed on a window too short for its doors")
	var band := Rect2(0.0, 300.0 - 56.0, 640.0, 56.0)
	for id in MenuLayout.door_ids(true, false):
		var r: Rect2 = sheet.rect_for(str(id))
		assert_gte(r.size.y, MenuLayout.DOOR_FLOOR,
			"the %s door shrank below its floor" % id)
		assert_lte(r.end.y, band.position.y + 0.5, "the %s door entered the band" % id)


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
	sheet.open(0.7, true, Prefs.DEFAULT_MODE, Prefs.DEFAULT_CURRENCY, vp != DESKTOP, vp)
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
	for code in MarketCurrency.ordered_codes():
		var cid: String = "currency:%s" % str(code)
		var hit: String = sheet.button_at(sheet.rect_for(cid).get_center())
		assert_eq(hit, cid, "settings currency door %s missed at %s" % [code, vp])
		if not ids.has(hit):
			ids.append(hit)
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
		"fast_mode": false}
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
	for code in MarketCurrency.ordered_codes():
		assert_true(desk.has("currency:%s" % str(code)),
			"desktop settings lost currency %s" % str(code))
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


func vp() -> Vector2:
	return game.menus.shell.design_vp()


func menu() -> MenuScreen:
	return game.menus.shell.menu


func door(id: String) -> Rect2:
	return menu().rect_for(id)


func press(id: String) -> void:
	var r := door(id)
	assert_gt(r.size.x, 0.0, "the %s door is not on the menu" % id)
	game.menus.shell.click(r.get_center())


func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)


func load_season() -> void:
	game.menus.league.open_save(SLUG)
	assert_not_null(game.menus.league.season, "the save did not load a season")
	game.menus.open_menu()


func test_a_cold_start_keeps_the_seven_door_menu() -> void:
	assert_eq(MenuLayout.door_ids(false, false).size(), 7, "a cold start changed its door count")
	assert_eq(MenuLayout.primary_id(false, false), "start", "a cold start lost Start Sim's gold")
	assert_eq(door("resume_season").size.x, 0.0, "a cold-start menu offered a resume door")
	assert_gt(door("start").size.x, 0.0, "the start door is missing")


func test_a_loaded_season_adds_the_resume_door() -> void:
	load_season()
	assert_true(game.menus.shell.has_season, "the shell does not know a season waits")
	var ids := MenuLayout.door_ids(false, true)
	assert_eq(str(ids[0]), "resume_season", "Resume Season is not the leading door")
	assert_eq(ids.size(), 8, "a season-waiting menu lost a door")
	var r := door("resume_season")
	assert_gt(r.size.x, 0.0, "the season-waiting menu has no Resume Season door")
	assert_gte(r.size.y, MenuLayout.DOOR_MIN, "the Resume Season door is under the tap floor")
	assert_eq(menu().button_at(r.get_center(), vp()), "resume_season", "Resume Season does not hit")
	assert_eq(game.menus.shell.button_at(r.get_center()), "resume_season", "the shell did not route the door")


func test_the_season_door_is_the_gold_door_and_enter_returns_to_the_hub() -> void:
	load_season()
	assert_eq(MenuLayout.primary_id(false, true), "resume_season", "Resume Season is not primary")
	assert_eq(str(MenuLayout.door_hints(false, true)["resume_season"]), "ENTER",
		"Resume Season has no confirm key")
	assert_eq(str(MenuLayout.door_hints(false, true)["start"]), "T", "Start Sim lost its key")
	var ctx := StatusContext.season_context(game.menus.league.season)
	var save_line := StatusBarLayout.context(true, str(ctx.get("name", "")),
		str(ctx.get("season_label", "")), str(ctx.get("date", "")))
	assert_eq(game.menus.shell.menu._bar._context.text, save_line,
		"a loaded season's menu bar did not name the save")
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter was not taken by the menu")
	assert_false(game.menus.shell.visible, "Enter left the menu over the season")
	assert_true(game.menus.league.is_open(), "Enter did not reopen the season")
	assert_eq(game.menus.league.screen.mode, LeagueModes.MODE_HUB, "Enter did not land on the hub")
	assert_false(game.select_open, "Enter opened the fixture picker instead")


func test_a_waiting_match_keeps_gold_and_the_season_sits_one_row_under() -> void:
	load_season()
	game.match_started = true
	game.menus.open_menu()
	var ids := MenuLayout.door_ids(true, true)
	assert_eq(ids.size(), 9, "a match and a season lost a door")
	assert_eq(str(ids[0]), "resume", "a waiting match lost its gold door")
	assert_eq(str(ids[1]), "resume_season", "Resume Season is not one row under Resume Match")
	assert_eq(MenuLayout.primary_id(true, true), "resume", "the match lost the gold door to the season")
	assert_eq(str(MenuLayout.door_hints(true, true)["resume"]), "ENTER", "Resume Match lost Enter")
	assert_eq(str(MenuLayout.door_hints(true, true)["resume_season"]), "R", "Resume Season has no key")
	assert_true(game.menus.shell.menu._bar.shown(), "the season menu hid its status bar")
	var menu_doors := MenuLayout.door_rects(vp(), true, true)
	var first: Rect2 = menu_doors[0]["rect"]
	var second: Rect2 = menu_doors[1]["rect"]
	assert_false(first.intersects(second), "Resume Season overlaps Resume Match")
	assert_true(game.menus.shell.key(KEY_R), "R was not taken by the menu")
	assert_true(game.menus.league.is_open(), "R did not reopen the season")
	assert_false(game.menus.shell.visible, "R left the menu over the season")
	game.match_started = false


func test_nine_doors_stay_on_every_handset() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for size in [Vector2(1600, 900), Vector2(1280, 800), Vector2(1024, 600),
			Vector2(913, 411), Vector2(800, 480), Vector2(640, 360), Vector2(640, 300),
			Vector2(411, 914), Vector2(375, 812)]:
		var sheet := MenuLayout.layout(size, true, true, bold)
		var doors: Array = sheet["doors"]
		assert_eq(doors.size(), 9, "a door went missing at %s" % size)
		var top := 1e9
		for i in range(doors.size()):
			var r: Rect2 = doors[i]["rect"]
			top = minf(top, r.position.y)
			assert_gte(r.size.y, MenuLayout.DOOR_FLOOR, "a door is unplayably short at %s" % size)
			assert_lte(r.size.y, MenuLayout.DOOR_MAX, "a door grew past its cap at %s" % size)
			assert_gte(r.position.x, 0.0, "a door starts off-screen at %s" % size)
			assert_lte(r.end.x, size.x + 0.01, "a door runs off the right at %s" % size)
			assert_lte(r.end.y, size.y + 0.01, "a door runs off the bottom at %s" % size)
			for j in range(i + 1, doors.size()):
				assert_false(r.intersects(doors[j]["rect"] as Rect2),
					"%s overlaps %s at %s" % [doors[i]["id"], doors[j]["id"], size])
		if size.y >= 360.0:
			for r in doors:
				assert_gte((r["rect"] as Rect2).size.y, MenuLayout.DOOR_MIN,
					"a handset lost the tap floor at %s" % size)
		var title: Dictionary = sheet["title"]
		if int(title["size"]) > 0:
			var foot: float = float(title["foot"])
			assert_lte(float(title["y"]) + foot, top - MenuLayout.TITLE_GAP + 0.01,
				"the title block crosses the column at %s" % size)


func test_new_league_asks_once_while_a_season_waits() -> void:
	load_season()
	press("new_league")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "New League replaced the session silently")
	assert_true(game.menus.shell.confirm.title.begins_with("START A NEW SEASON?"),
		"the confirm asked the wrong question: %s" % game.menus.shell.confirm.title)
	assert_not_null(game.menus.league.season, "the confirm unloaded the season before the answer")
	game.menus.shell.confirm.press("cancel")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "Cancel did not return to the menu")
	assert_not_null(game.menus.league.season, "Cancel dropped the waiting season")
	assert_gt(door("resume_season").size.x, 0.0, "the resume door left after a cancelled confirm")
	press("new_league")
	game.menus.shell.confirm.press("confirm")
	assert_true(game.menus.league.is_open(), "Confirm did not open the wizard")
	assert_eq(game.menus.league.screen.mode, LeagueModes.MODE_WIZARD, "Confirm did not land on the wizard")
	assert_false(game.menus.shell.visible, "the menu stayed over the wizard")


func test_the_new_league_key_asks_the_same_question() -> void:
	load_season()
	assert_true(game.menus.shell.key(KEY_N), "N was not taken by the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "N skipped the confirm over a live season")
	game.menus.shell.key(KEY_ESCAPE)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "Esc did not cancel the new-season confirm")


func test_enter_answers_the_new_season_confirm() -> void:
	load_season()
	assert_true(game.menus.shell.key(KEY_N), "N was not taken by the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "N skipped the confirm over a live season")
	assert_true(game.menus.shell.key(KEY_ENTER), "ENTER was ignored on the new-season confirm")
	assert_true(game.menus.league.is_open(), "ENTER did not confirm the new season")
	assert_eq(game.menus.league.screen.mode, LeagueModes.MODE_WIZARD,
		"ENTER did not land on the wizard")


func test_start_sim_still_detaches_the_waiting_season() -> void:
	load_season()
	press("start")
	assert_true(game.select_open, "Start Sim did not open fixture setup")
	assert_true(game.menus.league.season == null, "Start Sim kept the old season loaded")
	game.selector._dirty = true
	game.selector._sync_view()
	assert_false(bool(game.selector.view.context.get("save_open", false)),
		"the picker kept the detached season's save")
	assert_true(game.selector.view.status_bar._context.text.begins_with("SNAPSHOT · "),
		"the picker bar lost the snapshot after Start Sim")
	game._close_select()
	game.menus.open_menu()
	assert_eq(door("resume_season").size.x, 0.0, "the resume door outlived the detached season")
	assert_gt(door("start").size.x, 0.0, "Start Sim left the menu")


func test_a_friendly_with_a_loaded_season_shows_that_save_in_the_picker() -> void:
	load_season()
	game.open_select()
	game.selector._dirty = true
	game.selector._sync_view()
	var ctx := StatusContext.season_context(game.menus.league.season)
	assert_true(bool(game.selector.view.context.get("save_open", false)),
		"the friendly picker did not keep the loaded save")
	assert_true(game.selector.view.status_bar._context.text.begins_with(str(ctx.get("name", ""))),
		"the picker bar did not name the loaded save")
	game._close_select()
	game.menus.open_menu()


func test_opening_the_menu_picker_and_dialog_makes_no_queries() -> void:
	load_season()
	PLDatabase.invalidate_caches()
	var before := PLDatabase.query_count
	game.menus.open_menu()
	assert_eq(PLDatabase.query_count - before, 0, "opening the menu queried the database")
	PLDatabase.invalidate_caches()
	before = PLDatabase.query_count
	StatusContext.season_context(game.menus.league.season)
	StatusContext.snapshot_context()
	assert_eq(PLDatabase.query_count - before, 0, "the status context queried the database")
	PLDatabase.invalidate_caches()
	before = PLDatabase.query_count
	game.open_select(true)
	assert_eq(PLDatabase.query_count - before, 0, "opening the picker queried the database")
	game._close_select()
	PLDatabase.invalidate_caches()
	before = PLDatabase.query_count
	game.menus.open_menu()
	game.menus.ask_quit()
	assert_eq(PLDatabase.query_count - before, 0, "opening a dialog queried the database")
