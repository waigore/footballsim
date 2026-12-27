extends GdToolsTest


var game = null

func before_all() -> void:


	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)


	game.menus.shell.prefs_path = TestScratch.file("test_touch_flow_prefs.cfg")
	game.menus.restore_hud()


	game.dev.ui_scale = game.get_viewport_rect().size.y / 411.0
	game._sync_overlay_scale()
	game._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	TestBriefing.kick(game)
	game.paused = true

func after_all() -> void:
	if is_instance_valid(game):
		game.queue_free()

func _tap(design_point: Vector2) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = design_point * game.hud_scale
	game._input(ev)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = ev.position
	game._input(up)

func _door(id: String) -> Rect2:
	for b in game.hud.buttons:
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()

func test_the_phone_overlay_is_scaled_and_compact() -> void:
	assert_gt(game.hud_scale, 1.5, "the forced phone scale was not applied")
	assert_true(game.touch, "a forced phone scale should count as touch")
	var vp: Vector2 = game.hud.design_vp()
	assert_true(HudLayout.is_compact(vp), "design viewport is not phone shaped: %s" % vp)
	assert_almost_eq(vp.y, 411.0, 1.0, "the design height is not a phone's")
	assert_almost_eq(game.hud_layer.transform.get_scale().x, game.hud_scale, 0.01, "the overlay layer is not scaled")

func test_a_tap_hits_a_bar_door_in_design_space() -> void:
	var door := _door("pause")
	assert_gt(door.size.x, 44.0, "the pause door is too small to tap")
	var was: bool = game.paused
	_tap(door.position + door.size * 0.5)
	assert_ne(game.paused, was, "tapping the pause door did not change the run state")
	_tap(door.position + door.size * 0.5)

func test_a_tap_on_a_token_opens_that_players_card() -> void:
	var picked = null
	var screen := Vector2.ZERO
	for p in game.engine.players:
		if p.sent_off:
			continue
		var at: Vector2 = game.get_viewport().get_canvas_transform() * p.pos
		if game.hud.chrome_claims(at / game.hud_scale):
			continue
		if game.view.pick(at) != p.id:
			continue
		picked = p
		screen = at
		break
	assert_not_null(picked, "no player token was tappable clear of the HUD")
	_tap(screen / game.hud_scale)
	assert_eq(game.focus_id, picked.id, "the tap did not focus the token under the finger")
	assert_eq(game.actors.focus_id, picked.id, "the view layer did not follow the focus")

func test_a_tap_on_empty_pitch_clears_the_focus() -> void:
	game.focus_id = game.engine.players[1].id
	game.actors.focus_id = game.focus_id
	var band: Rect2 = HudLayout.pitch_band(game.hud.design_vp())
	var at := Vector2(band.position.x + 8.0, band.position.y + band.size.y * 0.5)
	for ix in range(1, 10):
		for iy in range(1, 10):
			var candidate := band.position + Vector2(band.size.x * float(ix) / 10.0,
				band.size.y * float(iy) / 10.0)
			if not game.hud.chrome_claims(candidate) \
					and game.view.pick(candidate * game.hud_scale) < 0:
				at = candidate
				break
		if not game.hud.chrome_claims(at) and game.view.pick(at * game.hud_scale) < 0:
			break
	_tap(at)
	assert_eq(game.focus_id, -1, "the focus survived a tap on empty grass")

func test_the_teams_door_opens_the_sheet_and_back_closes_it() -> void:
	var door := _door("teams")
	assert_gt(door.size.x, 0.0, "the phone bar has no teams door")
	_tap(door.position + door.size * 0.5)
	assert_true(game.select_open, "the teams door did not open the fixture sheet")

	game.selector.queue_redraw()
	await get_tree().process_frame
	assert_gt(game.selector.buttons.size(), 4, "the sheet drew no doors")
	var svp: Vector2 = game.selector.design_vp()
	var back: Rect2 = game.selector.back_rect(svp)
	assert_gte(back.size.y, 44.0, "the back door is too small to tap")
	assert_lte(back.end.x, svp.x, "the back door runs off the sheet")
	game.selector.click("back")
	assert_false(game.select_open, "back did not close the sheet")

