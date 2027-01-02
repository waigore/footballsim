extends GdToolsTest


const HANDSETS := [
	Vector2(1600, 900), Vector2(1280, 800), Vector2(1024, 600),
	Vector2(913, 411), Vector2(800, 480), Vector2(640, 360), Vector2(640, 300),
	Vector2(411, 914), Vector2(375, 812),
]

var PREFS := TestScratch.file("test_menu_nav_issue36.cfg")

var game = null

func before_all() -> void:
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.shell.prefs_path = PREFS
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


	game.menus.restore_hud()
	game.menus.open_menu()

func after_all() -> void:
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	if is_instance_valid(game):
		game.queue_free()

func vp() -> Vector2:
	return game.menus.shell.design_vp()

func door(id: String, has_match_now: bool = false) -> Rect2:
	var waiting: bool = has_match_now or bool(game.menus.shell.has_match)
	var menu: MenuScreen = game.menus.shell.menu
	if waiting != bool(menu.has_match):
		menu.has_match = waiting
		menu.settle(vp())
	return menu.rect_for(id)

func press(r: Rect2) -> void:
	game.menus.shell.click(r.position + r.size * 0.5)

func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)


func test_cold_start_opens_the_main_menu() -> void:
	game.menus.open_menu()
	assert_true(game.menus.active(), "the shell is not active on a cold start")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "the shell is not showing the menu")
	assert_true(game.paused, "the match behind the menu must be paused")
	assert_false(game.hud_layer.visible, "the match HUD is visible under the menu")
	assert_true(game.menus.shell.music.wanted, "the menu did not ask for its music")

func test_the_menu_doors_are_tappable_and_inside_the_screen() -> void:
	for size in [Vector2(1600, 900), Vector2(913, 411), Vector2(640, 300)]:
		var rects := MenuLayout.door_rects(size, true)
		assert_eq(rects.size(), 8, "the menu is missing a door at %s" % size)
		for b in rects:
			var r: Rect2 = b["rect"]
			assert_gte(r.size.y, 44.0, "a door is too short to tap at %s" % size)
			assert_gte(r.position.x, 0.0, "a door starts off-screen at %s" % size)
			assert_lte(r.end.x, size.x, "a door runs off the right edge at %s" % size)
			assert_lte(r.end.y, size.y, "a door runs off the bottom at %s" % size)


func test_the_title_block_never_crosses_the_door_column() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for size in HANDSETS:
		for doors in [false, true]:
			var sheet := MenuLayout.layout(size, doors, false, bold)
			assert_eq(sheet["doors"].size(), 8 if doors else 7, "a door is missing at %s" % size)
			var top := 1e9
			for b in sheet["doors"]:
				var r: Rect2 = b["rect"]
				assert_gte(r.size.y, 44.0, "a door is too short to tap at %s" % size)
				assert_lte(r.end.x, size.x + 0.01, "a door runs off the right edge at %s" % size)
				assert_lte(r.end.y, size.y + 0.01, "the column runs off the bottom at %s" % size)
				top = minf(top, r.position.y)
			var title: Dictionary = sheet["title"]
			if int(title["size"]) == 0:
				continue
			var y: float = float(title["y"])
			assert_gte(y - float(title["size"]), MenuLayout.TITLE_AIR - 0.01,
				"the wordmark is clipped at the top at %s" % size)
			var foot: float = y + float(title["foot"])
			assert_lte(foot, top - MenuLayout.TITLE_GAP + 0.01,
				"the title block crosses the first door at %s (6 doors: %s)" % [size, doors])
			assert_lte(UiChrome.wordmark_width(int(title["size"]), bold),
				size.x - 2.0 * clampf(size.x * 0.07, 24.0, 96.0) + 0.01,
				"the wordmark runs off the sheet at %s" % size)


func test_a_landscape_phone_keeps_the_tagline_over_the_doors() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for size in [Vector2(1024, 600), Vector2(913, 411), Vector2(800, 480)]:
		for doors in [false, true]:
			var title: Dictionary = MenuLayout.layout(size, doors, false, bold)["title"]
			assert_gt(int(title["size"]), 0, "the phone menu lost its wordmark at %s" % size)
			assert_true(bool(title["tagline"]),
				"the phone menu lost its tagline at %s (6 doors: %s)" % [size, doors])


