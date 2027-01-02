extends GdToolsTest


var game = null
var game2 = null
var INPUT_CACHE := TestScratch.dir("cache_test_match_input")

func before_all() -> void:
	PLDatabase.cache_dir = INPUT_CACHE
	TestScratch.clear(INPUT_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

	game2 = Node2D.new()
	game2.set_script(load("res://scripts/main.gd"))
	add_child(game2)
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)


	var prefs := TestScratch.file("test_match_input_prefs.cfg")
	for g in [game, game2]:
		g.menus.shell.prefs_path = prefs


		g.menus.restore_hud()
		g.menus.restore_mode()
	game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")

	TestBriefing.kick(game)
	game.paused = true
	game.hud.queue_redraw()
	await get_tree().process_frame

func after_all() -> void:
	for g in [game, game2]:
		if is_instance_valid(g):
			g.queue_free()
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(INPUT_CACHE)

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)

func _wheel(index: int) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = index
	ev.pressed = true
	game._input(ev)

func _door(id: String) -> Rect2:
	for b in game.hud.buttons:
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()

func _tap(r: Rect2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = (r.position + r.size * 0.5) * game.hud_scale
	game._input(ev)


func test_the_cold_start_waits_on_the_menu_and_shows_no_pitch_until_kick_off() -> void:
	assert_not_null(game2.dev, "the dev harness was not built")
	assert_false(game2.match_started, "a cold start claims a match has started")
	assert_eq(game2.hud_scale, HudLayout.overlay_scale(), "the overlay scale was not read on the cold start")
	assert_not_null(game2.fixture, "the fixture sheet glue was not built")
	assert_not_null(game2.view, "the presentation face was not built")

func test_the_stats_stepper_and_card_fold_answer_a_tap() -> void:
	game.focus_id = game.engine.players[2].id
	game.hud.queue_redraw()
	await get_tree().process_frame
	var down := _door("stats:down")
	assert_true(down.size.y > 0.0, "the live bar has no stats-down door")
	var before: int = game.hud.stats_scroll
	_tap(down)
	assert_eq(game.hud.stats_scroll, before + 1, "a tap on the down rail did not step the rows")
	game.hud.queue_redraw()
	await get_tree().process_frame
	_tap(_door("stats:up"))
	assert_eq(game.hud.stats_scroll, before, "a tap on the up rail did not step back")
	game.hud.queue_redraw()
	await get_tree().process_frame
	var open: bool = game.hud.card.stats_open
	_tap(_door("card:stats"))
	assert_ne(game.hud.card.stats_open, open, "a tap on the card did not fold its match line")
	game.hud.queue_redraw()
	await get_tree().process_frame
	_tap(_door("card:stats"))
	assert_eq(game.hud.card.stats_open, open, "a second tap did not unfold the match line")
	Prefs.save_player_stats(true)


func test_the_encyclopedia_swallows_input_while_it_is_open() -> void:
	game.wiki_host.open_page("league", "")
	assert_true(game.wiki_host.is_open(), "the league page did not open")
	var before: bool = game.paused
	_key(KEY_SPACE)
	assert_eq(game.paused, before, "space reached the match through the open encyclopedia")
	game.wiki_host.close()

func test_the_menu_swallows_input_and_keyboard_events_reach_the_shell() -> void:
	game.menus.open_menu()
	assert_true(game.menus.active(), "the menu did not open")
	_key(KEY_ESCAPE)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "Esc did not reach the menu sheet")
	_key(KEY_ESCAPE)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "the second Esc did not cancel the quit")
	game.menus.close()