func test_the_phone_picker_has_no_target_under_a_finger() -> void:
	game.open_select()
	var sheet = game.selector
	sheet.touch = true
	sheet.queue_redraw()
	await get_tree().process_frame
	var doors := 0
	for b in sheet.buttons:
		var id := str(b["id"])
		if id.begins_with("league:") or id.begins_with("win:"):
			assert_gte((b["rect"] as Rect2).size.y, UiTokens.TAP_H,
				"%s is under a finger on the phone" % id)
			doors += 1
	assert_gte(doors, 3, "the phone picker drew no league or winner doors")
	sheet.click("back")
	assert_false(game.select_open, "back did not close the phone picker")


func test_the_phone_bar_has_a_menu_door() -> void:
	game.hud.queue_redraw()
	await get_tree().process_frame
	var door := _door("menu")
	assert_gt(door.size.x, 44.0, "the phone bar has no tappable menu door")
	assert_lte(door.end.x, game.hud.design_vp().x, "the menu door runs off the phone bar")

func test_the_size_change_notification_re_fits_the_overlay() -> void:
	game._notification(Node.NOTIFICATION_WM_SIZE_CHANGED)
	assert_gt(game.hud_scale, 1.5, "a resize dropped the forced phone scale")
	assert_gt(game.camera.base_zoom, 0.0, "the camera fit collapsed")

func test_dev_flags_are_parsed_without_a_command_line() -> void:
	var cap := DevCapture.new()
	cap.parse(game, ["--shots=1,2.5", "--quit=9", "--focus=4", "--clock=2760", "--hover=2", "--ui-scale=2.19", "--managers", "--full"])
	assert_eq(cap.shot_times.size(), 2, "the shots list did not parse")
	assert_almost_eq(cap.quit_after, 9.0, 0.01, "the quit time did not parse")
	assert_eq(cap.hover_force, 2, "the hover pin did not parse")
	assert_almost_eq(cap.ui_scale, 2.19, 0.01, "the ui-scale override did not parse")
	assert_eq(game.mode, "full", "--full did not select the full match")
	assert_eq(game.focus_id, 4, "--focus did not take")

func test_dev_hover_pin_moves_the_overlay_pointer() -> void:
	var target = null
	for p in game.engine.players:
		if game.engine.by_id.has(p.id):
			target = p
			break
	assert_not_null(target, "no player left on the pitch to pin")
	var cap := DevCapture.new()
	cap.hover_force = target.id
	assert_true(cap.apply_hover(game), "the hover pin reported nothing to do")
	assert_eq(game.hover_id, target.id, "the pinned hover did not reach the game")
	assert_eq(game.actors.hover_id, target.id, "the view layer did not follow the pinned hover")
	var screen: Vector2 = game.get_viewport().get_canvas_transform() * target.pos
	assert_almost_eq(game.hud.mouse.x, (screen.x + 24.0) / game.hud_scale, 0.5, "the pinned pointer is not in design space")
	var idle := DevCapture.new()
	assert_false(idle.apply_hover(game), "an unpinned hover should do nothing")

func test_dev_capture_writes_a_due_shot() -> void:
	var cap := DevCapture.new()
	cap.shot_times = [0.0]
	cap.tick(game, 0.5)
	assert_eq(cap.shot_index, 1, "the due shot did not fire")
	var path := ProjectSettings.globalize_path("res://shots/shot_00.png")
	if FileAccess.file_exists(path):
		assert_gt(FileAccess.get_file_as_bytes(path).size(), 0, "an empty PNG was written")
		DirAccess.remove_absolute(path)
	var idle := DevCapture.new()
	idle.tick(game, 6.0)
	assert_almost_eq(idle.elapsed, 6.0, 0.01, "the harness clock does not advance")

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)