func test_a_short_window_gives_up_the_wordmark_only_at_the_last() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var short_phone: Dictionary = MenuLayout.layout(Vector2(640, 360), true, false, bold)["title"]
	assert_gt(int(short_phone["size"]), 0, "a 360-unit handset lost its wordmark")
	assert_false(bool(short_phone["tagline"]), "a 360-unit handset kept a tagline it has no room for")
	var scrunched: Dictionary = MenuLayout.layout(Vector2(640, 300), false, false, bold)["title"]
	assert_gt(int(scrunched["size"]), 0, "a five-door 300-unit window lost its wordmark")
	assert_lte(int(scrunched["size"]), 48, "a 300-unit window kept a wordmark too tall for it")
	var cramped := MenuLayout.layout(Vector2(640, 300), true, false, bold)
	var first: Rect2 = cramped["doors"][0]["rect"]
	var second: Rect2 = cramped["doors"][1]["rect"]
	assert_eq(first.position.y, second.position.y, "a short window did not pair its doors")
	assert_gt(second.position.x, first.end.x, "the paired doors overlap")
	for b in cramped["doors"]:
		assert_gte((b["rect"] as Rect2).size.y, 44.0, "the too-short window shrank a door instead")

func test_start_sim_opens_the_fixture_sheet_and_back_returns_to_the_menu() -> void:
	game.menus.open_menu()
	press(door("start"))
	assert_true(game.select_open, "Start Sim did not open fixture setup")
	assert_true(game.selector.back_to_menu, "the fixture sheet does not offer the menu as its exit")
	assert_false(game.menus.shell.visible, "the menu stayed on top of fixture setup")
	assert_true(game.hud_layer.visible == false, "the match HUD showed under fixture setup")
	assert_true(game.menus.shell.music.wanted, "the pre-match music stopped on the way to fixture setup")
	game._close_select()
	assert_false(game.select_open, "Back did not close fixture setup")
	assert_true(game.menus.active(), "Back did not return to the main menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "Back did not land on the menu")

func test_kick_off_opens_the_briefing_then_closes_the_shell_and_stops_the_music() -> void:
	game.open_select(true)
	game._on_fixture_confirmed("ENG-ARS1", "ENG-LIV1")

	assert_true(TestBriefing.is_open(game), "KICK OFF skipped the pre-match briefing")
	assert_true(TestBriefing.kick(game), "the briefing's KICK OFF did not start the match")
	assert_false(game.menus.active(), "the shell stayed up after kick-off")
	assert_true(game.match_started, "the match was not marked started")
	assert_true(game.hud_layer.visible, "the match HUD did not come back for kick-off")
	assert_false(game.paused, "the match stayed paused for kick-off")
	assert_false(game.menus.shell.music.wanted, "menu music is still wanted under the match")
	assert_eq(game.home_id, "ENG-ARS1", "the confirmed home side did not take")


func test_escape_on_the_match_raises_a_confirm_and_cancel_returns() -> void:
	game.menus.close()
	game.hud_layer.visible = true
	key(KEY_ESCAPE)
	assert_true(game.menus.active(), "Esc quit without confirming")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "Esc did not raise the quit confirm")
	game.menus.shell.key(KEY_ESCAPE)
	assert_false(game.menus.active(), "cancelling the quit confirm left the shell up")
	assert_true(game.hud_layer.visible, "cancelling the quit confirm hid the match")


func test_the_confirm_doors_take_a_real_mouse_click() -> void:
	game.menus.open_menu()
	game.menus.shell.nav.open_quit_confirm()
	var cancel: Vector2 = game.menus.shell.confirm.rect_for("cancel").get_center()
	_mouse_drag(cancel)
	assert_true(game.menus.shell.confirm._no.hover, "hovering the cancel door did not light it")
	assert_false(game.menus.shell.confirm._ok.hover, "the confirm door lit with the pointer elsewhere")
	_mouse_press(cancel)
	_mouse_release(cancel)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "a real click on cancel left the confirm up")

func test_the_menu_quit_door_asks_first() -> void:
	game.menus.open_menu()
	press(door("quit"))
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "Quit skipped the confirm")
	var d: Rect2 = game.menus.shell.confirm.rect_for("confirm")
	assert_gte(d.size.y, 44.0, "the quit button is too short to tap")
	game.menus.shell.click(game.menus.shell.confirm.rect_for("cancel").position)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "cancelling the quit confirm did not return to the menu")

func test_escape_on_the_menu_asks_before_quitting() -> void:
	game.menus.open_menu()
	key(KEY_ESCAPE)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "Esc on the menu skipped the confirm")
	key(KEY_ESCAPE)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "the second Esc did not cancel")