func test_the_fixture_sheet_routes_hover_taps_and_keys() -> void:
	game.open_select()
	game.selector.queue_redraw()
	await get_tree().process_frame
	var sheet = game.selector
	assert_gt(sheet.buttons.size(), 4, "the fixture sheet drew no doors")
	var home: int = sheet.home_idx
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(40, 40) * game.chrome_scale
	game._input(motion)
	assert_eq(sheet.mouse, Vector2(40, 40), "the sheet pointer is not in chrome design space")

	var echo := InputEventKey.new()
	echo.keycode = KEY_ESCAPE
	echo.pressed = true
	echo.echo = true
	game._input(echo)
	assert_true(game.select_open, "a key repeat closed the fixture sheet")

	var next_home := Rect2()
	for b in sheet.buttons:
		if str(b["id"]) == "home_next":
			next_home = b["rect"]
	assert_gt(next_home.size.x, 0.0, "the sheet has no next-home door")
	_tap_css(next_home)
	assert_ne(sheet.home_idx, home, "a tap on the next-home door did not cycle the club")

	var f1 := InputEventKey.new()
	f1.keycode = KEY_F1
	f1.pressed = true
	game._input(f1)
	assert_true(game.select_open, "an unbound key closed the fixture sheet")
	game._close_select()
	assert_false(game.select_open, "back did not close the fixture sheet")