func test_key_bindings_cover_every_arm() -> void:
	game.paused = false
	_key(KEY_SPACE)
	assert_true(game.paused, "space did not pause")
	_key(KEY_1)
	assert_almost_eq(game.speed, 1.0, 0.01, "1x not selected")
	_key(KEY_2)
	assert_almost_eq(game.speed, 2.0, 0.01, "2x not selected")
	_key(KEY_3)
	assert_almost_eq(game.speed, 4.0, 0.01, "4x not selected")
	_key(KEY_4)
	assert_almost_eq(game.speed, 8.0, 0.01, "8x not selected")
	game.mode = "highlights"
	_key(KEY_H)
	assert_eq(game.mode, "goals", "H did not reach Goals only")
	_key(KEY_H)
	assert_eq(game.mode, "full", "H did not switch to the full match")
	_key(KEY_H)
	assert_eq(game.mode, "highlights", "H did not switch back to highlights")
	game.camera.set_mode("full")
	_key(KEY_C)
	assert_eq(game.camera.mode, "follow", "C did not follow the ball")
	_key(KEY_C)
	assert_eq(game.camera.mode, "full", "C did not return to the full pitch view")
	game.names_visible = true
	_key(KEY_N)
	assert_false(game.names_visible, "N did not hide the names")
	_key(KEY_S)
	_key(KEY_R)
	game.focus_id = 3
	_key(KEY_ESCAPE)
	assert_eq(game.focus_id, -1, "escape did not clear the tracked player")

func test_sheet_key_bindings_cover_every_arm() -> void:
	game.open_select()
	var sheet = game.selector
	var home: int = sheet.home_idx
	sheet.key(KEY_RIGHT)
	assert_ne(sheet.home_idx, home, "right did not cycle the home club")
	sheet.key(KEY_LEFT)
	sheet.key(KEY_DOWN)
	sheet.key(KEY_UP)
	sheet.key(KEY_TAB)
	sheet.key(KEY_KP_ENTER)
	assert_false(game.select_open, "enter did not kick off")
	game.open_select()
	assert_false(sheet.key(KEY_F1), "an unbound key should report unhandled")
	sheet.key(KEY_ESCAPE)
	assert_false(game.select_open, "escape did not close the sheet")

func test_dev_flags_cover_the_rest_of_the_table() -> void:
	var cap := DevCapture.new()
	cap.parse(game, ["--follow", "--paused", "--fakegoal"])
	assert_eq(game.camera.mode, "follow", "--follow did not follow the ball")
	assert_true(game.paused, "--paused did not pause")
	assert_eq(game.engine.phase, "goal", "--fakegoal did not stage a goal")
	assert_false(game.engine.last_goal.is_empty(), "--fakegoal left no scorer")

func test_a_headless_run_cannot_read_a_frame() -> void:
	assert_false(DisplayCaps.can_read_frame(), "the headless runner claims it can read a frame")


func test_a_normal_launch_mounts_no_debug_host() -> void:
	assert_null(game.debug, "no debug host without --debug")
	assert_null(game.get_node_or_null("DebugHost"), "no debug node in the tree")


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