func test_enter_presses_the_focused_door_and_the_arrows_move_the_ring() -> void:
	game.menus.open_menu()
	game.menus.shell.nav.open_quit_confirm()
	var sheet: ConfirmSheet = game.menus.shell.confirm
	assert_eq(sheet.focused(), "confirm", "the red door was not the focused door")
	assert_true(game.menus.shell.key(KEY_RIGHT), "RIGHT was ignored on the confirm")
	assert_eq(sheet.focused(), "cancel", "RIGHT did not move the focus to cancel")
	assert_true(sheet._no.focused and not sheet._ok.focused, "the ring did not follow the focus")
	assert_true(game.menus.shell.key(KEY_ENTER), "ENTER was ignored on the confirm")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"ENTER on the focused cancel did not cancel the quit")


func test_settings_volume_applies_immediately_and_persists() -> void:
	game.menus.open_menu()
	press(door("settings"))
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_SETTINGS, "Settings is not reachable from the menu")
	var sheet = game.menus.shell.settings
	var track: Rect2 = sheet.rect_for("track")
	var point := Vector2(track.position.x + track.size.x * 0.8, track.position.y + track.size.y * 0.5)
	game.menus.shell.click(point)
	assert_almost_eq(game.menus.shell.volume, 0.8, 0.03, "clicking the track did not set the volume")
	assert_almost_eq(game.menus.shell.music.volume, game.menus.shell.volume, 0.001, "the player did not follow the slider")
	assert_almost_eq(Prefs.load_bgm(PREFS), game.menus.shell.volume, 0.001, "the volume was not saved")
	game.menus.shell.click(sheet.rect_for("minus").get_center())
	assert_almost_eq(game.menus.shell.volume, 0.7, 0.03, "the minus door did not step the volume down")
	game.menus.shell.click(sheet.rect_for("plus").get_center())
	assert_almost_eq(game.menus.shell.volume, 0.8, 0.03, "the plus door did not step the volume up")
	press(sheet.rect_for("back"))
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "Back from settings did not return to the menu")
	press(door("settings"))
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_SETTINGS, "Settings did not reopen from the menu")
	game.menus.shell.nav.open_menu(true)
	assert_almost_eq(game.menus.shell.volume, 0.8, 0.03, "the saved volume did not survive reopening the menu")

func test_zero_volume_is_silent_music_but_a_real_setting() -> void:
	game.menus.shell.nav.set_volume(0.0)
	assert_true(game.menus.shell.music.is_silent(), "0% did not mute the player")
	assert_almost_eq(Prefs.load_bgm(PREFS), 0.0, 0.0001, "0% was not saved")
	game.menus.shell.nav.set_volume(1.4)
	assert_almost_eq(game.menus.shell.volume, 1.0, 0.0001, "an over-loud value was not clamped")
	game.menus.shell.nav.set_volume(0.7)


func test_settings_currency_click_saves_only_the_currency() -> void:
	var bgm: float = Prefs.load_bgm(PREFS)
	var hud: bool = Prefs.load_hud(PREFS)
	var mode: String = Prefs.load_mode(PREFS)
	Prefs.save_bgm(0.42, PREFS)
	Prefs.save_hud(false, PREFS)
	Prefs.save_mode("goals", PREFS)
	Prefs.save_currency("GBP", PREFS)
	game.menus.open_menu()
	game.menus.open_settings()
	var shell = game.menus.shell
	var sheet = shell.settings
	assert_eq(shell.currency, "GBP", "settings did not read the saved currency")
	shell.click(sheet.rect_for("currency:EUR").get_center())
	assert_eq(shell.currency, "EUR", "the euro segment did not take")
	assert_eq(Prefs.load_currency(PREFS), "EUR", "the euro segment did not save")
	var prefs: SettingsPrefsCard = sheet.card.prefs
	for i in range(prefs.currency_segments.size()):
		var seg: SegmentButton = prefs.currency_segments[i]
		assert_eq(seg.chosen, str(prefs.currency_codes[i]) == "EUR",
			"the highlight did not move to EUR")
	assert_almost_eq(Prefs.load_bgm(PREFS), 0.42, 0.001, "switching currency moved the volume")
	assert_false(Prefs.load_hud(PREFS), "switching currency moved the HUD choice")
	assert_eq(Prefs.load_mode(PREFS), "goals", "switching currency moved the match view")
	shell.nav.set_currency("ZZZ")
	assert_eq(shell.currency, "EUR", "an unknown currency was accepted")
	game.menus.open_menu()
	game.menus.open_settings()
	assert_eq(shell.currency, "EUR", "the saved currency did not survive reopening")
	assert_eq(Prefs.load_currency(PREFS), "EUR", "the saved currency did not survive a reload")
	Prefs.save_currency("GBP", PREFS)
	Prefs.save_bgm(bgm, PREFS)
	Prefs.save_hud(hud, PREFS)
	Prefs.save_mode(mode, PREFS)


