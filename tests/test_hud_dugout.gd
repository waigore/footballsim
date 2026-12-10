extends GdToolsTest


class FakeGame:
	var engine = null
	var hud = null
	var mode := "highlights"
	var fast_mode := false
	var paused := false
	var match_time := 12.0
	var in_highlight := false
	var replay_banner := 0.0
	var focus_id := -1
	var hover_id := -1
	var names_visible := true
	var camera_follow := false
	var speed := 1.0
	var token_scale := 1.0
	var skip_armed := false
	var result_hold := false
	var billing := MatchBilling.new()
	var menus = null
	var wiki_host = null
	var selector = null
	var select_open := false
	var actors = null
	var view = null
	var hud_scale := 1.0
	var chrome_scale := 1.0
	var touch := false
	var zoom_scale := 1.0
	var mouse := Vector2.ZERO
	var selector_door := ""


func _hud(eng, size: Vector2 = Vector2(1280.0, 800.0)) -> Control:
	var game := FakeGame.new()
	game.engine = eng
	var hud := Control.new()
	hud.set_script(load("res://scripts/ui/hud.gd"))
	hud.size = size
	hud.game = game
	hud.engine = eng
	game.hud = hud
	add_child(hud)
	return hud


func test_the_window_clears_every_bar() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(640, 300)]:
		var touch := HudLayout.is_compact(vp)
		var rect := HudDugout.rect(vp, touch)
		var band := HudLayout.pitch_band(vp, touch)
		assert_true(band.encloses(rect), "the dugout left the pitch band at %s" % vp)
		assert_false(rect.intersects(HudControlsPage.rect(vp, touch)),
			"the dugout covers the controls at %s" % vp)
		assert_false(rect.intersects(HudLayout.scoreboard_rect(vp)),
			"the dugout covers the scoreboard at %s" % vp)
		assert_lte(rect.end.x, vp.x, "the dugout runs off the right at %s" % vp)
		assert_gte(rect.position.x, 0.0, "the dugout runs off the left at %s" % vp)


func test_the_boards_show_closed_defending_instructions() -> void:
	var eng := MatchEngine.new(8101)
	var home: Array = HudDugout.board_lines(eng, 0)
	var away: Array = HudDugout.board_lines(eng, 1)
	assert_gte(home.size(), 6, "the home board lost a line")
	assert_gte(away.size(), 6, "the away board lost a line")
	assert_true(str(home[0]).contains(eng.manager.manager_name(0)), "the home board lost its manager")
	assert_true(str(home[2]).contains("DEFEND"), "the home board lost its defending line")
	MatchManagerTactics.apply(eng.manager, 0, {"opposition": {"press": "high", "marking": "man"}},
		"test")
	var changed: Array = HudDugout.board_lines(eng, 0)
	assert_true(str(changed[2]).contains("MAN MARKING"), "the board lost the man marking")
	assert_true(str(changed[2]).contains("HIGH PRESS TRIGGER"), "the board lost the high trigger")
	assert_true(str(changed[5]).contains("CHANGES 1/3"), "the board lost the change count")


func test_the_call_feed_reads_newest_first_with_its_reason() -> void:
	var eng := MatchEngine.new(8102)
	eng.phase = "play"
	eng.clock = 1200.0
	MatchManagerTactics.apply(eng.manager, 0, {"line_delta": 0.05}, "goal_against")
	eng.clock = 1800.0
	MatchManagerTactics.apply(eng.manager, 0, {"press_delta": 0.05}, "chasing")
	var rows: Array = HudDugout.feed_rows(eng)
	assert_gte(rows.size(), 2, "the feed lost a call")
	assert_true(str(rows[0]).contains("chasing"), "the newest call is not first: %s" % str(rows[0]))
	assert_true(str(rows[0]).contains("30'"), "the feed lost its minute: %s" % str(rows[0]))
	assert_true(str(rows[1]).contains("goal against"), "the earlier call lost its reason")
	assert_true(str(rows[0]).contains(eng.teams[0]["data"]["short"]), "the feed lost its club")


func test_the_hud_opens_closes_and_hides_the_window() -> void:
	var eng := MatchEngine.new(8103)
	var hud := _hud(eng)
	hud.open_dugout()
	assert_true(hud.dugout.visible(), "the dugout did not open")
	hud.queue_redraw()
	await get_tree().process_frame
	var door := Rect2()
	var label := ""
	for b in hud.buttons:
		if str(b["id"]) == "dugout":
			door = b["rect"]
			label = str(b["label"])
	assert_gt(door.size.x, 0.0, "the window has no bar door")
	assert_eq(label, "CLOSE", "the open window did not relabel its bar door")
	assert_eq(hud.button_at(door.get_center()), "dugout", "the bar door does not answer")
	hud.close_dugout()
	assert_false(hud.dugout.visible(), "the close door did not close the window")
	hud.open_dugout()
	hud.set_hud_visible(false)
	assert_false(hud.dugout.visible(), "HIDE HUD left the dugout open")
	hud.queue_free()


func test_the_control_bar_and_a_tap_open_the_dugout() -> void:
	var eng := MatchEngine.new(8104)
	var hud := _hud(eng)
	var paint := HudPaint.new(hud.chrome, hud.design_vp())
	var specs: Array = hud.controls_band.control_specs(paint, hud.game, false, "play")
	var saw := false
	for spec in specs:
		if str(spec[0]) == "dugout":
			saw = true
			assert_eq(str(spec[1]), "DUGOUT", "the bar door lost its caption")
			assert_eq(str(spec[2]), "D", "the bar door lost its key")
	assert_true(saw, "the control bar has no dugout door")
	eng.manager.demo()
	hud.manager_card.tick(0.1, eng, hud.game)
	hud.queue_redraw()
	await get_tree().process_frame
	var mid: Vector2 = hud.manager_card.box.get_center()
	assert_eq(hud.button_at(mid), "manager_card", "the toast is not tappable")
	var input := MatchInput.new(hud.game)
	hud.game.view = MatchView.new(hud.game)
	hud.game.hud_scale = 1.0
	input.click(mid)
	assert_true(hud.dugout.visible(), "tapping the toast did not open the dugout")
	assert_false(hud.manager_card.visible(), "the toast stayed over the dugout")
	hud.queue_free()


func test_a_short_phone_scrolls_the_window() -> void:
	var eng := MatchEngine.new(8105)
	eng.phase = "play"
	for i in range(12):
		eng.clock = 600.0 + float(i) * 240.0
		MatchManagerTactics.apply(eng.manager, 0, {"line_delta": 0.02}, "phase")
	var hud := _hud(eng, Vector2(640.0, 300.0))
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 300.0
	hud.open_dugout()
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	assert_true(HudLayout.is_compact(vp), "the phone did not use compact metrics")
	var rows: int = hud.dugout._content_rows(eng, vp)
	assert_gt(rows, hud.dugout._compact_capacity(), "the short phone has nothing to scroll")
	hud.scroll_dugout(1)
	assert_gt(hud.dugout.scroll, 0, "the wheel did not move the feed")
	hud.scroll_dugout(99)
	assert_eq(hud.dugout.scroll, rows - hud.dugout._compact_capacity(),
		"the feed did not stop at its last page")
	hud.scroll_dugout(-99)
	assert_eq(hud.dugout.scroll, 0, "the feed did not return to its first page")
	hud.queue_free()