func _screen_touch(index: int, pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = index
	ev.position = pos
	ev.pressed = pressed
	game._input(ev)


func _screen_drag(index: int, pos: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = index
	ev.position = pos
	game._input(ev)


func test_a_two_finger_pinch_zooms_the_pitch() -> void:
	if TestBriefing.is_open(game):
		TestBriefing.kick(game)
	game.hud.queue_redraw()
	await get_tree().process_frame
	game.fast_mode = false
	game.skip_armed = false
	game.camera.set_mode("follow")
	game.camera.snap()
	var center: Vector2 = _clear_pitch_point() * game.hud_scale
	var a: Vector2 = center - Vector2(20.0, 0.0) * game.hud_scale
	var b: Vector2 = center + Vector2(20.0, 0.0) * game.hud_scale
	var focus_before: int = game.focus_id
	_screen_touch(0, a, true)
	_screen_touch(1, b, true)
	_screen_drag(1, center + Vector2(80.0, 0.0) * game.hud_scale)
	assert_gt(game.camera.user_zoom, 1.0, "a pinch out did not zoom the camera")
	assert_eq(game.camera.mode, "follow", "a pinch changed the camera mode")
	assert_eq(game.focus_id, focus_before, "a pinch changed the player focus")
	_screen_touch(1, center + Vector2(80.0, 0.0) * game.hud_scale, false)
	_screen_touch(0, a, false)
	game.camera.set_mode("full")


func test_a_one_finger_drag_pans_and_enters_free() -> void:
	if TestBriefing.is_open(game):
		TestBriefing.kick(game)
	game.hud.queue_redraw()
	await get_tree().process_frame
	game.fast_mode = false
	game.skip_armed = false
	game.camera.set_mode("follow")
	game.camera.snap()
	assert_true(game.camera.can_pan(), "follow should accept a pan")
	game.focus_id = -1
	game.actors.focus_id = -1
	var screen: Vector2 = _clear_pitch_point() * game.hud_scale
	var before: Vector2 = game.camera.aim
	_screen_touch(0, screen, true)
	_screen_drag(0, screen + Vector2(20.0, 0.0) * game.hud_scale)
	assert_eq(game.camera.mode, "free", "a one-finger drag did not enter free")
	assert_lt(game.camera.aim.x, before.x, "the one-finger drag did not pan")
	_screen_touch(0, screen + Vector2(20.0, 0.0) * game.hud_scale, false)
	assert_eq(game.focus_id, -1, "the one-finger drag changed the focus")
	game.camera.set_mode("full")


func test_a_screen_touch_tap_selects_a_token_and_swallows_emulated_mouse() -> void:
	if TestBriefing.is_open(game):
		TestBriefing.kick(game)
	game.hud.queue_redraw()
	await get_tree().process_frame
	game.camera.set_mode("full")
	game.hud.queue_redraw()
	await get_tree().process_frame
	var picked = null
	var screen := Vector2.ZERO
	for p in game.engine.players:
		if p.sent_off:
			continue
		var at: Vector2 = game.get_viewport().get_canvas_transform() * p.pos
		if game.hud.chrome_claims(at / game.hud_scale):
			continue
		if game.view.pick(at) != p.id:
			continue
		picked = p
		screen = at
		break
	assert_not_null(picked, "no player token was tappable clear of the HUD")
	game.focus_id = -1
	game.actors.focus_id = -1
	var pause_door := _door("pause")
	var paused_before: bool = game.paused
	_screen_touch(0, screen, true)
	var emulated := InputEventMouseButton.new()
	emulated.device = InputEvent.DEVICE_ID_EMULATION
	emulated.button_index = MOUSE_BUTTON_LEFT
	emulated.pressed = true
	emulated.position = pause_door.position + pause_door.size * 0.5
	game._input(emulated)
	assert_eq(game.paused, paused_before,
		"the emulated mouse press toggled a door during a touch gesture")
	_screen_touch(0, screen, false)
	assert_eq(game.focus_id, picked.id, "the touch tap did not focus the token")


func test_phone_follow_action_clears_the_surname_zoom_gate() -> void:
	if TestBriefing.is_open(game):
		TestBriefing.kick(game)
	game.paused = true
	game.engine.phase = "play"
	game.engine.restart = {}
	game.fast_mode = false
	game.skip_armed = false
	game.engine.ball.pos = Vector2(60.0, 30.0)
	game.engine.ball.vel = Vector2.ZERO
	game.camera.set_mode("follow")
	for i in range(30):
		game.camera.tick(0.1)
	assert_gt(game.get_viewport().get_canvas_transform().get_scale().x, 14.0,
		"phone follow action did not clear the surname label gate")
	assert_almost_eq(game.camera.aim.distance_to(game.engine.ball.pos), 0.0, 0.5,
		"phone follow action did not track the ball")
	game.camera.set_mode("full")