func test_the_hud_menu_door_returns_to_the_menu() -> void:
	game.menus.close()
	game.hud_layer.visible = true
	game.paused = false
	game.hud.queue_redraw()
	await get_tree().process_frame
	var door_rect := Rect2()
	for b in game.hud.buttons:
		if str(b["id"]) == "menu":
			door_rect = b["rect"]
	assert_gt(door_rect.size.x, 0.0, "the HUD has no menu door")
	game._click((door_rect.position + door_rect.size * 0.5) * game.hud_scale)
	assert_true(game.menus.active(), "the HUD menu door did not open the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "the HUD door did not land on the menu")
	assert_true(game.paused, "the match was not paused behind the menu")

func test_resume_is_offered_only_while_a_match_waits() -> void:
	game.match_started = true
	game.menus.open_menu()
	var ids: Array = []
	var menu: MenuScreen = game.menus.shell.menu
	for id in MenuLayout.door_ids(true):
		if menu.rect_for(str(id)).size.x > 0.0:
			ids.append(str(id))
	assert_true(ids.has("resume"), "a waiting match has no resume door")
	press(door("resume", true))
	assert_false(game.menus.active(), "Resume did not leave the menu")
	assert_false(game.paused, "Resume did not unpause the match")
	assert_true(game.hud_layer.visible, "Resume did not bring the HUD back")
	assert_false(game.menus.shell.music.wanted, "menu music kept playing after Resume")


func test_a_waiting_match_makes_resume_the_gold_door() -> void:
	game.match_started = true
	game.menus.open_menu()
	assert_eq(str(MenuLayout.door_ids(true)[0]), "resume", "Resume is not the leading door")
	assert_eq(MenuLayout.primary_id(true), "resume", "the waiting menu did not make Resume primary")
	assert_eq(MenuLayout.primary_id(false), "start", "a cold start lost Start Sim's gold")
	assert_eq(str(MenuLayout.door_hints(true)["resume"]), "ENTER", "Resume does not carry the confirm key")
	assert_eq(str(MenuLayout.door_hints(true)["start"]), "T", "Start Sim has no keyboard path beside Resume")

func test_enter_returns_to_the_waiting_match() -> void:
	game.match_started = true
	game.paused = true
	game.menus.open_menu()
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter was not taken by the menu")
	assert_false(game.select_open, "Enter opened the fixture picker over a waiting match")
	assert_false(game.menus.active(), "Enter left the menu up")
	assert_false(game.paused, "Enter did not unpause the waiting match")
	assert_true(game.hud_layer.visible, "Enter resumed without the match HUD")


func test_start_sim_keeps_a_key_beside_resume() -> void:
	game.match_started = true
	game.menus.open_menu()
	assert_true(game.menus.shell.key(KEY_T), "T did not press Start Sim")
	assert_true(game.select_open, "T did not open fixture setup")
	assert_false(game.menus.active(), "the menu stayed over fixture setup")
	game._close_select()

	game.match_started = false
	game.menus.open_menu()
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter did not start from a cold-start menu")
	assert_true(game.select_open, "a cold-start Enter did not open fixture setup")
	game._close_select()


func test_the_still_track_always_covers_the_screen() -> void:
	var size := Vector2(1600, 900)
	for t in [0.0, 1.0, 5.5, 10.9, 11.1, 22.0, 54.5]:
		for i in range(MenuStills.COUNT):
			var r := MenuStills.ken_rect(size, i, t)
			assert_lte(r.position.x, 0.0, "a still exposes the left edge at t=%s" % t)
			assert_lte(r.position.y, 0.0, "a still exposes the top edge at t=%s" % t)
			assert_gte(r.end.x, size.x, "a still exposes the right edge at t=%s" % t)
			assert_gte(r.end.y, size.y, "a still exposes the bottom edge at t=%s" % t)

func test_the_crossfade_and_still_rotation_are_bounded() -> void:
	assert_almost_eq(MenuStills.fade_alpha(0.0), 0.0, 0.001, "a fresh still should be fully opaque")
	assert_almost_eq(MenuStills.fade_alpha(MenuStills.SLOT - 0.01), 1.0, 0.01, "the crossfade never finished")
	assert_eq(MenuStills.current(0.0), 0, "the first still is not first")
	assert_eq(MenuStills.current(MenuStills.SLOT), 1, "the track did not advance")
	assert_eq(MenuStills.next(0.0), 1, "the crossfade target is wrong")
	assert_eq(MenuStills.current(MenuStills.SLOT * float(MenuStills.COUNT)), 0, "the track did not wrap")

func test_the_shell_draws_every_sheet_headless() -> void:
	game.menus.open_menu()
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	game.menus.open_settings()
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	game.menus.shell.nav.open_quit_confirm()
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "the quit sheet was not the drawn pose")
	game.menus.shell.nav.cancel_confirm()