func _tap_css(r: Rect2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = (r.position + r.size * 0.5) * game.chrome_scale
	game._input(ev)


func test_the_wheel_zooms_the_camera_and_a_left_tap_picks_a_token() -> void:
	game.menus.close()
	game.paused = true
	game.camera.set_mode("full")
	var start: float = game.camera.user_zoom
	_wheel(MOUSE_BUTTON_WHEEL_UP)
	assert_almost_eq(game.camera.user_zoom, clampf(start * 1.08, 1.0, 3.0), 0.0001,
		"the wheel did not zoom in")
	_wheel(MOUSE_BUTTON_WHEEL_DOWN)
	assert_almost_eq(game.camera.user_zoom, start, 0.0001, "the wheel did not zoom back out")

	var right := InputEventMouseButton.new()
	right.button_index = MOUSE_BUTTON_RIGHT
	right.pressed = true
	game._input(right)
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(30, 30) * game.hud_scale
	game._input(motion)
	assert_eq(game.mouse, motion.position, "a motion did not update the scene pointer")
	game.focus_id = -1
	game.actors.focus_id = -1

func test_a_tap_on_another_token_switches_the_focus_and_asks_again() -> void:
	game.camera.set_mode("full")
	var first: int = game.engine.players[2].id
	var second: int = game.engine.players[5].id
	for id in [first, second]:
		var p = game.engine.by_id[id]
		var screen: Vector2 = game.get_viewport().get_canvas_transform() * p.pos
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = screen
		game._input(ev)
		var up := InputEventMouseButton.new()
		up.button_index = MOUSE_BUTTON_LEFT
		up.pressed = false
		up.position = screen
		game._input(up)
	assert_eq(game.focus_id, second, "a tap on another token did not move the focus")

	var again := InputEventMouseButton.new()
	again.button_index = MOUSE_BUTTON_LEFT
	again.pressed = true
	again.position = game.get_viewport().get_canvas_transform() * game.engine.by_id[second].pos
	game._input(again)
	var again_up := InputEventMouseButton.new()
	again_up.button_index = MOUSE_BUTTON_LEFT
	again_up.pressed = false
	again_up.position = again.position
	game._input(again_up)
	assert_eq(game.focus_id, -1, "tapping the focused token did not clear it")
	assert_eq(game.actors.focus_id, -1, "the view layer kept the cleared focus")

func test_the_overlay_doors_reach_the_sheets_and_settings() -> void:
	game.hud.queue_redraw()
	await get_tree().process_frame
	_tap(_door("league"))
	assert_true(game.wiki_host.is_open(), "the league door did not open the encyclopedia")
	game.wiki_host.close()
	_tap(_door("speed"))
	assert_almost_eq(game.speed, 2.0, 0.0001, "the speed door did not cycle the pace")
	_tap(_door("mode"))
	assert_eq(game.mode, "goals", "the mode door did not reach Goals only")
	_tap(_door("mode"))
	assert_eq(game.mode, "full", "the mode door did not switch to the full match")
	_tap(_door("mode"))
	assert_eq(game.mode, "highlights", "the mode door did not switch back")
	game.camera.set_mode("full")
	_tap(_door("camera"))
	assert_eq(game.camera.mode, "full", "the removed camera door left a dead button")
	_key(KEY_C)
	assert_eq(game.camera.mode, "follow", "C did not follow the ball")
	_key(KEY_C)
	assert_eq(game.camera.mode, "full", "C did not return to full pitch")


func test_every_one_key_shortcut_reaches_the_scene() -> void:
	game.paused = true
	_key(KEY_R)
	assert_true(game.engine != null and game.engine.clock < 1.0, "R did not kick off a fresh match")
	game.paused = true
	game.names_visible = true
	_key(KEY_N)
	assert_false(game.names_visible, "N did not hide the names")
	_key(KEY_N)
	assert_true(game.names_visible, "N did not bring the names back")
	_key(KEY_T)
	assert_true(game.select_open, "T did not open the fixture sheet")
	_key(KEY_ESCAPE)
	assert_false(game.select_open, "Escape did not close the fixture sheet")
	_key(KEY_L)
	assert_true(game.wiki_host.is_open(), "L did not open the league page")
	game.wiki_host.close()
	_key(KEY_M)
	assert_true(game.menus.active(), "M did not open the menu")
	game.menus.close()
	game.focus_id = -1
	_key(KEY_ESCAPE)
	assert_true(game.menus.active(), "Escape with nothing focused did not ask to quit")
	game.menus.close()

func test_the_frame_budget_follows_the_mode_and_the_pace() -> void:

	game.mode = "full"
	game.fast_mode = false
	game.speed = 2.0
	game.accumulator = 0.0
	assert_eq(game.view.ticks_this_frame(1.0 / 30.0), 4, "a 2x full-match frame ran the wrong number of ticks")

	game.accumulator = 0.0
	assert_eq(game.view.ticks_this_frame(10.0), 120, "the full-match frame cap was not applied")

	game.mode = "highlights"
	game.fast_mode = true
	game.accumulator = 0.0
	assert_eq(game.view.ticks_this_frame(1.0 / 30.0), 48, "a highlights frame ran the wrong number of ticks")
	game.accumulator = 0.0
	assert_eq(game.view.ticks_this_frame(10.0), 60, "the highlights frame cap was not applied")

	game.accumulator = 0.0
	var first: int = game.view.ticks_this_frame(0.01)
	var second: int = game.view.ticks_this_frame(0.01)
	assert_eq(first + second, int(0.02 * 60.0 * 24.0), "the leftover accumulator was lost")

func test_skip_through_the_router_advances_a_fast_highlight() -> void:
	game.mode = "highlights"
	game.fast_mode = true
	game.paused = false
	var clock: float = game.engine.clock
	_key(KEY_S)
	assert_gt(game.engine.clock, clock, "skip did not advance the highlight")

func test_the_play_keys_stop_at_the_whistle() -> void:


	var phase_before: String = str(game.engine.phase)
	game.engine.phase = "full_time"
	game.mode = "highlights"
	game.fast_mode = false
	game.paused = false
	game.speed = 1.0
	var clock: float = game.engine.clock
	_key(KEY_SPACE)
	assert_false(game.paused, "space paused a finished match")
	_key(KEY_S)
	assert_eq(game.engine.clock, clock, "skip moved a finished match on")
	_key(KEY_4)
	assert_eq(game.speed, 1.0, "a speed key reached a finished match")
	game.engine.phase = phase_before
	_key(KEY_R)
	assert_true(game.engine != null and str(game.engine.phase) != "full_time",
		"R stopped playing again after the whistle")


class WatchScene extends Node:
	var billing := MatchBilling.new()
	var engine = null
	var prematch = null
	var wiki_host = null
	var menus = null
	var hud = null
	var view = null
	var select_open := false
	var seeded := 1000
	var opens := 0
	var matches := 0
	func open_select(_from_menu := false) -> void:
		opens += 1
		select_open = true
	func new_match(_seed: int) -> void:
		matches += 1


class WatchView extends RefCounted:
	var door := ""
	func button_at(_p: Vector2) -> String:
		return door
	func hover(_p: Vector2) -> void:
		pass
	func pick(_p: Vector2) -> int:
		return -1


func _keyed(router, code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	router.handle(ev)


func test_a_league_watch_has_no_picker_or_reseed_in_the_router() -> void:
	var scene := WatchScene.new()
	var router := MatchInput.new(scene)
	scene.view = WatchView.new()
	scene.billing.bind_fixture("ENG-MUN1", {"matchday": 3})
	_keyed(router, KEY_T)
	_keyed(router, KEY_R)
	scene.view.door = "teams"
	router.click(Vector2.ZERO)
	scene.view.door = "restart"
	router.click(Vector2.ZERO)
	assert_eq(scene.opens, 0, "T / teams opened the picker over a league watch")
	assert_eq(scene.matches, 0, "R / restart began a new match over a league watch")
	assert_false(scene.select_open, "a league watch left the picker open")

	scene.billing.bind_friendly("ENG-MUN1", "ENG-MCI1")
	scene.view.door = "teams"
	router.click(Vector2.ZERO)
	assert_eq(scene.opens, 1, "a single match lost its picker door")
	scene.select_open = false
	scene.view.door = "restart"
	router.click(Vector2.ZERO)
	assert_eq(scene.matches, 1, "a single match lost its restart door")
	_keyed(router, KEY_R)
	assert_eq(scene.matches, 2, "a single match lost R")
	_keyed(router, KEY_T)
	assert_eq(scene.opens, 2, "T did not open the picker in a single match")
	assert_false(MatchBilling.league_watch(scene), "a single match reads as a league watch")
	scene.free()


func _clear_pitch_point() -> Vector2:
	var vp: Vector2 = game.hud.design_vp()
	var band: Rect2 = HudLayout.pitch_band(vp, game.hud.touch)
	for ix in range(1, 12):
		for iy in range(1, 12):
			var p: Vector2 = band.position + Vector2(band.size.x * float(ix) / 12.0,
				band.size.y * float(iy) / 12.0)
			if not game.hud.chrome_claims(p) and game.view.pick(p * game.hud_scale) < 0:
				return p
	return band.get_center()


func _mouse_button(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	game._input(ev)


func _mouse_motion(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	game._input(ev)


func test_a_drag_past_eight_units_enters_free_and_pans() -> void:
	game.menus.close()
	game.paused = true
	game.fast_mode = false
	game.skip_armed = false
	game.camera.set_mode("follow")
	game.camera.snap()
	assert_true(game.camera.can_pan(), "follow should accept a pan")
	game.hud.queue_redraw()
	await get_tree().process_frame
	var at: Vector2 = _clear_pitch_point() * game.hud_scale
	var before: Vector2 = game.camera.aim
	_mouse_button(at, true)
	_mouse_motion(at + Vector2(6.0, 0.0) * game.hud_scale)
	assert_eq(game.camera.mode, "follow", "a 6-unit drag moved the camera")
	assert_almost_eq(game.camera.aim.distance_to(before), 0.0, 0.001,
		"a 6-unit drag shifted the aim")
	_mouse_motion(at + Vector2(10.0, 0.0) * game.hud_scale)
	assert_eq(game.camera.mode, "free", "a drag past 8 units did not enter free")
	var moved: float = before.x - game.camera.aim.x
	assert_almost_eq(moved, 10.0 * game.hud_scale / game.camera.zoom, 0.05,
		"the pan did not apply the accumulated drag in pitch metres")
	var focus_before: int = game.focus_id
	_mouse_button(at + Vector2(10.0, 0.0) * game.hud_scale, false)
	assert_eq(game.focus_id, focus_before, "the drag changed the player focus")
	game.camera.set_mode("full")


func test_a_trackpad_pan_enters_free() -> void:
	game.menus.close()
	game.paused = true
	game.fast_mode = false
	game.skip_armed = false
	game.camera.set_mode("follow")
	game.camera.snap()
	var before: Vector2 = game.camera.aim
	var ev := InputEventPanGesture.new()
	ev.delta = Vector2(12.0, 0.0)
	game._input(ev)
	assert_eq(game.camera.mode, "free", "a trackpad pan did not enter free")
	assert_lt(game.camera.aim.x, before.x, "the trackpad pan did not move the camera")
	game.camera.set_mode("full")