func test_the_product_is_named_football_sim() -> void:
	assert_eq(str(ProjectSettings.get_setting("application/config/name")), "Football Sim", "the window/product name was not renamed")
	assert_eq(UiChrome.PRODUCT_FULL, "Football Sim", "the shared product string is stale")
	var fonts := UiChrome.fonts()
	assert_not_null(fonts["bold"], "the shared bold font failed to load")
	assert_not_null(fonts["med"], "the shared medium font failed to load")
	assert_not_null(fonts["body"], "the shared body font failed to load")

func test_the_dev_flags_pose_the_shell() -> void:
	var cap := DevCapture.new()
	cap.parse(game, ["--menu", "--settings", "--quit-confirm"])
	assert_true(cap.open_menu, "--menu did not parse")
	assert_true(cap.open_settings, "--settings did not parse")
	assert_true(cap.open_confirm, "--quit-confirm did not parse")


func _mouse_press(p: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = p * game.menus.shell.ui_scale
	game._input(ev)

func _mouse_release(p: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = false
	ev.position = p * game.menus.shell.ui_scale
	game._input(ev)

func _mouse_drag(p: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = p * game.menus.shell.ui_scale
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	game._input(ev)

func test_the_settings_bar_drags_and_steps() -> void:
	game.menus.open_menu()
	press(door("settings"))
	var track: Rect2 = game.menus.shell.settings.rect_for("track")
	var start := Vector2(track.position.x + track.size.x * 0.5, track.position.y + 2.0)
	_mouse_press(start)
	assert_almost_eq(game.menus.shell.volume, 0.5, 0.04, "pressing the track did not set half volume")
	_mouse_drag(Vector2(track.position.x + track.size.x * 0.2, track.position.y + 2.0))
	assert_almost_eq(game.menus.shell.volume, 0.2, 0.04, "dragging the track did not follow the pointer")
	_mouse_release(Vector2(track.position.x + track.size.x * 0.2, track.position.y + 2.0))
	assert_false(game.menus.shell.settings.dragging, "releasing the slider left it dragging")
	game.menus.shell.nav.set_volume(0.7)

func test_keyboard_walks_every_sheet() -> void:
	game.menus.shell.nav.open_menu(false)
	game.menus.shell.nav.set_volume(0.5)
	assert_true(game.menus.shell.key(KEY_S), "S did not open settings")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_SETTINGS, "S did not land on settings")
	assert_true(game.menus.shell.key(KEY_LEFT), "left arrow was ignored on settings")
	assert_almost_eq(game.menus.shell.volume, 0.4, 0.03, "left arrow did not step down")
	assert_true(game.menus.shell.key(KEY_RIGHT), "right arrow was ignored on settings")
	assert_almost_eq(game.menus.shell.volume, 0.5, 0.03, "right arrow did not step up")
	assert_true(game.menus.shell.key(KEY_A), "A was ignored on settings")
	assert_almost_eq(game.menus.shell.volume, 0.4, 0.03, "A did not step down")
	assert_true(game.menus.shell.key(KEY_D), "D was ignored on settings")
	assert_almost_eq(game.menus.shell.volume, 0.5, 0.03, "D did not step up")
	assert_false(game.menus.shell.key(KEY_X), "settings took an unrelated key")
	game.menus.open_menu()
	assert_false(game.menus.shell.key(KEY_X), "the menu took an unrelated key")
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter did not start from the menu")
	assert_true(game.select_open, "Enter did not open fixture setup")
	game._close_select()

func test_hit_tests_cover_every_sheet() -> void:
	game.menus.open_menu()
	assert_eq(game.menus.shell.button_at(door("start").get_center()), "start", "the start door did not hit")
	assert_eq(game.menus.shell.button_at(Vector2(-10, -10)), "", "empty space hit a door")
	game.menus.open_settings()
	var sheet = game.menus.shell.settings
	assert_eq(game.menus.shell.button_at(sheet.rect_for("track").get_center()), "track", "the track did not hit")
	assert_eq(game.menus.shell.button_at(sheet.rect_for("minus").get_center()), "minus", "minus did not hit")
	assert_eq(game.menus.shell.button_at(sheet.rect_for("plus").get_center()), "plus", "plus did not hit")
	assert_eq(game.menus.shell.button_at(sheet.rect_for("back").get_center()), "back", "back did not hit")
	game.menus.shell.nav.open_quit_confirm()
	assert_eq(game.menus.shell.button_at(game.menus.shell.confirm.rect_for("confirm").get_center()), "confirm", "quit did not hit")
	assert_eq(game.menus.shell.button_at(game.menus.shell.confirm.rect_for("cancel").get_center()), "cancel", "cancel did not hit")
	assert_false(game.menus.shell.key(KEY_X), "the confirm took an unrelated key")
	game.menus.shell.nav.cancel_confirm()

func test_confirm_from_the_match_dims_the_pitch_and_cancels_back() -> void:
	game.menus.close()
	game.hud_layer.visible = true
	game.menus.shell.nav.open_quit_confirm()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "Esc from the match did not raise the confirm")
	assert_eq(game.menus.shell.prev_screen, AppShell.SCREEN_NONE, "a match-side confirm thinks a menu is underneath")
	assert_eq(game.menus.layer.layer, MenuHost.CONFIRM_LAYER, "the confirm did not move above the chrome")
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	game.menus.shell.nav.cancel_confirm()
	assert_false(game.menus.active(), "cancelling the match-side confirm left the shell up")
	assert_eq(game.menus.layer.layer, MenuHost.SHEET_LAYER, "the shell stayed raised after the cancel")
	assert_true(game.hud_layer.visible, "cancelling the match-side confirm hid the pitch")

func test_an_inactive_shell_swallows_nothing() -> void:
	game.menus.close()
	assert_false(game.menus.shell.click(Vector2(10, 10)), "an inactive shell took a click")
	assert_false(game.menus.shell.key(KEY_ENTER), "an inactive shell took a key")
	assert_false(game.menus.shell.handle_input(InputEventKey.new(), Vector2.ZERO), "an inactive shell took an event")
	assert_false(game.menus.handle_input(InputEventKey.new(), Vector2.ZERO), "the host forwarded input to an inactive shell")

func test_closing_keeps_music_only_for_fixture_setup() -> void:
	game.menus.open_menu()
	assert_true(game.menus.shell.music.wanted, "the menu did not start its music")
	game.menus.shell.nav.close(true)
	assert_true(game.menus.shell.music.wanted, "walking to fixture setup stopped the music")
	game.menus.shell.nav.open_menu(true)
	game.menus.shell.nav.close()
	assert_false(game.menus.shell.music.wanted, "closing the shell kept the music")

func test_the_backdrop_falls_back_and_crossfades() -> void:
	game.menus.open_menu()
	var saved: Array = game.menus.shell.stills
	game.menus.shell.stills = []
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	game.menus.shell.stills = saved
	game.menus.shell.motion = MenuStills.SLOT - 0.2
	game.menus.shell.queue_redraw()
	await get_tree().process_frame
	assert_gt(MenuStills.fade_alpha(game.menus.shell.motion), 0.0, "the crossfade pose drew no incoming still")
	game.menus.shell.motion = 0.0
	game.menus.shell.queue_redraw()
	await get_tree().process_frame

func test_fixture_flags_parse_without_the_scene() -> void:
	var known: Array = PLRepositoryCatalogue.shared().club_ids()
	var f := FixtureArgs.parse(PackedStringArray(["--seed=42", "--home=eng-ars1", "--away=eng-liv1"]), known, {"seed": 1000, "home": "ENG-MUN1", "away": "ENG-MCI1"})
	assert_eq(int(f["seed"]), 42, "the seed flag did not parse")
	assert_eq(str(f["home"]), "ENG-ARS1", "the home flag did not normalise")
	assert_eq(str(f["away"]), "ENG-LIV1", "the away flag did not normalise")
	assert_true(bool(f["given"]), "a given fixture was not marked")
	var bad := FixtureArgs.parse(PackedStringArray(["--home=NOPE"]), known, {"seed": 7, "home": "ENG-MUN1", "away": "ENG-MCI1"})
	assert_eq(str(bad["home"]), "ENG-MUN1", "an unknown club replaced the default side")
	assert_false(bool(bad["given"]), "an unknown club marked the fixture as given")
	assert_eq(int(bad["seed"]), 7, "an untouched seed changed")


func test_new_and_load_league_doors_reach_the_host_actions() -> void:
	game.menus.open_menu()
	press(door("new_league"))
	assert_true(game.menus.league_active(), "New League did not open the wizard through the host")
	game.menus.open_menu()
	press(door("load_league"))
	assert_true(game.menus.league_active(), "Load League did not open the load list through the host")
	game.menus.open_menu()
	game.menus.open_league_menu()
	assert_true(game.menus.league_active(), "open_league_menu did not hand the wizard back")


func test_unavailable_league_host_keeps_menu_on_league_clicks() -> void:
	game.menus.open_menu()
	var league = game.menus.league
	game.menus.league = null
	for id in ["new_league", "load_league"]:
		game.menus.shell.nav.open_menu(false, false)
		press(door(id))
		assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
			"%s hid the menu without a league host" % str(id))
		assert_true(game.menus.shell.visible, "%s hid the shell" % str(id))
	game.menus.shell.nav.open_menu(false, true)
	press(game.menus.shell.menu.rect_for("resume_season"))
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"resume season hid the menu without a league host")
	assert_true(game.menus.shell.visible, "resume season hid the shell")
	game.menus.league = league


func test_unavailable_league_host_keeps_menu_on_league_hotkeys() -> void:
	game.menus.open_menu()
	var league = game.menus.league
	game.menus.league = null
	game.menus.shell.nav.open_menu(false, false)
	assert_true(game.menus.shell.key(KEY_N), "N was ignored on the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"N hid the menu without a league host")
	assert_true(game.menus.shell.key(KEY_L), "L was ignored on the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"L hid the menu without a league host")
	game.menus.shell.nav.open_menu(false, true)
	assert_true(game.menus.shell.key(KEY_R), "R was ignored on the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"R hid the menu without a league host")
	assert_true(game.menus.shell.visible, "league hotkeys hid the shell")
	game.menus.league = league


func test_unavailable_league_host_returns_to_menu_after_new_season_confirm() -> void:
	game.menus.open_menu()
	var league = game.menus.league
	game.menus.league = null
	game.menus.shell.nav.open_menu(false, true)
	game.menus.shell.nav.open_new_league_confirm()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"new season confirm did not open")
	game.menus.shell.confirm.press("confirm")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"unavailable league host left the confirm sheet up")
	assert_true(game.menus.shell.visible, "unavailable league host hid the shell after confirm")
	assert_false(game.menus.shell.confirm.visible,
		"confirm sheet stayed visible after returning to the menu")
	game.menus.league = league


func test_unavailable_league_host_guard_does_not_crash() -> void:
	var host = LeagueHost.new()
	assert_false(host._activate(), "an unattached league host activated a screen")
	host.open_wizard()
	host.open_load()
	host.open_save("slug")
	host.show_season(null)
	host.close()


func test_pose_honours_dev_capture_doors() -> void:
	var settings := DevCapture.new()
	settings.open_settings = true
	game.menus.pose(settings)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_SETTINGS, "pose skipped the settings door")
	var confirm := DevCapture.new()
	confirm.open_confirm = true
	game.menus.pose(confirm)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "pose skipped the quit confirm")
	var fixture := DevCapture.new()
	fixture.open_fixture = true
	game.menus.pose(fixture)
	assert_true(game.select_open, "pose did not open fixture setup")
	game._close_select()


class FakeInput:
	var events: Array = []

	func handle(event: InputEvent) -> bool:
		events.append(event)
		return true


class FakeMenus:
	var opened := 0

	func active() -> bool:
		return false

	func open_menu() -> void:
		opened += 1


class FakeGame:
	var prematch = null
	var wiki_host = null
	var select_open := false
	var menus = null
	var input = FakeInput.new()
	var replay = null
	var skipped := 0

	func _skip() -> void:
		skipped += 1


func reset() -> void:
	if game == null:
		return
	if game.prematch != null:
		game.prematch.close()
	if game.wiki_host != null:
		game.wiki_host.close()
	if game.menus != null:
		game.menus.close()
	game.select_open = false
	game.select_from_menu = false
	game.match_started = false
	game.paused = false
	game.result_hold = false
	game.replay = null
	game.back_stamp = -100000


func back() -> void:
	game.back_stamp = -100000
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)


func test_the_project_lets_the_scene_own_the_phone_back_key() -> void:
	assert_false(bool(ProjectSettings.get_setting("application/config/quit_on_go_back", true)),
		"the engine still quits on a phone back press before the scene sees it")
	reset()
	game.menus.open_menu()
	back()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"back on the main menu did not raise the quit confirmation")
	assert_true(game.menus.shell.visible, "back on the main menu hid the shell")
	back()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"the second back did not cancel the confirmation")


func test_a_sheet_takes_the_press_and_only_the_sheet() -> void:
	var open_sheet := FakeGame.new()
	open_sheet.select_open = true
	assert_eq(BackPress.press(open_sheet), "sheet", "an open sheet did not take the press")
	assert_eq(open_sheet.input.events.size(), 1, "the sheet was handed no event")
	var event = open_sheet.input.events[0]
	assert_true(event is InputEventKey, "the sheet was handed a pointer event")
	assert_eq(event.keycode, KEY_ESCAPE, "the sheet was not handed the back key")
	assert_true(event.pressed, "the back step was handed as a release")
	assert_eq(open_sheet.skipped, 0, "the press reached the match behind the sheet")

	var clip := FakeGame.new()
	clip.replay = "clip"
	assert_eq(BackPress.press(clip), "clip", "a playing clip did not take the press")
	assert_eq(clip.skipped, 1, "the clip was not skipped")
	assert_true(clip.menus == null, "a clip press opened the menu over the replay")

	var idle := FakeGame.new()
	idle.menus = FakeMenus.new()
	assert_eq(BackPress.press(idle), "menu", "a bare match did not step out to the menu")
	assert_eq(idle.menus.opened, 1, "the menu was not opened")


func test_the_guard_takes_one_step_per_press() -> void:
	assert_false(BackPress.allowed(1000, 1299), "a double delivery inside the guard passed")
	assert_true(BackPress.allowed(1000, 1300), "a second press after the guard was swallowed")
	assert_true(BackPress.allowed(-100000, 0), "the first press of a session was swallowed")

	reset()
	game.menus.open_menu()
	game.back_stamp = Time.get_ticks_msec()
	game._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU,
		"one phone press walked two steps (sheet close, then quit)")
	back()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"the press after the guard did not reach the menu")


func test_back_on_the_fixture_picker_returns_to_the_menu() -> void:
	reset()
	game.menus.open_menu()
	game.open_select(true)
	assert_true(game.select_open, "the picker did not open")
	back()
	assert_false(game.select_open, "back left the picker open")
	assert_true(game.menus.active(), "back did not return to the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "back landed on another screen")


func test_back_on_settings_returns_to_the_menu() -> void:
	reset()
	game.menus.open_menu()
	game.menus.open_settings()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_SETTINGS, "settings did not open")
	back()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "back did not leave settings")


func test_back_on_the_briefing_returns_without_kicking_off() -> void:
	reset()
	game.menus.open_menu()
	game.open_select(true)
	game._on_fixture_confirmed("ENG-ARS1", "ENG-LIV1")
	assert_true(TestBriefing.is_open(game), "KICK OFF skipped the briefing")
	back()
	assert_false(TestBriefing.is_open(game), "back left the briefing up")
	assert_false(game.match_started, "back started the match")
	assert_true(game.select_open, "back from the picker's briefing did not return to the picker")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_NONE,
		"back from the briefing left a sheet over the picker")


func test_back_on_the_encyclopedia_closes_it_and_keeps_the_session() -> void:
	reset()
	game.menus.open_menu()
	game.open_select(true)
	game.wiki_host.open_page("league", "")
	assert_true(game.wiki_host.is_open(), "the encyclopedia did not open")
	back()
	assert_false(game.wiki_host.is_open(), "back left the encyclopedia up")
	assert_true(game.select_open, "closing the encyclopedia dropped the picker underneath")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_NONE,
		"back from the encyclopedia left a sheet over the picker")


func test_back_in_a_match_opens_the_menu_instead_of_quitting() -> void:
	reset()
	game.fixture.start("ENG-ARS1", "ENG-LIV1")
	assert_true(game.match_started, "the match did not start")
	var phase := str(game.engine.phase)
	back()
	assert_true(game.menus.active(), "back in a match did not open the menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "back in a match raised another screen")
	assert_true(game.paused, "the match kept playing behind the menu")
	assert_eq(str(game.engine.phase), phase, "back in a match disturbed the match")
	assert_eq(MenuLayout.primary_id(bool(game.menus.shell.has_match)), "resume",
		"the menu back raised does not offer the waiting match")
	back()
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"back on the menu did not ask before leaving the game")
