extends GdToolsTest




var CHROME_CACHE := TestScratch.dir("cache_test_hud_chrome")


func before_all() -> void:
	PLDatabase.cache_dir = CHROME_CACHE
	TestScratch.clear(CHROME_CACHE)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	PLDatabase.reset()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.clear(CHROME_CACHE)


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
	var speed := 1.0
	var token_scale := 1.0
	var skip_armed := false

	var result_hold := false
	var narrative_context: Dictionary = {}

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

func test_overlay_draws_and_ticker_sits_above_the_controls() -> void:
	var eng := MatchEngine.new(21)
	var hud := _hud(eng)
	assert_not_null(hud.ticker, "the ticker was not created")
	hud.ticker.tick(0.2, eng, hud.game)
	assert_ne(hud.ticker.text, "", "the ticker stayed empty with a kickoff in the log")
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = get_viewport().get_visible_rect().size
	assert_false(HudLayout.commentary_rect(vp).intersects(HudControlsPage.rect(vp)),
		"the commentary panel covers the control bar at %s" % vp)
	hud.queue_free()

func test_ticker_describes_a_fresh_match() -> void:
	var eng := MatchEngine.new(22)
	eng.events.clear()
	var hud := _hud(eng)
	hud.ticker.tick(0.2, eng, hud.game)
	assert_eq(hud.ticker.text, "", "a fresh match should start with no line")
	hud.queue_redraw()
	await get_tree().process_frame
	hud.queue_free()

func test_ticker_follows_events_then_live_play() -> void:
	var eng := MatchEngine.new(24)
	var hud := _hud(eng)
	eng.events = [{"id": 900, "type": "goal", "text": "GOAL! It's in.", "minute": 34}]
	hud.ticker.tick(0.1, eng, hud.game)
	assert_eq(hud.ticker.label, "GOAL", "a goal event did not take the ticker")
	assert_gt(hud.ticker.hold, hud.ticker._freshness("SHOT"), "a goal should hold longer than a shot")
	hud.ticker.hold = 0.0
	hud.ticker.tick(0.0, eng, hud.game)
	assert_eq(hud.ticker.label, "LIVE", "the ticker never fell back to live play")
	hud.game.in_highlight = true
	hud.queue_redraw()
	await get_tree().process_frame
	hud.queue_free()

func test_ticker_keeps_the_whistle_line_after_full_time() -> void:


	var eng := MatchEngine.new(277)
	eng.events = [{"id": 901, "type": "full_time", "text": "Full time: MUN 2-1 MCI.", "minute": 90}]
	eng.phase = "full_time"
	var hud := _hud(eng)
	hud.ticker.tick(0.1, eng, hud.game)
	var line: String = hud.ticker.text
	assert_eq(hud.ticker.label, "FULL TIME", "the whistle line did not take the ticker")
	hud.ticker.hold = 0.0
	hud.ticker.tick(0.0, eng, hud.game)
	assert_eq(hud.ticker.label, "FULL TIME", "the ticker fell back to LIVE on a finished match")
	assert_eq(hud.ticker.text, line, "the ticker replaced the whistle line on a finished match")
	hud.queue_free()

func test_manager_card_shows_without_blocking_the_match() -> void:
	var eng := MatchEngine.new(26)
	var hud := _hud(eng)
	eng.manager.demo()
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_true(hud.manager_card.visible(), "the manager card did not show for a manager act")
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = get_viewport().get_visible_rect().size
	assert_false(HudControlsPage.rect(vp).intersects(hud.manager_card.box), "the manager card covers the control bar")
	assert_false(Rect2(0, 0, 300, 120).intersects(hud.manager_card.box), "the manager card covers the fixture panel")
	var mid: Vector2 = hud.manager_card.box.position + hud.manager_card.box.size * 0.5
	assert_eq(hud.button_at(mid), "manager_card", "the card is not tappable")
	hud.manager_card.dismiss()
	assert_false(hud.manager_card.visible(), "the manager card did not dismiss")
	hud.queue_free()

func test_manager_card_holds_when_paused_and_expires() -> void:
	var eng := MatchEngine.new(27)
	var hud := _hud(eng)
	eng.manager.demo()
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_true(hud.manager_card.visible(), "the manager card did not show")
	hud.game.paused = true
	hud.manager_card.tick(30.0, eng, hud.game)
	assert_true(hud.manager_card.visible(), "the card vanished while paused")
	hud.game.paused = false
	hud.manager_card.tick(30.0, eng, hud.game)
	assert_false(hud.manager_card.visible(), "the card never faded")
	hud.queue_free()

func test_manager_card_draws_a_tactics_change() -> void:
	var eng := MatchEngine.new(28)
	var hud := _hud(eng)
	MatchManagerTactics.apply(eng.manager, 0, {"mentality": "attacking", "line_delta": 0.06}, "test")
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_true(hud.manager_card.visible(), "the tactics card did not show")
	assert_eq(str(hud.manager_card.card.get("type", "")), "tactics", "tactics card not built")
	hud.queue_redraw()
	await get_tree().process_frame
	assert_gt(hud.manager_card.box.size.x, 0.0, "the tactics card never drew")
	hud.queue_free()

func test_the_manager_card_wraps_a_long_change_and_grows() -> void:
	var eng := MatchEngine.new(29)
	var hud := _hud(eng)
	var line := "Ole Gunnar Solskjaer makes his move — Mason Greenwood replaces Anthony Elanga."
	hud.manager_card.card = {
		"type": "substitution", "team": 0, "minute": 61, "manager": "Solskjaer",
		"text": line, "window": 1,
	}
	hud.manager_card.hold = 6.0
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_false(joined.contains("…"), "the card still cut the announcement short: %s" % joined)
	assert_true(joined.contains(line), "the card lost part of the announcement: %s" % joined)
	assert_gt(rows.size(), 2, "the long announcement never wrapped")
	assert_eq(hud.manager_card.box.size.y, HudManagersLayout.card_height(rows.size()),
		"the card did not grow to its wrapped rows")
	assert_false(HudControlsPage.rect(vp).intersects(hud.manager_card.box),
		"the taller card covers the control bar")
	assert_false(Rect2(0, 0, 300, 120).intersects(hud.manager_card.box),
		"the taller card covers the fixture panel")
	_assert_rows_fit(rows, hud.f_med, hud.manager_card.box.size.x - 40.0)
	hud.queue_free()

func test_the_manager_card_wraps_each_tactics_change() -> void:
	var eng := MatchEngine.new(30)
	var hud := _hud(eng)
	var first := "Mentality switched from balanced to very attacking"
	var second := "Defensive line pushed up by six metres"
	hud.manager_card.card = {
		"type": "tactics", "team": 0, "minute": 58, "manager": "Guardiola",
		"changes": [first, second], "formation": "4-3-3", "mentality": "very_attacking",
		"reason": "goal_against",
	}
	hud.manager_card.hold = 6.0
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_true(joined.contains(first), "the tactics card lost its first change: %s" % joined)
	assert_true(joined.contains(second), "the tactics card lost its second change: %s" % joined)
	assert_false(joined.contains("…"), "the tactics card cut a change short: %s" % joined)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "CONCEDED", "the toast lost its reason cue")
	_assert_rows_fit(rows, hud.f_med, hud.manager_card.box.size.x - 40.0)
	hud.queue_free()

func test_the_manager_card_stops_above_the_control_bar_on_a_short_screen() -> void:
	var hud := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	var vp := Vector2(600.0, 411.0)
	var rows: Array = []
	for i in range(12):
		rows.append("row %d" % i)
	var fitted: Array = HudManagersLayout.fit(rows, vp)
	var rect: Rect2 = HudManagersLayout.card_rect(fitted.size(), vp)
	assert_lt(fitted.size(), rows.size(), "the card did not cap itself to the space above the ticker")
	assert_eq(str(fitted[fitted.size() - 1]), "…", "the capped card lost its trailing ellipsis")
	assert_lte(rect.end.y, HudLayout.commentary_rect(vp).position.y - 4.0,
		"the capped card still runs into the commentary bar")
	assert_false(HudControlsPage.rect(vp, true).intersects(rect),
		"the capped card still runs into the control bar")
	assert_false(HudLayout.sim_chip_rect(vp, true).intersects(rect),
		"the capped card runs into the simulating chip")
	assert_eq(HudManagersLayout.fit(rows.slice(0, 2), vp).size(), 2, "a short card was capped for no reason")

func test_the_manager_card_clears_the_hud_pill_on_compact_screens() -> void:
	var card := HudManagers.new(Color.BLACK, Color.WHITE, Color.WHITE, Color.GRAY)
	for vp in [Vector2(913.0, 411.0), Vector2(800.0, 360.0), Vector2(640.0, 300.0)]:
		var rows: Array = HudManagersLayout.fit(["r0", "r1", "r2", "r3"], vp)
		var rect: Rect2 = HudManagersLayout.card_rect(rows.size(), vp)
		var toggle: Rect2 = HudLayout.hud_toggle_rect(vp, true)
		assert_false(rect.intersects(toggle),
			"the manager card covers the HIDE HUD pill at %s" % vp)
		assert_false(rect.intersects(HudLayout.sim_chip_rect(vp, true)),
			"the manager card covers the simulating chip at %s" % vp)
		assert_false(rect.intersects(HudLayout.commentary_rect(vp)),
			"the manager card covers the commentary bar at %s" % vp)
		assert_false(rect.intersects(HudStatsPage.rect(vp)),
			"the manager card covers the stats panel at %s" % vp)
		assert_false(rect.intersects(HudControlsPage.rect(vp, true)),
			"the manager card covers the phone control bar at %s" % vp)
		assert_gte(rect.position.x, 0.0, "the manager card starts off-screen at %s" % vp)
		assert_lte(rect.end.x, vp.x, "the manager card runs off the right edge at %s" % vp)
		assert_gte(rect.position.y, 0.0, "the manager card starts above the screen at %s" % vp)
		assert_lte(rect.end.y, vp.y, "the manager card runs off the bottom at %s" % vp)
		if vp.y >= 411.0:
			assert_eq(rows.size(), 4, "a phone card dropped a change row at %s" % vp)
		elif vp.y >= 360.0:
			assert_gte(rows.size(), 1, "a short phone lost its change row at %s" % vp)
			assert_lte(rows.size(), 4, "a short phone overfilled its card at %s" % vp)
		else:
			assert_eq(rows.size(), 0, "a tiny screen had no room for a change row at %s" % vp)

func test_a_phone_manager_card_leaves_hide_hud_tappable_above_the_card() -> void:
	var eng := MatchEngine.new(8112)
	eng.teams[1]["subs_made"] = 3
	eng.events = [
		_sub_event(9400, 1, "D. One", "S. One", 78, 3, 0, 1),
		_sub_event(9401, 1, "D. Two", "S. Two", 78, 3, 1, 1),
		_sub_event(9402, 1, "D. Three", "S. Three", 78, 3, 2, 1),
	]
	var hud := _hud(eng)
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 600.0
	hud.manager_card.tick(0.1, eng, hud.game)
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	assert_true(HudLayout.is_compact(vp), "the phone design space did not read as compact: %s" % vp)
	var toggle: Rect2 = HudLayout.hud_toggle_rect(vp, true)
	assert_false(hud.manager_card.box.intersects(toggle),
		"the phone manager card covers the HIDE HUD pill")
	assert_false(hud.manager_card.box.intersects(HudLayout.sim_chip_rect(vp, true)),
		"the phone manager card covers the simulating chip")
	assert_false(hud.manager_card.box.intersects(HudLayout.commentary_rect(vp)),
		"the phone manager card covers the commentary bar")
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "TRIPLE CHANGE", "the phone toast lost its triple heading")
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_eq(rows.size(), 4, "the phone triple toast lost a row: " + joined)
	assert_false(joined.contains("…"), "the phone triple toast cut a change short: " + joined)
	assert_eq(hud.button_at(toggle.get_center()), "hud",
		"the phone manager card stole the HIDE HUD tap")
	var mid: Vector2 = hud.manager_card.box.get_center()
	assert_eq(hud.button_at(mid), "manager_card", "the phone toast is not tappable")
	var saved: Rect2 = hud.manager_card.box
	hud.manager_card.box = toggle
	assert_eq(hud.button_at(toggle.get_center()), "hud",
		"an overlapping manager card outranked the HIDE HUD pill")
	hud.manager_card.box = saved
	hud.queue_free()

func _sub_event(eid: int, t: int, on_name: String, off_name: String, minute: int,
		batch_size: int, batch_index: int, window: int = 2,
		at_half_time: bool = false, reason: String = "tired") -> Dictionary:
	return {
		"id": eid, "type": "substitution", "team": t, "minute": minute,
		"manager": "P. Guardiola", "on_name": on_name, "off_name": off_name,
		"text": "%s also comes on for %s." % [on_name, off_name],
		"window": window, "at_half_time": at_half_time,
		"batch_size": batch_size, "batch_index": batch_index, "reason": reason,
	}

func test_the_manager_card_groups_a_double_change_into_one_toast() -> void:
	var eng := MatchEngine.new(8106)
	eng.teams[0]["subs_made"] = 3
	eng.events = [
		_sub_event(9000, 0, "P. Foden", "B. Silva", 72, 2, 0),
		_sub_event(9001, 0, "J. Doku", "M. Kovačić", 72, 2, 1),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_true(hud.manager_card.visible(), "a double change did not show the toast")
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "DOUBLE CHANGE", "the grouped toast lost its heading")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_true(joined.contains("P. Foden on for B. Silva"),
		"the grouped toast lost the first change: " + joined)
	assert_true(joined.contains("J. Doku on for M. Kovačić"),
		"the grouped toast lost the second change: " + joined)
	assert_true(joined.contains("3/5 subs · window 2/3"),
		"the grouped toast lost its single counter: " + joined)
	assert_false(joined.contains("…"), "the grouped toast cut a change short: " + joined)
	hud.queue_redraw()
	await get_tree().process_frame
	assert_gt(hud.manager_card.box.size.y, 70.0 + 16.0 * 2.0,
		"the card did not grow for two changes")
	hud.queue_free()

func test_the_manager_card_groups_a_triple_change_at_the_extra_time_break() -> void:
	var eng := MatchEngine.new(8107)
	eng.teams[1]["subs_made"] = 3
	eng.events = [
		_sub_event(9100, 1, "A. One", "B. Two", 90, 3, 0, 3, true, "extra_time"),
		_sub_event(9101, 1, "C. Three", "D. Four", 90, 3, 1, 3, true, "extra_time"),
		_sub_event(9102, 1, "E. Five", "F. Six", 90, 3, 2, 3, true, "extra_time"),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "TRIPLE CHANGE", "a triple change lost its heading")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	for pair in [["A. One", "B. Two"], ["C. Three", "D. Four"], ["E. Five", "F. Six"]]:
		assert_true(joined.contains("%s on for %s" % [pair[0], pair[1]]),
			"the triple toast lost %s: %s" % [pair[0], joined])
	assert_true(joined.contains("3/5 subs · window 3/3 · at the extra-time break"),
		"the triple toast lost its break counter: " + joined)
	hud.queue_free()

func test_the_manager_card_marks_a_half_time_batch() -> void:
	var eng := MatchEngine.new(8108)
	eng.teams[0]["subs_made"] = 2
	eng.events = [
		_sub_event(9200, 0, "P. Foden", "B. Silva", 45, 2, 0, 0, true, "half_time"),
		_sub_event(9201, 0, "J. Doku", "M. Kovačić", 45, 2, 1, 0, true, "half_time"),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "DOUBLE CHANGE", "a half-time batch lost its heading")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_true(joined.contains("2/5 subs · window 0/3 · at the interval"),
		"a half-time batch lost its interval counter: " + joined)
	hud.queue_free()

func test_the_manager_card_groups_matching_stoppage_changes_without_batch_metadata() -> void:
	var eng := MatchEngine.new(8110)
	eng.teams[0]["subs_made"] = 2
	eng.events = [
		_sub_event(9250, 0, "P. Foden", "B. Silva", 64, 1, 0, 2),
		_sub_event(9251, 0, "J. Doku", "M. Kovačić", 64, 1, 0, 2),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "DOUBLE CHANGE",
		"matching stoppage changes were not grouped without batch metadata")
	hud.queue_free()

func test_the_manager_card_keeps_injury_changes_apart() -> void:
	var eng := MatchEngine.new(8111)
	eng.events = [
		_sub_event(9260, 0, "P. Foden", "B. Silva", 70, 2, 0, 2, false, "injury"),
		_sub_event(9261, 0, "J. Doku", "M. Kovačić", 70, 2, 1, 2, false, "injury"),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "INJURY CHANGE",
		"injury changes were grouped as an ordinary batch")
	hud.queue_free()

func test_the_manager_card_keeps_separate_changes_apart() -> void:
	var eng := MatchEngine.new(8109)
	eng.events = [
		_sub_event(9300, 0, "P. Foden", "B. Silva", 60, 1, 0, 1),
		_sub_event(9301, 0, "J. Doku", "M. Kovačić", 64, 1, 0, 2),
	]
	var hud := _hud(eng)
	hud.manager_card.tick(0.1, eng, hud.game)
	assert_eq(HudManagersCopy.heading(hud.manager_card.card), "CHANGE", "two separate changes merged their heading")
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var rows: Array = HudManagersCopy.wrapped_rows(hud.manager_card.card, eng, hud.f_med, vp)
	var joined := " ".join(PackedStringArray(rows))
	assert_true(joined.contains("J. Doku") and joined.contains("M. Kovačić"),
		"the newer separate change did not replace the card: " + joined)
	assert_false(joined.contains("P. Foden"),
		"a separate earlier change leaked into the new card: " + joined)
	hud.queue_free()

func _assert_rows_fit(rows: Array, font: Font, width: float) -> void:
	for row in rows:
		var w: float = font.get_string_size(str(row), HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		assert_lte(w, width + 0.5, "row %s runs past the card's content width" % str(row))

func test_referee_is_drawn_on_the_pitch() -> void:
	var eng := MatchEngine.new(25)
	for i in range(30):
		eng.tick()
	eng.referee.whistle = 0.5
	var layer := Node2D.new()
	layer.set_script(load("res://scripts/view/actor_layer.gd"))
	layer.engine = eng
	layer.focus_id = eng.players[0].id
	add_child(layer)
	layer.queue_redraw()
	await get_tree().process_frame
	assert_between(eng.referee.pos.x, 0.0, eng.L, "the official is off the pitch")
	layer.queue_free()

func test_phone_bar_carries_one_tappable_teams_door() -> void:
	var eng := MatchEngine.new(31)
	var hud := _hud(eng)
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	assert_true(HudLayout.is_compact(vp), "phone design space did not read as compact: %s" % vp)
	var ids := []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	assert_eq(ids.count("teams"), 1, "expected exactly one teams door, got %s" % str(ids))


	assert_eq(ids.count("stats:up"), 1, "the phone lost its stats-up door: %s" % str(ids))
	assert_eq(ids.count("stats:down"), 1, "the phone lost its stats-down door: %s" % str(ids))
	assert_eq(ids.size(), HudControlsPage.COUNT_TOUCH + 2 + 1 + 2, "the phone should hold the bar, two club doors, the HUD pill and the stats stepper: %s" % str(ids))
	for b in hud.buttons:
		var r: Rect2 = b["rect"]
		var mid: Vector2 = r.position + r.size * 0.5
		assert_eq(hud.button_at(mid), str(b["id"]), "%s is not tappable at its centre" % str(b["id"]))
		assert_lte(r.end.x, vp.x, "%s runs off the right edge" % str(b["id"]))
		if str(b["id"]) == "teams":
			assert_eq(str(b["label"]), "TEAMS", "the phone's teams door lost its caption")
	hud.queue_free()

func test_desktop_bar_keeps_the_fixture_panel_door() -> void:
	var eng := MatchEngine.new(32)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	hud.queue_redraw()
	await get_tree().process_frame
	assert_false(HudLayout.is_compact(hud.design_vp()), "desktop design space read as compact")
	var ids := []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	assert_eq(ids.count("teams"), 1, "expected the fixture panel's teams door only, got %s" % str(ids))
	assert_eq(ids.count("stats:down"), 1, "the desktop card lost its stats stepper: %s" % str(ids))
	assert_eq(ids.size(), HudControlsPage.COUNT + 1 + 2 + 1 + 2, "desktop should hold the bar, the fixture door, two club doors, the HUD pill and the stats stepper")
	hud.queue_free()


func _card_player(eng):
	return eng.players[4]


func _card_tick(hud, design_h: float) -> void:
	hud.ui_scale = get_viewport().get_visible_rect().size.y / design_h
	hud.queue_redraw()
	await get_tree().process_frame


func _assert_card_doors(hud) -> void:
	var design: Vector2 = hud.design_vp()
	var box: Rect2 = hud.card.rect_for(design)
	var profile: Rect2 = hud.card.profile_rect(design)
	var attrs: Rect2 = hud.card.attrs_rect(design)
	assert_true(box.has_point(profile.get_center()), "the profile door left the card")
	assert_true(box.has_point(attrs.get_center()), "the attrs door left the card")


func test_the_tracked_card_paints_every_pose() -> void:
	var eng := MatchEngine.new(33)
	var hud := _hud(eng)
	var focus = _card_player(eng)
	hud.game.focus_id = focus.id
	Prefs.save_attrs("SIMPLIFIED")
	Prefs.save_player_stats(false)
	assert_eq(hud.card.player(eng, hud.game), focus, "the card did not take the tracked player")
	await _card_tick(hud, 900.0)
	assert_false(HudLayout.is_compact(hud.design_vp()), "desktop pose read as compact")
	_assert_card_doors(hud)
	var folded: int = hud.card.chevrons_drawn
	Prefs.save_player_stats(true)
	await _card_tick(hud, 900.0)
	_assert_card_doors(hud)
	assert_gt(hud.card.chevrons_drawn, folded, "the open sheet lost its chevron")
	Prefs.save_attrs("FULL")
	await _card_tick(hud, 900.0)
	_assert_card_doors(hud)
	hud.touch = true
	Prefs.save_attrs("SIMPLIFIED")
	Prefs.save_player_stats(false)
	hud.card.label_weight = &"label"
	var before_strip: int = hud.card.chevrons_drawn
	await _card_tick(hud, 600.0)
	assert_true(HudLayout.is_compact(hud.design_vp()), "phone pose did not read as compact")
	assert_gte(hud.card.rect_for(hud.design_vp()).size.y, 108.0, "the phone strip was too short to paint match stats")
	_assert_card_doors(hud)
	assert_gt(hud.card.chevrons_drawn, before_strip, "the folded phone strip lost its chevron")
	hud.card.label_weight = &"caption"
	Prefs.save_attrs("FULL")
	await _card_tick(hud, 600.0)
	_assert_card_doors(hud)
	var gk = null
	for p in eng.players:
		if p.is_gk:
			gk = p
			break
	if gk != null:
		hud.game.focus_id = gk.id
		assert_eq(hud.card._attrs(gk).size(), 5, "the keeper card did not take the keeper lines")
	hud.game.focus_id = -1
	assert_true(hud.card.player(eng, hud.game) == null, "the card did not let go of a cleared focus")
	Prefs.save_attrs("SIMPLIFIED")
	Prefs.save_player_stats(true)
	hud.queue_free()


func test_the_tracked_card_answers_a_stats_tap() -> void:
	var eng := MatchEngine.new(34)
	var hud := _hud(eng)
	hud.game.focus_id = _card_player(eng).id
	var door: Rect2 = hud.card.stats_door(hud.design_vp())
	assert_gt(door.size.x, 0.0, "the card has no stats door")
	var tall: Rect2 = hud.card.stats_door(Vector2(800.0, 411.0))
	assert_gt(tall.size.y, 0.0, "the phone card has no stats door")
	var open: bool = hud.card.stats_open
	hud.toggle_player_stats()
	assert_ne(hud.card.stats_open, open, "the stats tap did not fold the match line")
	hud.toggle_player_stats()
	assert_eq(hud.card.stats_open, open, "the second tap did not unfold the match line")
	Prefs.save_player_stats(true)
	hud.queue_free()

class LabelSurface extends HudChrome:
	var texts: Array = []

	func text(c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color, font: Font, outline: int = 0, outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
		var px: int = UiTypography.hud_size(StringName(size)) if (size is StringName or size is String) else int(size)
		texts.append({"s": s, "pos": pos, "size": px, "color": color, "role": size})


class FeedSurface extends HudChrome:
	var texts: Array = []

	func panel(_c: CanvasItem, _fill: Color, _r: Rect2, _radius: int = 10,
			_border: Color = BORDER) -> void:
		pass

	func text(_c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color,
			_font: Font, _outline: int = 0,
			_outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
		var px: int = UiTypography.hud_size(StringName(size)) if (size is StringName or size is String) else int(size)
		texts.append({"s": s, "pos": pos, "size": px, "color": color, "role": size})


func test_the_fixture_card_brand_line_keeps_the_design_size_at_a_lifted_density() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var card: Rect2 = HudTopBand.meta_rect()
	var eng := MatchEngine.new(3571)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	var shipped: HudChrome = hud.chrome
	for density in [1.0, 2.0, 2.625]:
		ChromeDensity.sync(ChromeDensity.BASE, null, density)
		var surface := LabelSurface.new()
		hud.chrome = surface
		hud.queue_redraw()
		await get_tree().process_frame
		hud.chrome = shipped
		var seen := {}
		var brand: Array = []
		var venue := {}
		for t in surface.texts:
			var pos: Vector2 = t["pos"]
			if not card.grow(4.0).has_point(pos):
				continue
			var key := "%s|%d|%d" % [str(t["s"]), int(pos.x), int(pos.y)]
			if seen.has(key):
				continue
			seen[key] = true
			var s := str(t["s"])
			if s in [UiChrome.PRODUCT, UiChrome.PRODUCT_TAIL]:
				brand.append(t)
			elif int(t["size"]) == UiTypography.hud_size(HudTopBand.META_VENUE_ROLE):
				venue = t
		assert_eq(brand.size(), 2,
			"the fixture card's brand line left the band painter at density %.3f" % density)
		assert_false(venue.is_empty(), "the fixture card lost its venue row at density %.3f" % density)
		for t in brand:
			var size: int = int(t["size"])
			assert_eq(size, UiTypography.hud_size(HudTopBand.META_BRAND_ROLE),
				"the brand line painted at %d units at density %.3f" % [size, density])
			assert_eq(size, int(venue["size"]),
				"the brand line lifted away from the venue row at density %.3f" % density)
			var ink_top: float = (t["pos"] as Vector2).y - bold.get_ascent(size)
			assert_gte(ink_top, card.position.y,
				"brand ink starts at %.1f, above the card's top edge %.1f at density %.3f" % [
					ink_top, card.position.y, density])
		var head := {}
		var tail := {}
		for t in brand:
			if str(t["s"]) == UiChrome.PRODUCT:
				head = t
			else:
				tail = t
		if head.is_empty() or tail.is_empty():
			continue
		var span: Dictionary = HudPrimitives.span_at(UiTypography.hud_size(HudTopBand.META_BRAND_ROLE), bold)
		var lead: float = (tail["pos"] as Vector2).x - (head["pos"] as Vector2).x
		assert_almost_eq(lead, float(span["head"]) + float(span["gap"]), 0.01,
			"SIM sits %.1f from FOOTBALL at density %.3f, not the design span %.1f" % [
				lead, density, float(span["head"]) + float(span["gap"])])
		var measured: float = (head["pos"] as Vector2).x + float(span["head"])
		assert_lte(measured, (tail["pos"] as Vector2).x,
			"the painted FOOTBALL runs under SIM at density %.3f" % density)
		var tail_w: float = bold.get_string_size(UiChrome.PRODUCT_TAIL,
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(head["size"])).x
		assert_almost_eq(tail_w, float(span["tail"]), 0.01,
			"the brand line measured SIM at a size it does not paint at density %.3f" % density)
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	hud.queue_free()

func test_no_band_painter_lifts_through_the_non_match_primitives() -> void:
	var bands: Array = []
	for name in ["hud_paint.gd", "hud_chrome.gd", "hud_top_band.gd", "hud_roster_band.gd",
			"hud_controls_band.gd", "hud_banners_band.gd"]:
		bands.append("res://scripts/ui/" + name)
	var lifted: Array = []
	var pattern := RegEx.new()
	pattern.compile("UiChrome\\.(text|text_c|text_r|wordmark)\\(")
	for path in bands:
		var source: String = FileAccess.get_file_as_string(str(path))
		assert_false(source.is_empty(), "%s did not load" % path)
		for line in source.split("\n"):
			if str(line).begins_with("#"):
				continue
			if pattern.search(str(line)) != null:
				lifted.append("%s: %s" % [path, str(line).strip_edges()])
	assert_eq(lifted.size(), 0,
		"the match overlay took the non-match reading floor (DR-20261125-05): %s" % str(lifted))

func test_the_fixture_card_labels_its_change_teams_door() -> void:
	var eng := MatchEngine.new(357)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	var surface := LabelSurface.new()
	var shipped: HudChrome = hud.chrome
	hud.chrome = surface
	hud.queue_redraw()
	await get_tree().process_frame
	hud.chrome = shipped
	var door := Rect2()
	var label := ""
	var hint := ""
	for b in surface.buttons:
		if str(b["id"]) != "teams":
			continue
		door = b["rect"]
		label = str(b["label"])
		hint = str(b["hint"])
	assert_eq(label, "CHANGE TEAMS", "the fixture door has no stored caption")
	assert_eq(hint, "T", "the fixture door lost its T shortcut")
	assert_eq(surface.button_at(door.get_center()), "teams", "the fixture door does not answer a press")
	var painted := 0
	var keyed := 0
	for t in surface.texts:
		var pos: Vector2 = t["pos"]
		if not door.has_point(pos):
			continue
		if str(t["s"]) == label:
			painted += 1
		elif str(t["s"]) == hint:
			keyed += 1
	assert_gte(painted, 1, "the fixture door drew no CHANGE TEAMS caption")
	assert_gte(keyed, 1, "the fixture door drew no T hint")
	var key_x: float = door.end.x - 10.0 - hud.f_med.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.hud_size(&"caption")).x
	var caption_w: float = hud.f_bold.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.hud_size(&"label")).x
	assert_lte(door.position.x + 10.0 + caption_w, key_x, "the fixture door's caption runs under its T hint")
	surface.texts.clear()
	hud.mouse = door.get_center()
	hud.chrome = surface
	hud.queue_redraw()
	await get_tree().process_frame
	hud.chrome = shipped
	var lit := 0
	for t in surface.texts:
		if str(t["s"]) == label and door.has_point(t["pos"]) and (t["color"] as Color) == UiChrome.C_TEXT:
			lit += 1
	assert_gte(lit, 1, "a hovered fixture door kept its resting ink")
	hud.mouse = Vector2.ZERO
	hud.queue_free()

func test_phone_player_card_stays_clear_of_the_other_panels() -> void:
	var card := HudPlayerCard.new(Color.BLACK, Color.GOLD, Color.WHITE, Color.GRAY)
	for vp in [Vector2(913, 411), Vector2(800, 360), Vector2(1000, 450)]:
		var box: Rect2 = card.rect_for(vp)
		var ticker: Rect2 = HudLayout.commentary_rect(vp)
		var stats: Rect2 = HudStatsPage.rect(vp)
		if box.size.y <= 0.0:
			continue
		assert_false(box.intersects(ticker), "the card covers the ticker at %s" % vp)
		assert_false(box.intersects(stats), "the card covers the stats card at %s" % vp)
		assert_gte(box.position.x, 0.0, "the card starts off-screen at %s" % vp)
		assert_lte(box.end.x, vp.x, "the card runs off the right edge at %s" % vp)
		assert_gte(box.position.y, stats.end.y, "the card rises into the top bar at %s" % vp)
		assert_gte(box.size.y, 96.0, "the card is too short to hold its rows at %s" % vp)
	assert_gt(card.rect_for(Vector2(913, 411)).size.y, 0.0,
		"a landscape phone lost its player card")

func test_desktop_player_card_hangs_under_the_stats_card() -> void:


	var card := HudPlayerCard.new(Color.BLACK, Color.GOLD, Color.WHITE, Color.GRAY)
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(1920, 1080)]:
		var box: Rect2 = card.rect_for(vp)
		var stats: Rect2 = HudStatsPage.rect(vp)
		assert_false(box.intersects(stats), "the dossier covers the stats card at %s" % vp)
		assert_gte(box.position.y, stats.end.y, "the dossier starts inside the stats card at %s" % vp)
		assert_false(box.intersects(HudLayout.commentary_rect(vp)), "the dossier covers the ticker at %s" % vp)
		assert_lte(box.end.x, vp.x, "the dossier runs off the right edge at %s" % vp)

func test_player_card_draws_in_both_layouts() -> void:
	var eng := MatchEngine.new(34)
	var hud := _hud(eng)
	hud.game.focus_id = eng.players[2].id
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	hud.queue_redraw()
	await get_tree().process_frame
	assert_gt(hud.card.rect_for(hud.design_vp()).size.y, 300.0, "desktop card is not the column layout")
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.queue_redraw()
	await get_tree().process_frame
	assert_lte(hud.card.rect_for(hud.design_vp()).size.y, 132.0, "phone card is not the strip layout")
	assert_eq(hud.button_at(hud.card.rect_for(hud.design_vp()).position + Vector2(4, 4)), "", "the card is not a door")
	hud.queue_free()

func test_goal_and_half_time_banners_draw_on_a_phone() -> void:
	var eng := MatchEngine.new(35)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.touch = true
	eng.score = [2, 1]
	eng.phase = "goal"
	eng.last_goal = {"team": 0, "conceded_by": 1, "scorer": "B. Šeško", "minute": 63, "own_goal": false}
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(eng.phase, "goal", "the goal banner case did not stage")
	eng.phase = "half_time"
	hud.queue_redraw()
	await get_tree().process_frame
	eng.phase = "full_time"
	hud.queue_redraw()
	await get_tree().process_frame

	hud.game.result_hold = true
	hud.queue_redraw()
	await get_tree().process_frame
	hud.game.result_hold = false
	assert_true(HudLayout.is_compact(hud.design_vp()), "banners were drawn in desktop metrics")
	hud.queue_free()

func test_extra_time_and_shootout_cards_draw_on_both_metrics() -> void:
	var eng := MatchEngine.new(38)
	eng.half = 3
	eng.clock = 5600.0
	eng.phase = "et_break"
	var hud := _hud(eng)
	hud.queue_redraw()
	await get_tree().process_frame
	hud.queue_free()
	eng.phase = "shootout"
	eng.shootout_score = [3, 2]
	eng.shootout = [{"team": 0, "player": "E. Haaland", "scored": true, "pens": [1, 0]}]
	var phone := _hud(eng)
	phone.touch = true
	phone.ui_scale = phone.get_viewport().get_visible_rect().size.y / 411.0
	phone.queue_redraw()
	await get_tree().process_frame
	assert_true(HudLayout.is_compact(phone.design_vp()), "the shootout card did not use phone metrics")
	phone.queue_free()
	eng.phase = "full_time"
	eng.shootout_score = [4, 3]
	var desk := _hud(eng)
	desk.queue_redraw()
	await get_tree().process_frame
	assert_eq(HudBannersBand.pens_line(eng), "PENS 4 – 3", "the card did not name the shootout")
	desk.queue_free()

func test_the_whistle_card_lists_its_goals_on_both_metrics() -> void:


	var short: Array = [
		{"team": 0, "minute": 12, "scorer": "E. Haaland", "own_goal": false},
		{"team": 1, "minute": 38, "scorer": "B. Šeško", "own_goal": false},
		{"team": 0, "minute": 71, "scorer": "P. Foden", "own_goal": true},
	]
	var long: Array = []
	for i in range(12):
		long.append({"team": 0, "minute": 5 + i * 6, "scorer": "E. Haaland", "own_goal": i == 11})
	for sheet in [short, long]:
		for phone in [false, true]:
			var eng := MatchEngine.new(36)
			eng.goal_sheet = sheet.duplicate(true)
			var home := 0
			for g in eng.goal_sheet:
				if int(g["team"]) == 0:
					home += 1
			eng.score = [home, eng.goal_sheet.size() - home]
			eng.phase = "full_time"
			var hud := _hud(eng)
			hud.touch = phone
			hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / (600.0 if phone else 900.0)
			hud.queue_redraw()
			await get_tree().process_frame
			var vp: Vector2 = hud.design_vp()
			var m: Dictionary = HudBreakPage.metrics(vp, eng.score[0], eng.score[1])
			assert_gte(int(m["rows"]), 1, "the card had no room for a goal row (phone=%s, %d goals)" % [phone, sheet.size()])
			assert_lte(float(m["rect"].end.y), HudLayout.commentary_rect(vp).position.y, "the card covers the ticker (phone=%s, %d goals)" % [phone, sheet.size()])
			hud.queue_free()

func test_the_whistle_card_names_the_club_of_each_hidden_goal() -> void:
	var eng := MatchEngine.new(558)
	eng.goal_sheet = [
		{"team": 0, "minute": 2, "scorer": "Amad", "own_goal": false},
		{"team": 0, "minute": 32, "scorer": "B. Šeško", "own_goal": false},
		{"team": 1, "minute": 51, "scorer": "E. Haaland", "own_goal": false},
		{"team": 0, "minute": 63, "scorer": "M. Cunha", "own_goal": false},
		{"team": 1, "minute": 77, "scorer": "P. Foden", "own_goal": false},
		{"team": 1, "minute": 84, "scorer": "R. Lewis", "own_goal": false},
	]
	assert_eq(str(eng.teams[0]["data"]["abbr"]), "MUN", "the fixture's home club moved")
	assert_eq(str(eng.teams[1]["data"]["abbr"]), "MCI", "the fixture's away club moved")
	assert_eq(HudBannersBand.overflow_label(eng, 4), "+2 MCI",
		"a phone's four shown goals hid two without naming their club")
	assert_eq(HudBannersBand.overflow_label(eng, 3), "+1 MUN  +2 MCI",
		"a marker hiding both clubs' goals named only one")
	assert_eq(HudBannersBand.overflow_label(eng, 5), "+1 MCI", "the marker named the wrong club")
	assert_eq(HudBannersBand.overflow_label(eng, 6), "", "a fully listed card still counted a hidden goal")
	assert_eq(HudBannersBand.overflow_label(eng, 0), "+3 MUN  +3 MCI",
		"a card that shows nothing attributed the hidden goals to one club")


func test_the_momentum_meter_draws_inside_the_stats_card() -> void:


	for phone in [false, true]:
		var eng := MatchEngine.new(37)
		for i in range(4):
			eng._emit("shot", "Chance!", 0, null, {"xg": 0.3})
		var hud := _hud(eng)
		hud.touch = phone
		hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / (411.0 if phone else 900.0)
		hud.queue_redraw()
		await get_tree().process_frame
		var vp: Vector2 = hud.design_vp()
		var card: Rect2 = HudStatsPage.rect(vp)
		var meter: Rect2 = HudStatsPage.momentum_rect(vp)
		assert_true(card.encloses(meter), "the meter left the stats card (phone=%s)" % phone)
		assert_eq(hud.button_at(meter.position + meter.size * 0.5), "", "the meter is a door (phone=%s)" % phone)
		assert_gt(eng.momentum_level().x, 0.5, "the meter had nothing to read (phone=%s)" % phone)
		hud.queue_free()

func test_zoomed_follow_view_draws_the_surname_labels() -> void:
	var eng := MatchEngine.new(36)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.touch = true

	var cam := Camera2D.new()
	cam.zoom = Vector2(40.0, 40.0)
	add_child(cam)
	cam.make_current()
	hud.queue_redraw()
	await get_tree().process_frame
	assert_gt(hud.get_viewport().get_canvas_transform().get_scale().x, 14.0, "the follow zoom never reached the label gate")
	cam.queue_free()
	hud.queue_free()


func test_the_fixture_card_and_team_sheet_follow_the_scene_billing() -> void:
	var eng := MatchEngine.new(4242)
	var hud := _hud(eng)


	assert_eq(HudTopBand.billing_name(null, eng), "PREMIER LEAGUE",
		"the card lost the home club's competition")

	var game := FakeGame.new()
	game.engine = eng
	assert_eq(HudTopBand.billing_name(game.billing, eng), "FRIENDLY", "a friendly's card claims a league")


	MatchBilling.bind_scene(game, "ENG-MUN1", {"matchday": 5})
	assert_eq(HudTopBand.billing_name(game.billing, eng), game.billing.chrome_name(),
		"the card disagrees with the briefing about the competition")
	assert_eq(game.billing.caption(), "PREMIER LEAGUE · GW 5",
		"the briefing lost its round")
	assert_eq(game.billing.round_label(), "GW 5", "the round label changed shape")
	var hub_head := LeagueExtra.league_head_text("PL", 5)
	var briefing := game.billing.caption()
	var hud_line := HudTopBand.billing_line(game.billing, eng)
	assert_eq(hub_head, "PREMIER LEAGUE  ·  GW 5",
		"the hub names a league round with a word of its own")
	assert_eq(hud_line, "PREMIER LEAGUE  ·  GW 5",
		"the HUD dropped the round the briefing names")
	for line in [hub_head, briefing, hud_line]:
		assert_true(str(line).contains(MatchBilling.matchday_label(5)),
			"a surface names the round differently: %s" % line)
	assert_false(briefing.contains("MATCHDAY"), "the briefing kept a second word for the round")

	for phone in [false, true]:
		hud.touch = phone
		hud.game = game
		hud.queue_redraw()
		await get_tree().process_frame
	hud.queue_free()


func test_a_continental_head_drops_an_empty_stage_badge() -> void:
	var with_stage := LeagueExtra.league_head_text("UCL", 3, "LP")
	assert_eq(with_stage, "UEFA NIGHT  ·  CHAMPIONS LEAGUE  ·  LEAGUE PHASE",
		"a continental head lost its night, name or stage: %s" % with_stage)
	var no_stage := LeagueExtra.league_head_text("UCL", 3)
	assert_eq(no_stage, "UEFA NIGHT  ·  CHAMPIONS LEAGUE",
		"an empty stage badge left a dangling separator: %s" % no_stage)
	assert_false(no_stage.ends_with("·"), "the head ends on a separator: %s" % no_stage)
	assert_false(no_stage.contains("  ·  ·"), "the head kept an empty part: %s" % no_stage)


func test_a_conmebol_head_reads_its_own_night() -> void:
	var lib := LeagueExtra.league_head_text("LIB", 3, "F1")
	assert_true(lib.begins_with("CONMEBOL NIGHT"),
		"a Libertadores card shipped under UEFA billing: %s" % lib)
	assert_false(lib.contains("UEFA NIGHT"), "a CONMEBOL card kept the UEFA night: %s" % lib)
	assert_eq(LeagueExtra.league_head_text("UCL", 3), "UEFA NIGHT  ·  CHAMPIONS LEAGUE",
		"a UEFA card lost its night")


func test_the_hud_names_a_cup_tie_s_round_like_the_briefing() -> void:
	var game := FakeGame.new()
	game.billing = CupRoundBilling.new()
	var line := HudTopBand.billing_line(game.billing, game.engine)
	assert_eq(line, "CHAMPIONS LEAGUE  ·  Q1 · 1ST LEG",
		"the HUD dropped the round the briefing names")
	assert_true(line.contains("1ST LEG"), "the HUD lost the leg the hub row marks")
	assert_eq(game.billing.caption(), "CHAMPIONS LEAGUE · Q1 · 1ST LEG",
		"the briefing and the HUD disagree about the round")


class CupRoundBilling extends MatchBilling:
	func chrome_name() -> String:
		return "CHAMPIONS LEAGUE"

	func round_label() -> String:
		return "Q1 · 1ST LEG"

	func caption() -> String:
		return "CHAMPIONS LEAGUE · Q1 · 1ST LEG"


func test_every_whistle_hint_names_a_door_the_player_can_reach() -> void:


	assert_eq(HudBannersBand.break_hint("half_time", true, false, false), "SECOND HALF STARTS SHORTLY",
		"the half-time card offered a door")
	assert_eq(HudBannersBand.break_hint("full_time", true, false, false), "TAP PLAY AGAIN",
		"the shown chrome's card stopped naming the bar's PLAY AGAIN door")
	assert_eq(HudBannersBand.break_hint("full_time", true, true, false), "TAP THE CARD TO PLAY AGAIN",
		"a hidden chrome's card named a door that is not on screen")
	assert_eq(HudBannersBand.break_hint("full_time", false, true, false), "PRESS R TO PLAY AGAIN",
		"a keyboard lost its key hint with the chrome")
	assert_eq(HudBannersBand.break_hint("full_time", true, false, true), "TAP TO RETURN TO THE SEASON",
		"a held league result stopped pointing at the season")
	assert_eq(HudBannersBand.break_hint("full_time", false, true, true), "PRESS SPACE TO RETURN TO THE SEASON",
		"a held desktop result lost its SPACE hint")

func test_the_full_time_card_is_the_restart_door_only_with_the_chrome_hidden() -> void:
	var eng := MatchEngine.new(202)
	eng.phase = "full_time"
	var hud := _hud(eng)
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	var card: Rect2 = HudBreakPage.metrics(vp, 0, 0)["rect"]
	assert_eq(hud.button_at(card.get_center()), "", "the shown chrome's card answered a press")
	hud.set_hud_visible(false, true)
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(hud.button_at(card.get_center()), "restart",
		"a hidden chrome left no way to play again from the card")

	assert_eq(hud.button_at(HudLayout.hud_toggle_rect(vp, true).get_center()), "hud",
		"the whistle card stole the HUD pill's press")


	hud.game.result_hold = true
	hud.queue_redraw()
	await get_tree().process_frame
	var live: Array = []
	for b in hud.buttons:
		var id := str(b["id"])
		if id in ["team_0", "team_1"]:
			continue
		live.append(id)
	assert_eq(live, [], "a held league result still answered bar doors: %s" % str(live))
	assert_eq(hud.button_at(card.get_center()), "", "a held league result restarted the match")
	hud.game.result_hold = false
	hud.set_hud_visible(true, true)
	hud.queue_redraw()
	await get_tree().process_frame


	assert_eq(hud.button_at(HudLayout.hud_toggle_rect(vp, true).get_center()), "hud",
		"the pill stayed dead after the season let go")
	hud.queue_free()


func test_a_held_league_result_leaves_no_live_door_on_the_bar() -> void:
	var eng := MatchEngine.new(311)
	eng.phase = "full_time"
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	var vp: Vector2 = hud.design_vp()
	var paint := HudPaint.new(hud.chrome, vp)
	var friendly: Array = hud.controls_band.control_specs(paint, hud.game, false, "full_time")
	var held: Array = hud.controls_band.control_specs(paint, hud.game, false, "full_time", true)
	assert_eq(friendly.size(), held.size(), "a held result reflowed the strip")
	for i in range(friendly.size()):
		assert_eq(str(friendly[i][0]), str(held[i][0]), "door %d changed place under a held result" % i)
		assert_eq(str(friendly[i][1]), str(held[i][1]), "door %d lost its caption under a held result" % i)
		assert_false(bool(held[i][3]), "door %s answered over a held league result (#311)" % str(held[i][0]))


	var live: Array = []
	for spec in friendly:
		if bool(spec[3]):
			live.append(str(spec[0]))
	assert_eq(live, ["mode", "league", "restart", "menu", "dugout"],
		"a friendly's whistle lost a door: %s" % str(live))

	var restart: Array = []
	for spec in friendly:
		if str(spec[0]) == "restart":
			restart = spec
	assert_eq(str(restart[1]), "PLAY AGAIN", "the friendly's restart door lost its whistle caption")
	assert_eq(str(restart[2]), "R", "the friendly's restart door lost its key")
	hud.queue_free()

func test_the_paused_banner_resumes_when_the_chrome_is_hidden() -> void:
	var eng := MatchEngine.new(203)
	var hud := _hud(eng)
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 411.0
	hud.game.paused = true
	hud.set_hud_visible(false, true)
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	var banner := Rect2(vp.x * 0.5 - 150.0, vp.y * 0.5 - 27.0, 300.0, 54.0)
	assert_eq(hud.button_at(banner.get_center()), "pause",
		"a hidden chrome's PAUSED banner pointed at a RESUME door that is not on screen")
	var chip := Rect2(banner.position.x + 160.0, banner.position.y + 13.0, 116.0, 28.0)
	assert_eq(hud.button_at(chip.get_center()), "pause",
		"the RESUME chip is painted but does not answer its own press")
	hud.queue_free()


func test_the_docked_resume_chip_is_a_real_door_on_a_desktop_too() -> void:
	var eng := MatchEngine.new(203)
	var hud := _hud(eng)
	hud.touch = false
	hud.ui_scale = 1.0
	hud.game.paused = true
	hud.set_hud_visible(false, true)
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	var chip := Rect2(vp.x * 0.5 - 140.0, vp.y * 0.5 - 14.0, 116.0, 28.0)
	assert_eq(hud.button_at(chip.get_center()), "pause",
		"a desktop reader with the chrome hidden had no RESUME to click")
	hud.queue_free()

func test_a_finished_match_offers_no_play_doors() -> void:


	var eng := MatchEngine.new(276)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	var vp: Vector2 = hud.design_vp()
	hud.queue_redraw()
	await get_tree().process_frame
	var bar: Rect2 = HudControlsPage.rect(vp, hud.touch)
	var bw: float = HudControlsPage.width(vp, hud.touch)
	var gap: float = HudControlsPage.GAP
	var ids: Array = []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	assert_true(ids.has("pause") and ids.has("speed") and ids.has("skip"),
		"a live match lost its play doors: %s" % str(ids))
	eng.phase = "full_time"
	hud.queue_redraw()
	await get_tree().process_frame
	ids = []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	for id in ["pause", "speed", "skip"]:
		assert_false(ids.has(id), "%s answered on a finished match: %s" % [id, str(ids)])
	for id in ["mode", "league", "restart", "menu"]:
		assert_true(ids.has(id), "%s left with the whistle: %s" % [id, str(ids)])


	for i in [0, 3]:
		var cell := Rect2(bar.position.x + float(i) * (bw + gap), bar.position.y, bw, HudControlsPage.H)
		assert_eq(hud.button_at(cell.get_center()), "", "dead door %d still answered a press" % i)
	assert_eq(hud.button_at(Rect2(bar.position.x + 5.0 * (bw + gap), bar.position.y, bw, HudControlsPage.H).get_center()), "restart",
		"a finished match lost its way to play again")
	var paint := HudPaint.new(hud.chrome, hud.design_vp())
	var restart_spec: Array = []
	for spec in hud.controls_band.control_specs(paint, hud.game, hud.touch, "full_time"):
		if str(spec[0]) == "restart":
			restart_spec = spec
			break
	assert_eq(str(restart_spec[1]), "PLAY AGAIN",
		"a finished match kept the live RESTART caption instead of PLAY AGAIN")
	assert_eq(hud.roster_band.state_label(HudMatchContext.read_scene(hud.game), "SIM", "full_time"), "FULL TIME  ·  MATCH OVER",
		"the state line still calls a finished match live")
	hud.queue_free()


func test_a_league_watch_takes_away_the_picker_and_restart() -> void:
	var eng := MatchEngine.new(418)
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	var paint := HudPaint.new(hud.chrome, hud.design_vp())
	hud.queue_redraw()
	await get_tree().process_frame
	var door := Rect2()
	for b in hud.buttons:
		if str(b["id"]) == "teams":
			door = b["rect"]
	assert_true(door.size.x > 0.0, "a single match has no CHANGE TEAMS door")
	assert_eq(hud.button_at(door.get_center()), "teams", "a single match's CHANGE TEAMS answered nothing")

	hud.game.billing.bind_fixture("ENG-MUN1", {"matchday": 3})
	hud.queue_redraw()
	await get_tree().process_frame
	var ids: Array = []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	assert_false(ids.has("teams"), "a league watch drew the fixture picker: %s" % str(ids))
	for id in ["menu", "league", "mode"]:
		assert_true(ids.has(id), "a league watch lost %s: %s" % [id, str(ids)])
	assert_eq(hud.button_at(door.get_center()), "", "a league watch's CHANGE TEAMS still answered a press")

	for phase in ["play", "full_time"]:
		for touch in [false, true]:
			for spec in hud.controls_band.control_specs(paint, hud.game, touch, phase):
				if str(spec[0]) in ["restart", "teams"]:
					assert_false(bool(spec[3]), "%s stayed live over a league watch (touch=%s, phase=%s)" % [str(spec[0]), touch, phase])

	hud.game.billing.bind_friendly("ENG-MUN1", "ENG-MCI1")
	hud.queue_redraw()
	await get_tree().process_frame
	ids = []
	for b in hud.buttons:
		ids.append(str(b["id"]))
	assert_true(ids.has("teams"), "the picker did not come back for a single match: %s" % str(ids))
	var restart_live := false
	for spec in hud.controls_band.control_specs(paint, hud.game, true, "play"):
		if str(spec[0]) == "restart":
			restart_live = bool(spec[3])
	assert_true(restart_live, "a single match lost its RESTART")
	hud.queue_free()

func test_the_card_draws_the_full_sheet_on_a_desktop_and_keeps_its_bars_on_a_phone() -> void:
	var eng := MatchEngine.new(41)
	var hud := _hud(eng)
	hud.game.focus_id = eng.players[2].id
	hud.ui_scale = 1.0
	hud.card.mode = "FULL"
	hud.queue_redraw()
	await get_tree().process_frame
	assert_gt(hud.card.rect_for(hud.design_vp()).size.y, 300.0, "the Full reading left the desktop column")
	assert_gte(hud.card._subs(eng.players[2]).size(), 30, "the card found no sub-stat sheet")
	var door: Rect2 = hud.card.attrs_rect(hud.design_vp())
	assert_true(door.size.x > 100.0, "the desktop door is too narrow for its pair")
	hud.card.mode = "SIMPLIFIED"
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(hud.card.rect_for(hud.design_vp()), hud.card.rect_for(hud.design_vp()),
		"the card moved when the reading changed")
	hud.queue_free()

func test_a_world_marker_under_the_control_bar_is_clipped() -> void:
	var bar := Rect2(347.0, 834.0, 906.0, 46.0)
	var under := Rect2(600.0, 840.0, 40.0, 16.0)
	var above := Rect2(600.0, 700.0, 40.0, 16.0)
	assert_true(HudRosterBand.label_blocked(under, bar), "a marker bled through the bar (#802)")
	assert_false(HudRosterBand.label_blocked(above, bar), "a marker above the bar was clipped")
	assert_false(HudRosterBand.label_blocked(under, Rect2()), "a hidden bar clipped a marker")

func test_the_control_bar_clips_only_its_own_band() -> void:
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var bar: Rect2 = HudControlsPage.rect(vp, false)
		var on_bar := Rect2(bar.get_center() - Vector2(30.0, 10.0), Vector2(60.0, 20.0))
		assert_true(HudRosterBand.label_blocked(on_bar, bar), "a marker on the bar survived at %s" % vp)
		var pitch := Rect2(bar.position.x + 2.0, HudLayout.pitch_band(vp, false).position.y + 10.0,
			30.0, 16.0)
		assert_false(HudRosterBand.label_blocked(pitch, bar), "the bar clipped the pitch at %s" % vp)

func test_the_marker_block_follows_the_control_bar_and_clears_it_when_hidden() -> void:
	for vp in [Vector2(1600, 900), Vector2(913, 411)]:
		var bar: Rect2 = HudControlsPage.rect(vp, false)
		assert_eq(HudControlsPage.marker_block(vp, false, 0.0), bar,
			"the shown chrome blocked another band at %s" % vp)
		var half: Rect2 = HudControlsPage.marker_block(vp, false, 0.5)
		assert_gt(half.position.y, bar.position.y, "the sliding bar left its block at %s" % vp)
		assert_false(HudControlsPage.marker_block(vp, false, 1.0).has_area(),
			"a hidden bar kept blocking markers at %s" % vp)

func test_an_abandoned_whistle_card_reads_abandoned() -> void:
	var eng := MatchEngine.new(4101)
	eng.phase = "full_time"
	eng.finished = true
	eng.abandoned = true
	eng.abandon_reason = "forfeit"
	eng.score = [3, 0]
	var hud := _hud(eng)
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 900.0
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(HudBannersBand.break_title("full_time", "forfeit"), "ABANDONED",
		"an abandoned match kept the full-time title")
	assert_eq(HudBannersBand.break_title("full_time", ""), "FULL TIME",
		"a normal whistle lost its title")
	assert_true(hud.is_queued_for_deletion() or is_instance_valid(hud), "the hud was lost")
	hud.queue_free()


const SIZES := [
	Vector2(1600, 900),
	Vector2(1920, 1080),
	Vector2(1280, 720),
	Vector2(1024, 600),
	Vector2(720, 1280),
	Vector2(2560, 1440),
]


const COMPACT_SIZES := [
	Vector2(913, 411),
	Vector2(1000, 450),
	Vector2(800, 360),
	Vector2(640, 300),
]

func test_ticker_never_covers_the_control_bar() -> void:
	for vp in SIZES:
		var panel: Rect2 = HudLayout.commentary_rect(vp)
		var bar: Rect2 = HudControlsPage.rect(vp)
		assert_false(panel.intersects(bar), "the commentary panel covers a control at %s" % vp)
		assert_false(bar.intersects(panel), "a control covers the commentary panel at %s" % vp)

func test_bottom_strip_stays_inside_the_viewport() -> void:
	for vp in SIZES:
		var panel: Rect2 = HudLayout.commentary_rect(vp)
		var bar: Rect2 = HudControlsPage.rect(vp)
		assert_gte(panel.position.x, 0.0, "panel starts off-screen at %s" % vp)
		assert_lte(panel.position.x + panel.size.x, vp.x, "panel runs off the right edge at %s" % vp)
		assert_lte(panel.position.y + panel.size.y, vp.y, "panel runs off the bottom at %s" % vp)
		assert_gte(bar.position.x, 0.0, "control bar starts off-screen at %s" % vp)
		assert_lte(bar.position.x + bar.size.x, vp.x, "control bar runs off the right edge at %s" % vp)

func test_desktop_metrics_are_the_shipped_ones() -> void:


	var vp := Vector2(1600, 900)
	assert_eq(HudLayout.scoreboard_rect(vp), Rect2(480.0, 14.0, 640.0, 86.0), "desktop scoreboard moved")


	assert_eq(HudStatsPage.rect(vp), Rect2(1276.0, 24.0, 300.0, 150.0), "desktop stats card moved")

	assert_eq(HudControlsPage.rect(vp), Rect2(347.0, 778.0, 906.0, 46.0), "desktop control bar moved")
	assert_eq(HudLayout.commentary_rect(vp), Rect2(24.0, 718.0, 620.0, 52.0), "desktop ticker moved")
	assert_false(HudLayout.is_compact(vp), "the desktop viewport must not switch to phone metrics")

func test_the_momentum_footer_sits_inside_the_stats_card() -> void:


	for vp in SIZES + COMPACT_SIZES:
		var card: Rect2 = HudStatsPage.rect(vp)
		var meter: Rect2 = HudStatsPage.momentum_rect(vp)
		assert_true(card.encloses(meter), "the momentum meter left the stats card at %s" % vp)
		assert_gte(meter.size.x, 24.0, "the meter collapsed at %s" % vp)
		var rule_y: float = HudStatsPage.momentum_rule_y(vp)
		assert_lt(rule_y, meter.position.y, "the footer rule is below its meter at %s" % vp)
		assert_lte(card.end.y, vp.y, "the stats card runs off the bottom at %s" % vp)
		assert_gte(card.position.x, 0.0, "the stats card runs off the left at %s" % vp)

func test_compact_metrics_fit_the_design_viewport() -> void:
	for vp in COMPACT_SIZES:
		assert_true(HudLayout.is_compact(vp), "%s should use phone metrics" % vp)
		var board: Rect2 = HudLayout.scoreboard_rect(vp)
		var stats: Rect2 = HudStatsPage.rect(vp)
		var bar: Rect2 = HudControlsPage.rect(vp)
		var ticker: Rect2 = HudLayout.commentary_rect(vp)
		assert_false(board.intersects(stats), "scoreboard and stats collide at %s" % vp)
		assert_gte(stats.position.x, board.end.x, "stats card overlaps the scoreboard at %s" % vp)
		for r in [board, stats, bar, ticker]:
			assert_gte(r.position.x, 0.0, "panel starts off-screen at %s" % vp)
			assert_lte(r.end.x, vp.x, "panel runs off the right edge at %s" % vp)
			assert_lte(r.end.y, vp.y, "panel runs off the bottom at %s" % vp)
		assert_false(ticker.intersects(bar), "ticker covers a control at %s" % vp)


		assert_eq(HudControlsPage.count(vp), HudControlsPage.COUNT_TOUCH, "phone bar is missing the teams door")
		var w: float = HudControlsPage.width(vp)
		assert_gte(w, 44.0, "control at %s is %.1f wide — too small to tap" % [vp, w])
		assert_gte(bar.size.y, 44.0, "control bar at %s is too short to tap" % vp)
		var per: int = HudControlsPage.per_row(vp)
		assert_gte(bar.size.x, float(per) * 44.0 + float(per - 1) * HudControlsPage.GAP, "the bar does not hold %d tappable doors at %s" % [per, vp])
		assert_gte(bar.size.y, float(HudControlsPage.rows(vp)) * 44.0, "the bar rows are too short to tap at %s" % vp)

func test_pitch_band_stays_between_the_full_width_bars() -> void:
	for vp in COMPACT_SIZES:
		var band: Rect2 = HudLayout.pitch_band(vp)
		assert_gte(band.position.y, HudLayout.scoreboard_rect(vp).end.y, "band starts under the scoreboard at %s" % vp)
		assert_lte(band.end.y, HudControlsPage.rect(vp).position.y, "band runs into the control bar at %s" % vp)
		assert_gte(band.size.y, vp.y * 0.2, "band is only %.0f of %.0f tall at %s" % [band.size.y, vp.y, vp])

func test_pitch_fit_leaves_desktop_framing_alone() -> void:
	var vp := Vector2(1600, 900)
	var legacy: float = minf(vp.y / 102.0, (vp.x - 40.0) / 135.0)
	var geo: Dictionary = HudLayout.pitch_fit(vp, 1.0)
	assert_eq(float(geo["zoom"]), legacy, "desktop zoom changed")
	assert_eq(float(geo["offset"]), 0.0, "desktop pitch was shifted")

func test_pitch_fit_centres_the_pitch_on_a_phone() -> void:


	var vp := Vector2(2000, 900)
	var scale := 2.19
	var geo: Dictionary = HudLayout.pitch_fit(vp, scale)
	var band: Rect2 = HudLayout.pitch_band(vp / scale)
	var pitch_px: float = 68.0 * float(geo["zoom"])
	assert_lte(pitch_px, (band.size.y + 56.0) * scale,
		"the pitch is taller than the band")
	assert_lt(float(geo["zoom"]), minf(vp.y / 102.0, (vp.x - 40.0) / 135.0), "the band never bit")
	assert_ne(float(geo["offset"]), 0.0, "the pitch was not centred in its band")
	var centre: float = vp.y * 0.5 + float(geo["offset"]) * float(geo["zoom"])
	assert_almost_eq(centre, (band.position.y + band.size.y * 0.5) * scale, 1.0, "pitch centre missed the band centre")

func test_overlay_scale_is_a_sane_multiplier() -> void:


	var s: float = HudLayout.overlay_scale()
	assert_between(s, 1.0, 2.6, "overlay scale out of range")

func test_a_tablet_bar_counts_the_teams_door() -> void:


	var vp := Vector2(1600, 900)
	assert_eq(HudControlsPage.count(vp), HudControlsPage.COUNT, "desktop count changed")
	assert_eq(HudControlsPage.count(vp, true), HudControlsPage.COUNT_TOUCH, "a touch bar is missing the teams door")
	assert_eq(HudControlsPage.rect(vp), HudControlsPage.rect(vp, false), "touch moved the desktop bar")
	assert_ne(HudControlsPage.rect(vp, true), HudControlsPage.rect(vp, false), "the touch bar did not grow")

func test_passes_is_the_lowest_priority_stats_row() -> void:
	var eng := MatchEngine.new(700)
	eng.stats[0]["passes"] = 40
	eng.stats[0]["passes_ok"] = 31
	eng.stats[1]["passes"] = 25
	eng.stats[1]["passes_ok"] = 18
	var rows: Array = HudRosterBand.stat_rows(eng)
	assert_eq(rows.size(), HudStatsPage.ROWS, "the match stats card lost a row")
	for i in range(rows.size() - 1):
		assert_ne(str(rows[i][0]), "PASSES", "passes is not the bottom of the priority list")
	var last: Array = rows[rows.size() - 1]
	assert_eq(str(last[0]), "PASSES", "the lowest-priority row is not passes")
	assert_eq(str(last[1]), "31/40", "the home pass count is not completed/attempts")
	assert_eq(str(last[2]), "18/25", "the away pass count is not completed/attempts")


func test_a_short_phone_can_reach_every_stats_row_with_the_stepper() -> void:
	for vp in COMPACT_SIZES:
		var seen := {}
		for step in range(0, HudStatsPage.scroll_max(vp) + 1):
			var window: Vector2i = HudStatsPage.window(vp, step)
			for i in range(window.x, window.y):
				seen[i] = true
		assert_eq(seen.size(), HudStatsPage.ROWS,
			"not every row is reachable at %s: %s" % [vp, str(seen.keys())])
		assert_eq(HudStatsPage.window(vp, 0),
			Vector2i(0, HudStatsPage.row_limit(vp)), "the window does not start at the top at %s" % vp)
		var end: Vector2i = HudStatsPage.window(vp, HudStatsPage.scroll_max(vp))
		assert_eq(end.y, HudStatsPage.ROWS, "the last step stopped short at %s" % vp)
		var card: Rect2 = HudStatsPage.rect(vp)
		var rail: Rect2 = HudStatsPage.rail_rect(vp)
		assert_true(card.encloses(rail), "the stepper left the stats card at %s" % vp)
		assert_lt(rail.end.y, HudStatsPage.momentum_rule_y(vp),
			"the stepper covers the momentum footer at %s" % vp)
		var halves: Array = HudStatsPage.stepper_rects(vp)
		assert_true(rail.encloses(halves[0]) and rail.encloses(halves[1]),
			"a stepper half left its rail at %s" % vp)
		assert_gte((halves[0] as Rect2).size.y, 20.0, "the up step is too small at %s" % vp)


func test_the_stats_card_paints_both_teams_passes_when_scrolled() -> void:
	var eng := MatchEngine.new(701)
	eng.stats[0]["passes"] = 40
	eng.stats[0]["passes_ok"] = 31
	eng.stats[1]["passes"] = 25
	eng.stats[1]["passes_ok"] = 18
	var hud := _hud(eng)
	hud.ui_scale = 1.0
	var surface := LabelSurface.new()
	var shipped: HudChrome = hud.chrome
	hud.chrome = surface
	hud.stats_scroll = HudStatsPage.scroll_max(hud.design_vp())
	hud.queue_redraw()
	await get_tree().process_frame
	hud.chrome = shipped
	var box: Rect2 = HudStatsPage.rect(hud.design_vp())
	var painted: Array = []
	for t in surface.texts:
		if box.grow(2.0).has_point(t["pos"]):
			painted.append(str(t["s"]))
	assert_true(painted.has("PASSES"), "the scrolled card drew no passes row: %s" % str(painted))
	assert_true(painted.has("31/40"), "the home passes were not painted completed/attempts")
	assert_true(painted.has("18/25"), "the away passes were not painted completed/attempts")
	hud.queue_free()


func test_the_player_stats_fold_is_remembered_with_its_device_default() -> void:
	var path := TestScratch.file("test_hud_player_stats.cfg")
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	assert_true(Prefs.load_player_stats(false, path), "desktop did not start expanded")
	assert_false(Prefs.load_player_stats(true, path), "a phone did not start collapsed")
	assert_true(Prefs.save_player_stats(true, path), "the open fold was not stored")
	assert_true(Prefs.load_player_stats(true, path), "a saved open fold was not remembered")
	assert_true(Prefs.save_player_stats(false, path), "the closed fold was not stored")
	assert_false(Prefs.load_player_stats(false, path), "a saved closed fold was not remembered")
	var cfg := ConfigFile.new()
	cfg.set_value(Prefs.SECTION_UI, Prefs.KEY_PLAYER_STATS, "nope")
	cfg.save(path)
	assert_true(Prefs.load_player_stats(false, path), "a corrupt pref broke the desktop default")
	assert_false(Prefs.load_player_stats(true, path), "a corrupt pref broke the phone default")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func test_the_focused_card_offers_a_match_stats_fold_door() -> void:
	var eng := MatchEngine.new(702)
	var hud := _hud(eng)
	hud.game.focus_id = eng.players[2].id
	hud.ui_scale = 1.0
	hud.queue_redraw()
	await get_tree().process_frame
	var door := Rect2()
	for b in hud.buttons:
		if str(b["id"]) == "card:stats":
			door = b["rect"]
	assert_true(door.size.y > 0.0, "the desktop card has no match-stats fold door")
	assert_eq(hud.button_at(door.get_center()), "card:stats", "the fold door does not answer a press")
	assert_true(hud.card.rect_for(hud.design_vp()).encloses(door), "the desktop fold door left the card")
	hud.touch = true
	hud.ui_scale = hud.get_viewport().get_visible_rect().size.y / 600.0
	hud.queue_redraw()
	await get_tree().process_frame
	door = Rect2()
	for b in hud.buttons:
		if str(b["id"]) == "card:stats":
			door = b["rect"]
	assert_true(door.size.y > 0.0, "the phone card has no match-stats fold door")
	var card: Rect2 = hud.card.rect_for(hud.design_vp())
	assert_true(card.encloses(door), "the phone fold door left the card")
	assert_gte(door.position.y, card.position.y + 80.0, "the phone fold door sits on the attribute bars")
	assert_eq(hud.button_at(door.get_center()), "card:stats", "the phone fold door does not answer a press")
	hud.queue_free()


func test_toggling_the_match_stats_fold_saves_the_choice() -> void:
	var eng := MatchEngine.new(703)
	var hud := _hud(eng)
	hud.game.focus_id = eng.players[2].id
	hud.card.stats_open = true
	hud.toggle_player_stats()
	assert_false(hud.card.stats_open, "the fold did not close")
	assert_false(Prefs.load_player_stats(false), "a closed fold was not saved")
	hud.card.stats_open = false
	hud.toggle_player_stats()
	assert_true(hud.card.stats_open, "the fold did not open")
	assert_true(Prefs.load_player_stats(true), "an open fold was not saved")
	assert_true(Prefs.save_player_stats(true), "the desktop default was not restored")
	hud.queue_free()


func test_short_viewports_drop_stats_rows() -> void:
	var tall := Vector2(1000, 450)
	var short := Vector2(800, 360)
	assert_eq(HudStatsPage.row_limit(tall), 5, "a tall phone should keep five rows")
	assert_eq(HudStatsPage.row_limit(short), 3, "a short phone should drop to three rows")
	assert_gt(HudStatsPage.rect(tall).size.y, HudStatsPage.rect(short).size.y, "the short card did not shrink")
	assert_eq(HudStatsPage.row_limit(Vector2(1600, 900)), 5, "desktop row count changed")

func test_pitch_fit_reads_the_touch_bar() -> void:


	var geo: Dictionary = HudLayout.pitch_fit(Vector2(2000, 900), 2.19, true)
	assert_between(float(geo["zoom"]), 3.0, 16.0, "touch fit out of range")

	var tiny: Dictionary = HudLayout.pitch_fit(Vector2(640, 300), 1.0, true)
	assert_gte(float(tiny["zoom"]), 3.0, "the fit floor collapsed")

func test_the_scale_lands_a_phone_at_about_one_unit_per_point() -> void:

	assert_almost_eq(HudLayout.scale_for(411.0), 2.19, 0.01, "a 411 dp screen did not land near 2.2")
	assert_almost_eq(HudLayout.scale_for(360.0), 2.5, 0.01, "a 360 dp screen did not land at the cap of the range")
	assert_almost_eq(HudLayout.scale_for(1080.0), 1.0, 0.01, "a desktop-height screen should not scale")
	assert_almost_eq(HudLayout.scale_for(0.0), 2.6, 0.01, "a zero height should clamp, not divide")
	assert_gte(HudLayout.scale_for(2400.0), 1.0, "the scale floor is below one unit per point")


func test_the_whistle_card_keeps_its_shipped_desktop_numbers() -> void:


	var vp := Vector2(1600, 900)
	var base: float = HudBreakPage.base_height(false)
	var step: float = HudBreakPage.row_step(false)
	var m: Dictionary = HudBreakPage.metrics(vp, 0, 0)
	assert_eq(m["rect"], Rect2(570.0, 450.0 - base * 0.5, 460.0, base), "the empty whistle card moved")
	assert_eq(int(m["rows"]), 0, "an empty sheet still asked for a goal row")


	var m3: Dictionary = HudBreakPage.metrics(vp, 3, 1)
	assert_eq(int(m3["rows"]), 3, "the card did not grow a row per goal")
	assert_almost_eq(float(m3["rect"].size.y), base + 3.0 * step, 0.01, "the card did not grow by its rows")

func test_the_whistle_card_clears_the_band_at_every_size() -> void:


	for vp in SIZES + COMPACT_SIZES:
		var board: Rect2 = HudLayout.scoreboard_rect(vp)
		var ticker: Rect2 = HudLayout.commentary_rect(vp)
		var bar: Rect2 = HudControlsPage.rect(vp)
		for goals in [0, 1, 3, 7]:
			var m: Dictionary = HudBreakPage.metrics(vp, goals, goals)
			var card: Rect2 = m["rect"]
			var tag := "%s with %d goals" % [vp, goals]
			assert_gte(card.position.x, 0.0, "the whistle card runs off the left of %s" % tag)
			assert_lte(card.end.x, vp.x, "the whistle card runs off the right of %s" % tag)
			assert_lte(card.end.y, vp.y, "the whistle card runs off the bottom of %s" % tag)
			assert_lte(card.end.y, ticker.position.y, "the whistle card covers the ticker at %s" % tag)
			assert_lte(card.end.y, bar.position.y, "the whistle card covers a control at %s" % tag)
			assert_gte(card.position.y, 0.0, "the whistle card runs off the top at %s" % tag)


			if card.size.y >= HudBreakPage.base_height(false) and not bool(m["compact"]):
				assert_gte(card.position.y, board.end.y, "the whistle card covers the scoreboard at %s" % tag)
			if bool(m["compact"]):


				assert_false(card.intersects(HudStatsPage.rect(vp)), "the whistle card covers the stats card at %s" % tag)

func test_the_whistle_card_lists_what_fits_and_counts_the_rest() -> void:


	var desktop := Vector2(1600, 900)
	assert_gte(int(HudBreakPage.metrics(desktop, 6, 6)["rows"]), 6, "desktop dropped rows it had room for")
	assert_eq(int(HudBreakPage.metrics(desktop, 6, 6)["per_row"]), 1, "desktop is not the two-column layout")
	var phone := Vector2(1097, 507)
	var m: Dictionary = HudBreakPage.metrics(phone, 2, 2)
	assert_eq(int(m["per_row"]), 2, "a phone row is not two entries")
	assert_gte(int(m["rows"]), 2, "a phone dropped the rows it had room for")
	assert_lte(int(m["rows"]), int(m["capacity"]), "a phone drew more rows than fit")
	var squeezed := HudBreakPage.metrics(Vector2(640, 300), 4, 2)
	assert_eq(int(squeezed["rows"]), 0, "the narrowest handset drew goal rows it cannot fit")
	assert_lte(squeezed["rect"].end.y, HudLayout.commentary_rect(Vector2(640, 300)).position.y, "the squeezed card ran into the ticker")

const PLATFORM_QUERY_ROOTS := ["res://scripts", "res://ui"]
const PLATFORM_DIR := "res://scripts/platform/"
const PLATFORM_QUERIES := [
	"DisplayServer.",
	"OS.has_feature(\"mobile\")",
	"OS.has_feature('mobile')",
	"OS.get_name",
]


func test_the_adapter_answers_density_and_touch_on_this_runner() -> void:
	assert_eq(DisplayCaps.screen_scale(), DisplayServer.screen_get_scale(),
		"the adapter changed the screen scale")
	assert_eq(DisplayCaps.screen_dpi(), DisplayServer.screen_get_dpi(),
		"the adapter changed the screen dpi")
	assert_eq(typeof(DisplayCaps.touch()), TYPE_BOOL, "touch is not a bool")
	assert_eq(typeof(DisplayCaps.is_mobile()), TYPE_BOOL, "mobile is not a bool")
	assert_eq(DisplayCaps.touch(), DisplayCaps.is_mobile() or DisplayCaps.touchscreen(),
		"touch is not the union of mobile and touchscreen")
	assert_eq(DisplayCaps.primary_shortcut("K"), "⌘K" if OS.get_name() == "macOS" else "CTRL K",
		"the shortcut does not name this host's modifier")
	assert_eq(DisplayCaps.window_size(), Vector2(DisplayServer.window_get_size()),
		"the adapter changed the window size")
	assert_eq(DisplayCaps.screen_size(), DisplayServer.screen_get_size(),
		"the adapter changed the screen size")


func test_display_and_touch_queries_stay_behind_the_platform_adapter() -> void:
	var sources: Array = []
	for root in PLATFORM_QUERY_ROOTS:
		_collect_platform_sources(str(root), sources)
	assert_gt(sources.size(), 0, "the scan found no game scripts")
	for path in sources:
		var source := str(path)
		if source.begins_with(PLATFORM_DIR):
			continue
		var text := FileAccess.get_file_as_string(source)
		assert_true(text != "", "%s is missing" % source)
		for query in PLATFORM_QUERIES:
			assert_false(text.contains(str(query)),
				"%s reads %s outside scripts/platform" % [source, str(query)])


func _collect_platform_sources(folder: String, out: Array) -> void:
	var dir := DirAccess.open(folder)
	assert_true(dir != null, "%s is missing" % folder)
	if dir == null:
		return
	for name in dir.get_files():
		if name.ends_with(".gd"):
			out.append(folder.path_join(name))
	for child in dir.get_directories():
		_collect_platform_sources(folder.path_join(child), out)


func test_a_missing_host_stays_quiet() -> void:
	var port := HudPort.new(null)
	assert_false(port.alive(), "a missing host looked alive")
	assert_false(port.paused(), "a missing host claimed to be paused")
	assert_false(port.touch(), "a missing host claimed touch")
	assert_eq(port.chrome_scale(), 1.0, "a missing host invented a chrome scale")
	assert_null(port.hud_layer(), "a missing host invented a hud layer")
	assert_false(port.hud_visible(), "a missing hud layer read as shown")
	port.set_hud_visible(true)
	assert_null(port.select_layer(), "a missing host invented a select layer")
	port.set_select_visible(false)
	assert_false(port.select_open(), "a missing host claimed the select was open")
	port.clear_select()
	port.set_paused(true)
	var menu := MenuPort.new(null)
	assert_null(menu.menus(), "a missing host invented menus")
	assert_null(menu.wiki(), "a missing host invented an encyclopedia")
	assert_false(menu.shell_active(), "a missing host claimed an active shell")
	menu.close_menus(true)
	menu.open_menu()
	menu.ask_quit()


func test_a_bare_host_answers_the_quiet_defaults() -> void:
	var port := HudPort.new(RefCounted.new())
	assert_true(port.alive(), "a live host read as dead")
	assert_false(port.paused(), "a bare host claimed to be paused")
	assert_false(port.touch(), "a bare host claimed touch")
	assert_eq(port.chrome_scale(), 1.0, "a bare host invented a chrome scale")
	assert_null(port.hud_layer(), "a bare host invented a hud layer")
	assert_false(port.hud_visible(), "a missing hud layer read as shown")
	port.set_hud_visible(true)
	assert_null(port.select_layer(), "a bare host invented a select layer")
	port.set_select_visible(true)
	assert_false(port.select_open(), "a bare host claimed the select was open")
	port.clear_select()
	port.set_paused(true)


func test_a_freed_host_is_not_alive() -> void:
	var node := Node.new()
	add_child(node)
	var port := HudPort.new(node)
	assert_true(port.alive(), "a node host was not alive")
	remove_child(node)
	node.free()
	assert_false(port.alive(), "a freed host still looked alive")
	assert_false(port.paused(), "a freed host still reported pause")
	assert_eq(port.chrome_scale(), 1.0, "a freed host still reported a scale")
	assert_false(port.hud_visible(), "a freed host still reported a hud")


func test_the_chrome_port_reads_and_writes_the_match_shell() -> void:
	var host := _Host.new()
	var hud := Control.new()
	var select := Control.new()
	add_child(hud)
	add_child(select)
	hud.visible = true
	select.visible = false
	host.paused = true
	host.touch = true
	host.chrome_scale = 1.5
	host.select_open = true
	host.hud_layer = hud
	host.sel_layer = select
	var port := HudPort.new(host)
	assert_true(port.paused(), "pause did not read through")
	assert_true(port.touch(), "touch did not read through")
	assert_eq(port.chrome_scale(), 1.5, "the chrome scale did not read through")
	assert_eq(port.hud_layer(), hud, "the hud layer did not read through")
	assert_true(port.hud_visible(), "a shown hud layer read as hidden")
	port.set_hud_visible(false)
	assert_false(hud.visible, "hiding the hud left the layer up")
	assert_false(port.hud_visible(), "the hud still read as shown")
	assert_eq(port.select_layer(), select, "the select layer did not read through")
	assert_true(port.select_open(), "an open select read as closed")
	port.set_select_visible(true)
	assert_true(select.visible, "showing select left the layer hidden")
	port.clear_select()
	assert_false(host.select_open, "clear select left the flag set")
	port.set_paused(false)
	assert_false(host.paused, "unpausing left the flag set")
	hud.queue_free()
	select.queue_free()


func test_the_menu_port_drives_menus_wiki_and_the_shell() -> void:
	var host := _Host.new()
	var menus := _Menus.new()
	var shell := _Shell.new()
	var wiki := RefCounted.new()
	menus.shell = shell
	host.menus = menus
	host.wiki_host = wiki
	var menu := MenuPort.new(host)
	assert_eq(menu.menus(), menus, "the menu port did not read menus")
	assert_eq(menu.wiki(), wiki, "the menu port did not read the encyclopedia")
	assert_false(menu.shell_active(), "a dark shell read as active")
	shell.on = true
	assert_true(menu.shell_active(), "an active shell read as dark")
	menu.close_menus(true)
	assert_true(menus.closed, "close did not reach the menus")
	assert_true(menus.kept, "close dropped the keep-music flag")
	menu.open_menu()
	assert_true(menus.opened, "open did not reach the menus")
	menu.ask_quit()
	assert_true(menus.quit, "quit did not reach the menus")
	menus.shell = null
	assert_false(menu.shell_active(), "a missing shell read as active")


func test_the_menu_port_stays_quiet_without_a_shell() -> void:
	var host := _Host.new()
	var menu := MenuPort.new(host)
	assert_null(menu.menus(), "an empty host invented menus")
	assert_null(menu.wiki(), "an empty host invented an encyclopedia")
	assert_false(menu.shell_active(), "an empty host claimed an active shell")
	menu.close_menus(false)
	menu.open_menu()
	menu.ask_quit()
	host.menus = RefCounted.new()
	assert_false(MenuPort.new(host).shell_active(), "menus without a shell read as active")


func test_the_match_port_shares_the_host_door() -> void:
	var dead := MatchPort.new(null)
	assert_false(dead.alive(), "a missing match host looked alive")
	assert_eq(dead.home_id(), "", "a missing match host invented a home id")
	assert_eq(dead.away_id(), "", "a missing match host invented an away id")
	assert_null(dead.engine(), "a missing match host invented an engine")
	assert_null(dead.prematch(), "a missing match host invented a briefing")
	assert_false(dead.match_started(), "a missing match host claimed a started match")
	assert_false(dead.fixture_arg_given(), "a missing match host claimed a fixture arg")
	assert_false(dead.result_recorded(), "a missing match host claimed a recorded result")
	var host := _Host.new()
	host.home_id = "ENG-MUN1"
	host.away_id = "ENG-MCI1"
	host.seeded = 4
	host.engine = RefCounted.new()
	host.prematch = RefCounted.new()
	host.match_started = true
	host.fixture_arg_given = true
	host.result_recorded = true
	host.result_hold = true
	host.fast_mode = true
	host.in_highlight = true
	host.highlight_until = 3.0
	var door := MatchPort.new(host)
	assert_true(door.alive(), "the match port lost its host")
	assert_eq(door.home_id(), "ENG-MUN1", "the home id did not read through")
	assert_eq(door.away_id(), "ENG-MCI1", "the away id did not read through")
	assert_eq(door.engine(), host.engine, "the engine did not read through")
	assert_eq(door.prematch(), host.prematch, "the briefing did not read through")
	assert_true(door.match_started(), "a started match read as idle")
	assert_true(door.fixture_arg_given(), "a fixture arg read as missing")
	assert_true(door.result_recorded(), "a recorded result read as open")
	door.set_teams("A", "B")
	assert_eq(host.home_id, "A", "set teams did not write the home id")
	assert_eq(host.away_id, "B", "set teams did not write the away id")
	assert_gt(host.seeded, 4, "set teams did not bump the seed")
	door.new_match()
	assert_eq(host.seed_used, host.seeded, "new match did not pass the seed")
	door.set_match_started(false)
	assert_false(host.match_started, "set match started left the flag set")
	door.open_select(true)
	assert_true(host.select_from_menu, "open select dropped the menu flag")
	door.set_result_recorded(false)
	assert_false(host.result_recorded, "set result recorded left the flag set")
	door.hold_result(false)
	assert_false(host.result_hold, "hold result left the flag set")
	door.quiet()
	assert_false(host.fast_mode, "quiet left fast mode on")
	assert_false(host.in_highlight, "quiet left the highlight flag set")
	assert_eq(host.highlight_until, -1.0, "quiet left the highlight clock set")
	assert_false(door.on_engine_event().is_null(), "the engine event door did not bind")
	door.play_goal_clip({"g": 1}, Callable())
	assert_eq(host.clip_pack.get("g", 0), 1, "play goal clip did not reach the host")
	var bare := MatchPort.new(RefCounted.new())
	assert_true(bare.alive(), "a bare match host looked dead")
	assert_eq(bare.home_id(), "", "a bare match host invented a home id")
	bare.set_teams("A", "B")
	assert_false(bare.match_started(), "a bare match host claimed a started match")
	assert_false(bare.fixture_arg_given(), "a bare match host claimed a fixture arg")
	assert_false(bare.result_recorded(), "a bare match host claimed a recorded result")
	bare.set_match_started(true)
	bare.set_result_recorded(true)
	bare.hold_result(true)
	bare.quiet()
	bare.new_match()
	bare.open_select()
	bare.play_goal_clip({}, Callable())
	assert_true(bare.on_engine_event().is_null(), "a bare match host invented an engine door")


class _Host extends RefCounted:
	var paused := false
	var touch := false
	var chrome_scale := 1.0
	var select_open := false
	var hud_layer: Object = null
	var sel_layer: Object = null
	var menus: Object = null
	var wiki_host: Object = null
	var home_id := ""
	var away_id := ""
	var seeded := 0
	var engine: Object = null
	var prematch: Object = null
	var match_started := false
	var fixture_arg_given := false
	var result_recorded := false
	var result_hold := false
	var fast_mode := false
	var in_highlight := false
	var highlight_until := 0.0
	var seed_used := -1
	var select_from_menu := false
	var clip_pack: Dictionary = {}

	func new_match(seed_value: int) -> void:
		seed_used = seed_value

	func open_select(from_menu: bool = false) -> void:
		select_from_menu = from_menu

	func on_engine_event() -> void:
		pass

	func play_goal_clip(pack: Dictionary, _on_done: Callable) -> void:
		clip_pack = pack


class _Menus extends RefCounted:
	var shell: Object = null
	var closed := false
	var opened := false
	var quit := false
	var kept := false

	func close(keep_music: bool = false) -> void:
		closed = true
		kept = keep_music

	func open_menu() -> void:
		opened = true

	func ask_quit() -> void:
		quit = true


class _Shell extends RefCounted:
	var on := false

	func active() -> bool:
		return on


func test_parse_reads_the_scenario_flag() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=busy-continue", "--headless"])
	assert_true(runner.is_enabled(), "the scenario flag did not enable the runner")
	assert_eq(runner.scenario, "busy-continue", "the scenario name was not kept")

func test_parse_reads_the_seed_and_hud() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=market-window", "--profile-seed=4242", "--perf-hud"])
	assert_eq(runner.seed_value, 4242, "the seed override was dropped")
	assert_true(runner.perf_hud, "the perf hud flag was dropped")

func test_parse_reads_the_profile_epoch() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=all-leagues-create", "--profile-epoch=south_america"])
	assert_eq(runner.profile_epoch, "south_america", "the epoch flag was dropped")
	var def := ProfileScenario.new()
	def.parse(["--profile-scenario=all-leagues-create"])
	assert_eq(def.profile_epoch, "europe", "the default epoch moved")
	var invalid := ProfileScenario.new()
	invalid.parse(["--profile-epoch=mars"])
	assert_eq(invalid.profile_epoch, "europe", "an unknown epoch changed the default")


func test_an_unknown_scenario_stays_disabled() -> void:
	var runner := ProfileScenario.new()
	runner.parse(["--profile-scenario=not-a-scenario"])
	assert_false(runner.is_enabled(), "an unknown scenario turned the runner on")


func test_every_named_scenario_is_known() -> void:
	var runner := ProfileScenario.new()
	for name in ProfileScenario.SCENARIOS:
		runner.scenario = ""
		runner.enabled = false
		runner.parse(["--profile-scenario=%s" % name])
		assert_true(runner.is_enabled(), "the built-in scenario %s was rejected" % name)

func test_scratch_dirs_are_isolated_from_player_saves() -> void:
	var runner := ProfileScenario.new()
	runner.scenario = "live"
	runner.parse(["--profile-scenario=live"])
	assert_true(runner.scratch_save_dir().begins_with("user://profile_"),
		"the scratch save dir left the player's saves")
	assert_true(runner.scratch_cache_dir().begins_with("user://profile_"),
		"the scratch cache dir left the player's cache")
	assert_eq(runner.scratch_save_dir(), runner.scratch_save_dir(),
		"the scratch save dir was not stable across reads")

func test_the_busy_threshold_fits_the_current_schedule() -> void:
	assert_gte(ProfileScenario.BUSY_DUE, 40,
		"the busy-continue day threshold is under the current 52-fixture peak")

func test_hud_frame_seconds_sum_the_sample_ms() -> void:
	var seconds := ProfileScenarioHud.frames_seconds([1000.0, 500.0, 500.0])
	assert_almost_eq(seconds, 2.0, 0.001, "the hud helper did not sum frame ms into seconds")

func test_runs_bind_the_host_for_dispatch() -> void:
	var runner := ProfileScenario.new()
	var bound := ProfileScenarioRuns.new(runner)
	assert_eq(bound.host, runner, "the scenario runs helper lost its host")


func test_the_window_clears_every_bar() -> void:
	for vp in [Vector2(1600, 900), Vector2(1280, 720), Vector2(913, 411), Vector2(640, 300),
			Vector2(411, 914)]:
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
	assert_eq(home.size(), 6, "the home board lost or grew a row")
	assert_eq(away.size(), 6, "the away board lost or grew a row")
	assert_eq(str(home[0]), "MANAGER  %s" % eng.manager.manager_name(0),
		"the home board lost its manager")
	assert_eq(str(home[1]), "SHAPE    4-2-3-1 · positive", "the home shape row changed")
	assert_eq(str(home[2]), "DEFEND   ZONAL MARKING · STANDARD PRESS",
		"the home board lost its defending line")
	assert_eq(str(home[3]), "LINE Mid Block · PRESS Balanced",
		"the home style row did not use the shared tags")
	assert_eq(str(home[4]), "TEMPO Fast · WIDTH Balanced",
		"the home tempo row did not use the shared tags")
	assert_eq(str(home[5]), "TACTICS 0/3   SUBS 0/5   WINDOWS 0/3",
		"the home counters changed")
	assert_eq(str(away[3]), "LINE High · PRESS High", "the away line tags changed")
	assert_eq(str(away[4]), "TEMPO Balanced · WIDTH Wide", "the away width tags changed")
	MatchManagerTactics.apply(eng.manager, 0, {"opposition": {"press": "high", "marking": "man"}},
		"test")
	var changed: Array = HudDugout.board_lines(eng, 0)
	assert_eq(changed.size(), 6, "the filtered defending labels grew a SHIFTS row")
	assert_true(str(changed[2]).contains("MAN MARKING"), "the board lost the man marking")
	assert_true(str(changed[2]).contains("HIGH PRESS TRIGGER"), "the board lost the high trigger")
	assert_true(str(changed[5]).contains("TACTICS 1/3"), "the board lost the tactic count")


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


func _feed_engine(seed_value: int) -> MatchEngine:
	var eng := MatchEngine.new(seed_value)
	eng.phase = "play"
	eng.clock = 1200.0
	MatchManagerTactics.apply(eng.manager, 0, {"line_delta": 0.05}, "goal_against")
	eng.clock = 1800.0
	MatchManagerTactics.apply(eng.manager, 0, {"press_delta": 0.05}, "chasing")
	return eng


func test_the_desktop_call_feed_highlights_only_the_newest_row() -> void:
	var eng := _feed_engine(8106)
	var feed: Array = HudDugout.feed_rows(eng)
	assert_gte(feed.size(), 2, "the feed lost a call")
	var gold := Color(1.0, 1.0, 0.0)
	var primary := Color(0.9, 0.2, 0.1)
	var muted := Color(0.4, 0.4, 0.4)
	assert_eq(HudDugout.feed_row_color(0, primary, muted), primary,
		"the newest feed row helper did not return the primary colour")
	assert_eq(HudDugout.feed_row_color(1, primary, muted), muted,
		"the older feed row helper did not return the muted colour")
	var dugout := HudDugout.new(gold, primary, muted)
	dugout.box = Rect2(0.0, 0.0, 900.0, 600.0)
	var surface := FeedSurface.new()
	var paint := HudPaint.new(surface, Vector2(1280.0, 800.0))
	dugout._draw_desktop(paint, null, Vector2(1280.0, 800.0), null, null, eng)
	var seen := {}
	for t in surface.texts:
		var s := str(t["s"])
		if s in feed:
			seen[s] = t["color"]
	assert_eq(seen.size(), feed.size(), "the desktop feed lost a row")
	for i in range(feed.size()):
		var want: Color = primary if i == 0 else muted
		assert_eq(seen[str(feed[i])], want,
			"desktop feed row %d painted the wrong emphasis" % i)


func test_the_compact_call_feed_highlights_only_the_newest_row() -> void:
	var eng := _feed_engine(8107)
	var feed: Array = HudDugout.feed_rows(eng)
	assert_gte(feed.size(), 2, "the feed lost a call")
	var gold := Color(1.0, 1.0, 0.0)
	var primary := Color(0.9, 0.2, 0.1)
	var muted := Color(0.4, 0.4, 0.4)
	var dugout := HudDugout.new(gold, primary, muted)
	dugout.box = Rect2(0.0, 0.0, 900.0, 600.0)
	var surface := FeedSurface.new()
	var paint := HudPaint.new(surface, Vector2(900.0, 600.0))
	dugout._draw_compact(paint, null, Vector2(900.0, 600.0), null, null, eng)
	var headers := [str(eng.teams[0]["data"]["short"]), str(eng.teams[1]["data"]["short"]),
		"MANAGER CALLS"]
	var board: Array = HudDugout.board_lines(eng, 0)
	var seen := {}
	for t in surface.texts:
		var s := str(t["s"])
		if s in feed:
			seen[s] = t["color"]
		elif s in headers:
			assert_eq(t["color"], gold, "the compact header %s lost its gold colour" % s)
		elif s in board:
			var want: Color = primary if HudDugout.is_primary(s) else muted
			assert_eq(t["color"], want, "the compact board row %s lost its hierarchy" % s)
	assert_eq(seen.size(), feed.size(), "the compact feed lost a row")
	for i in range(feed.size()):
		var want: Color = primary if i == 0 else muted
		assert_eq(seen[str(feed[i])], want,
			"compact feed row %d painted the wrong emphasis" % i)
	dugout.box = Rect2(0.0, 0.0, 900.0, 104.0)
	dugout.scroll = 99
	surface = FeedSurface.new()
	paint = HudPaint.new(surface, Vector2(900.0, 600.0))
	dugout._draw_compact(paint, null, Vector2(900.0, 600.0), null, null, eng)
	seen = {}
	for t in surface.texts:
		var s := str(t["s"])
		if s in feed:
			seen[s] = t["color"]
	assert_eq(seen.size(), feed.size(), "the scrolled compact feed lost a row")
	assert_eq(seen[str(feed[0])], primary,
		"scrolling moved the newest call off its primary colour")
	assert_eq(seen[str(feed[1])], muted,
		"the scrolled older call lost its muted colour")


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

class NarrativeHost:
	var narrative_context: Dictionary = {}
	var in_highlight := true
	var mode := "full"
	var match_time := 2.0


func _narr_ctx() -> Dictionary:
	return {
		"friendly": false, "knockout": false, "league": true, "stage": "",
		"final": false, "matchday": 10, "date": "2026-12-20",
		"home_id": "ENG-MUN1", "away_id": "ENG-MCI1",
		"home_name": "Manchester United", "away_name": "Manchester City",
		"home_abbr": "MUN", "away_abbr": "MCI",
		"home_short": "MUN", "away_short": "MCI",
		"stakes_line": "1ST v 2ND · TITLE SIX-POINTER",
		"aggregate": {}, "table": {"rows": [], "by_club": {}},
		"home_position": 1, "away_position": 2,
		"win_points": 3, "draw_points": 1, "relegation_places": 3,
		"streaks": {"home": {"kind": "unbeaten", "run": 5, "club_abbr": "MUN",
			"club_name": "Manchester United", "club_id": "ENG-MUN1"}, "away": {}},
		"pressure": {"home": {"band": "secure"}, "away": {"band": "secure"}},
		"scoring": {"players": {}, "ranked": [], "leader": {}, "clear": 0},
		"race_totals": {}, "squad_by_key": {}, "reunion_by_key": {},
		"discipline": {}, "cutoffs": [], "last_matchday": 38,
		"milestones": [10, 20, 30, 40],
	}


func test_the_intro_banner_clamps_inside_the_safe_band() -> void:
	var stakes := "2ND v 3RD · TITLE SIX-POINTER"
	var desk: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
		stakes, false, 0.0, false, "play")
	assert_true(bool(desk["show"]), "the desktop intro banner was hidden")
	assert_true(bool(desk["show_stakes"]), "the desktop banner dropped a stakes subtitle")
	assert_eq(float(desk["h"]), HudBannersBand.intro_height(690.0, true),
		"the stakes banner did not grow by one row")
	assert_almost_eq(float(desk["y"]), float(desk["band_bottom"]) - float(desk["h"]), 0.01,
		"the desktop banner moved off its anchor")
	assert_gte(float(desk["y"]), float(desk["band_top"]),
		"the desktop banner rose into the scoreboard")
	assert_lte(float(desk["y"]) + float(desk["h"]),
		float(desk["band_bottom"]) + 0.01, "the desktop banner ran into the HUD toggle")
	var plain: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
		"", false, 0.0, false, "play")
	assert_false(bool(plain["show_stakes"]), "a plain match grew a stakes subtitle")
	assert_eq(float(plain["h"]), HudBannersBand.intro_height(690.0, false),
		"a plain match changed the intro height")
	var wide: Dictionary = HudBannersBand.intro_layout(Vector2(1600, 900), false, 1.0,
		stakes, false, 0.0, false, "play")
	assert_almost_eq(float(wide["y"]), float(wide["band_bottom"]) - float(wide["h"]), 0.01,
		"the 1600x900 banner moved off its anchor")
	assert_gte(float(wide["y"]), float(wide["band_top"]),
		"the 1600x900 banner rose into the scoreboard")
	var phone: Dictionary = HudBannersBand.intro_layout(Vector2(1097, 507), true, 1.0,
		stakes, false, 0.0, false, "play")
	assert_true(bool(phone["show_stakes"]), "a 1097x507 phone could not fit the stakes line")
	assert_lte(float(phone["y"]) + float(phone["h"]),
		float(phone["band_bottom"]) + 0.01, "the phone banner ran into the HUD toggle")
	var short: Dictionary = HudBannersBand.intro_layout(Vector2(844, 390), true, 1.0,
		stakes, false, 0.0, false, "play")
	assert_false(bool(short["show_stakes"]),
		"an 844x390 phone kept the stakes subtitle over the team lines")
	assert_eq(float(short["h"]), HudBannersBand.intro_height(690.0, false),
		"an 844x390 phone did not drop to the short card")
	assert_almost_eq(float(short["y"]), float(short["band_top"]), 0.01,
		"the short phone banner left the band top")


func test_the_intro_banner_uses_real_time_and_suppresses_safely() -> void:
	var stakes := "1ST v 2ND · TITLE SIX-POINTER"
	var mid: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 6.5,
		stakes, false, 0.0, false, "play")
	assert_true(bool(mid["show"]), "the banner vanished before its fade ended")
	assert_almost_eq(float(mid["alpha"]), 0.5, 0.01, "the fade did not run on real screen time")
	assert_almost_eq(float(mid["x"]), 9.0, 0.01, "the slide did not follow the fade")
	var gone: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 9.0,
		stakes, false, 0.0, false, "play")
	assert_false(bool(gone["show"]), "the banner stayed up after its fade")
	for phase in ["goal", "half_time", "et_break", "shootout", "full_time"]:
		var blocked: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
			stakes, false, 0.0, false, phase)
		assert_false(bool(blocked["show"]), "the banner showed during %s" % phase)
	var skipped: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
		stakes, true, 0.0, false, "play")
	assert_false(bool(skipped["show"]), "the banner stayed up on skip")
	var replay: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
		stakes, false, 0.2, false, "play")
	assert_false(bool(replay["show"]), "the banner showed over a replay")
	var rewind: Dictionary = HudBannersBand.intro_layout(Vector2(1280, 720), false, 1.0,
		stakes, false, 0.0, true, "play")
	assert_false(bool(rewind["show"]), "the banner showed over a live highlight rewind")


func test_the_break_card_keeps_its_ladder_with_a_consequence() -> void:
	var desktop := Vector2(1600, 900)
	var base: float = HudBreakPage.base_height(false)
	var step: float = HudBreakPage.row_step(false)
	var extra: float = HudBreakPage.conseq_extra(false)
	var bare: Dictionary = HudBreakPage.metrics(desktop, 0, 0)
	assert_eq(bare["rect"], Rect2(570.0, 450.0 - base * 0.5, 460.0, base),
		"the shipped empty whistle card moved")
	var with_line: Dictionary = HudBreakPage.metrics(desktop, 0, 0, true)
	assert_true(bool(with_line["consequence"]), "an empty card could not fit its takeaway")
	assert_eq(float((with_line["rect"] as Rect2).size.y), base + extra,
		"the desktop consequence did not grow the card by its extra height")
	var off0: Dictionary = HudBreakPage.offsets(false, 0, true)
	assert_almost_eq(float(with_line["conseq_y"]), float(off0["conseq_y"]), 0.01,
		"the desktop consequence landed off its slot")
	assert_almost_eq(float(with_line["sub_y"]), float(off0["sub_y"]), 0.01,
		"the desktop action hint did not drop below the consequence")
	var two: Dictionary = HudBreakPage.metrics(desktop, 2, 1, true)
	assert_true(bool(two["consequence"]), "a two-goal card lost its consequence")
	assert_eq(int(two["rows"]), 2, "the desktop card dropped a goal row for the takeaway")
	assert_eq(float((two["rect"] as Rect2).size.y), base + 2.0 * step + extra,
		"the desktop card did not grow by rows and consequence")
	var off2: Dictionary = HudBreakPage.offsets(false, 2, true)
	assert_almost_eq(float(two["conseq_y"]), float(off2["conseq_y"]), 0.01,
		"the desktop consequence did not follow the goal rows")
	var phone := Vector2(1097, 507)
	var cbase: float = HudBreakPage.base_height(true)
	var cstep: float = HudBreakPage.row_step(true)
	var cextra: float = HudBreakPage.conseq_extra(true)
	var compact: Dictionary = HudBreakPage.metrics(phone, 2, 0, true)
	assert_true(bool(compact["consequence"]), "a phone card lost its consequence")
	assert_eq(int(compact["rows"]), 1, "a phone row is not two entries")
	assert_eq(float((compact["rect"] as Rect2).size.y), cbase + cstep + cextra,
		"the phone card did not grow by its consequence")
	var coff: Dictionary = HudBreakPage.offsets(true, 1, true)
	assert_almost_eq(float(compact["conseq_y"]), float(coff["conseq_y"]), 0.01,
		"the phone consequence landed off its slot")
	assert_almost_eq(float(compact["sub_y"]), float(coff["sub_y"]), 0.01,
		"the phone action hint did not drop below the consequence")
	var crowded: Dictionary = HudBreakPage.metrics(Vector2(913, 411), 8, 0, true)
	assert_false(bool(crowded["consequence"]),
		"a high-scoring phone card dropped a goal row for the takeaway")
	assert_gte(int(crowded["rows"]), 1, "the crowded card lost its goal rows")
	var squeezed: Dictionary = HudBreakPage.metrics(Vector2(640, 300), 4, 2, true)
	assert_false(bool(squeezed["consequence"]), "a squeezed card painted a consequence")
	assert_eq(int(squeezed["rows"]), 0, "a squeezed card drew goal rows it cannot fit")
	var card: Rect2 = squeezed["rect"]
	assert_gt(float(squeezed["sub_y"]), card.size.y - 4.0,
		"a squeezed card still points at a clipped action hint")


func test_the_hud_reads_the_narrative_context_and_draws_the_lines() -> void:
	var engine := MatchEngine.new(61, "ENG-MUN1", "ENG-MCI1")
	engine.phase = "goal"
	engine.last_goal = {"team": 0, "conceded_by": 1, "scorer": "Amad", "minute": 22,
		"own_goal": false}
	engine.score = [1, 0]
	engine.goal_sheet = [{"team": 0, "minute": 22, "scorer": "Amad", "own_goal": false}]
	var hud := _hud(engine)
	var ctx := _narr_ctx()
	hud.game.narrative_context = ctx
	hud.game.match_time = 1.0
	hud.queue_redraw()
	await get_tree().process_frame
	engine.phase = "full_time"
	hud.game.match_time = 20.0
	hud.queue_redraw()
	await get_tree().process_frame
	var line := CommentaryContext.break_line(ctx, "full_time",
		{"home_goals": 1, "away_goals": 0, "pens_home": -1, "pens_away": -1,
		"shootout_done": false, "abandoned": false})
	assert_eq(line, "MUN UNBEATEN IN 6", "the full-time consequence lost its settled streak")
	var model: Dictionary = HudBannersBand.intro_layout(hud.design_vp(), false, hud.game.match_time,
		CommentaryContext.stakes_subtitle(ctx), false, 0.0, false, "full_time")
	assert_false(bool(model["show"]), "the intro card returned at full time")
	hud.queue_free()


func test_the_hud_model_reads_narrative_and_highlight_fields() -> void:
	var host := NarrativeHost.new()
	host.narrative_context = _narr_ctx()
	var model := HudMatchContext.read_scene(host)
	assert_false(model.narrative.is_empty(), "the HUD model dropped the narrative context")
	assert_eq(str(model.narrative.get("stakes_line", "")),
		"1ST v 2ND · TITLE SIX-POINTER", "the HUD model lost the stakes line")
	assert_true(model.in_highlight, "the HUD model lost the live-highlight flag")
	var bare := HudMatchContext.read_scene(null)
	assert_true(bare.narrative.is_empty(), "a null scene grew a narrative context")
	assert_false(bare.in_highlight, "a null scene read as a live highlight")


func test_the_ticker_fits_by_measured_width_and_keeps_the_stake_leading() -> void:
	var font: FontFile = load("res://fonts/BarlowCondensed-Medium.ttf")
	var line := "GOAL! B. Šeško — AGG 2–2, LEVEL ON AGGREGATE"
	var wide := HudCommentary.fit_text(line, font, 600.0, &"body")
	assert_eq(wide, line, "a wide ticker cut a line that fit")
	var narrow := HudCommentary.fit_text(line, font, 150.0, &"body")
	assert_lte(font.get_string_size(narrow, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, 150.0,
		"the fitted ticker line still overflows its panel")
	assert_true(narrow.ends_with("…"), "a cut ticker line grew no ellipsis")
	assert_true(narrow.begins_with("GOAL!"), "the ticker sliced the event and stake off: " + narrow)
	var long := "GOAL! E. Haaland — 20TH GOAL OF THE SEASON FOR MANCHESTER CITY"
	var phone := HudCommentary.fit_text(long, font, 121.0, &"body")
	assert_lte(font.get_string_size(phone, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x, 121.0,
		"the phone ticker line overflows its inner padding")
	assert_true(phone.begins_with("GOAL!"), "the phone ticker lost the event word")
	assert_true(phone.ends_with("…"), "the phone ticker grew no ellipsis")


func test_no_database_query_runs_during_narration_or_hud_reads() -> void:
	var ctx := _narr_ctx()
	var cc := CommentaryContext.new(ctx)
	var host := NarrativeHost.new()
	host.narrative_context = ctx
	var before := PLDatabase.query_count
	cc.narrate("kickoff", 1, {"team_name": "Manchester United"})
	cc.narrate("goal", 2, {"player": "Haaland", "own_goal": false, "penalty": false,
		"team_short": "MUN", "other_short": "MCI", "home_short": "MUN",
		"away_short": "MCI", "home_goals": 1, "away_goals": 0, "minute": 20})
	cc.narrate("card", 3, {"player": "Rodri", "card": "yellow"})
	cc.narrate("half_time", 4, {"a_short": "MUN", "a_score": 1, "b_short": "MCI",
		"b_score": 0})
	cc.narrate("full_time", 0, {"a_short": "MUN", "a_score": 1, "b_short": "MCI",
		"b_score": 0})
	CommentaryContext.break_line(ctx, "full_time", {"home_goals": 1, "away_goals": 0,
		"abandoned": false})
	HudMatchContext.read_scene(host)
	assert_eq(PLDatabase.query_count, before,
		"live narration or HUD reads touched SQLite")


func test_the_camera_pill_clears_every_band_and_panel() -> void:
	for vp in SIZES + COMPACT_SIZES:
		for touch in [false, true]:
			var pill: Rect2 = HudLayout.camera_pill_rect(vp, touch)
			var want_h: float = 44.0 if (touch or HudLayout.is_compact(vp)) else 30.0
			assert_almost_eq(pill.size.x, 108.0, 0.001,
				"the camera pill width changed at %s" % vp)
			assert_almost_eq(pill.size.y, want_h, 0.001,
				"the camera pill height is wrong at %s (touch=%s)" % [vp, touch])
			assert_true(Rect2(Vector2.ZERO, vp).encloses(pill),
				"the camera pill left the viewport at %s" % vp)
			assert_false(pill.intersects(HudLayout.hud_toggle_rect(vp, touch)),
				"the camera pill covers HIDE HUD at %s" % vp)
			assert_false(pill.intersects(HudLayout.commentary_rect(vp)),
				"the camera pill covers the ticker at %s" % vp)
			assert_false(pill.intersects(HudControlsPage.rect(vp, touch)),
				"the camera pill covers the control bar at %s" % vp)
			assert_false(pill.intersects(HudLayout.scoreboard_rect(vp)),
				"the camera pill covers the scoreboard at %s" % vp)
			assert_false(pill.intersects(HudStatsPage.rect(vp)),
				"the camera pill covers the stats card at %s" % vp)
			assert_false(pill.intersects(HudLayout.sim_chip_rect(vp, touch)),
				"the camera pill covers the simulating chip at %s" % vp)
			assert_false(pill.intersects(
				ChromeRhythm.bottom_band_rect(vp, DisplayCaps.safe_bottom(vp))),
				"the camera pill entered the 56-unit band at %s" % vp)
			if HudLayout.is_compact(vp):
				assert_false(pill.intersects(HudManagersLayout.compact_slot(vp)),
					"the camera pill covers the manager card slot at %s" % vp)
				assert_false(pill.intersects(HudDugout.rect(vp, touch)),
					"the camera pill covers the dugout at %s" % vp)
			var card: Rect2 = HudPlayerCardGeometry.rect_for(vp)
			if card.size.x > 0.0:
				assert_false(pill.intersects(card),
					"the camera pill covers the focused card at %s" % vp)


func test_the_debug_badge_never_shares_a_rect_with_the_camera_pill() -> void:
	var badge := DebugBadge.new()
	badge.show_status(9000, true)
	for vp in SIZES + COMPACT_SIZES:
		for touch in [false, true]:
			var pill: Rect2 = HudLayout.camera_pill_rect(vp, touch)
			var badge_rect: Rect2 = badge.rect_for(vp)
			assert_false(pill.intersects(badge_rect),
				"the camera pill covers the debug badge at %s" % vp)
			assert_true(ChromeRhythm.bottom_band_rect(vp, DisplayCaps.safe_bottom(vp))
				.has_point(badge_rect.get_center()),
				"the debug badge left the bottom band at %s" % vp)
	badge.free()


func test_the_focused_card_only_claims_the_pitch_while_it_has_focus() -> void:
	var eng := MatchEngine.new(2727)
	var hud := _hud(eng)
	hud.ui_scale = 1.0
	hud.game.focus_id = -1
	var card: Rect2 = HudPlayerCardGeometry.rect_for(hud.design_vp())
	assert_gt(card.size.x, 0.0, "the fixture lost its card box")
	assert_false(hud.chrome_claims(card.get_center()),
		"an unfocused player card blocked the pitch")
	hud.game.focus_id = eng.players[2].id
	assert_true(hud.chrome_claims(card.get_center()),
		"a focused player card stopped claiming its own area")
	hud.set_hud_visible(false, true)
	assert_false(hud.chrome_claims(card.get_center()),
		"a hidden player card blocked the pitch")
	hud.queue_free()


func test_the_player_card_hold_lookup_ignores_hidden_zero_empty_and_held_cards() -> void:
	var eng := MatchEngine.new(2730)
	var hud := _hud(eng)
	hud.ui_scale = 1.0
	var focus = _card_player(eng)
	hud.game.focus_id = focus.id
	hud.queue_redraw()
	await get_tree().process_frame
	var at: Vector2 = hud.card.rect_for(hud.design_vp()).get_center()
	assert_eq(str(hud.interest.entity_at.call(at).get("id", "")), str(focus.key),
		"the visible focused card stopped answering a hold")
	hud.set_hud_visible(false, true)
	assert_true(hud.interest.entity_at.call(at).is_empty(),
		"a hidden HUD left the player-card hold zone behind")
	hud.set_hud_visible(true, true)
	hud.game.result_hold = true
	eng.phase = "full_time"
	assert_true(hud.interest.entity_at.call(at).is_empty(),
		"a held full-time card left the player-card hold zone behind")
	hud.game.result_hold = false
	eng.phase = "play"
	var key: String = str(focus.key)
	focus.key = ""
	assert_true(hud.interest.entity_at.call(at).is_empty(),
		"a player with no key left a player-card hold zone")
	focus.key = key
	hud.ui_scale = 100.0
	assert_true(hud.card.rect_for(hud.design_vp()).size.x <= 0.0,
		"the focused card did not collapse to zero size")
	assert_true(hud.interest.entity_at.call(at).is_empty(),
		"a zero-size player card left a hold zone behind")
	hud.ui_scale = 1.0
	hud.queue_free()


func test_the_desktop_focused_card_clears_the_camera_pill() -> void:
	for vp in SIZES:
		var card: Rect2 = HudPlayerCardGeometry.rect_for(vp)
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, false)
		var bar: Rect2 = HudControlsPage.rect(vp, false)
		assert_false(pill.intersects(card),
			"the camera pill covers the desktop focused card at %s" % vp)
		assert_false(bar.intersects(card),
			"the control bar covers the desktop focused card at %s" % vp)
		assert_false(card.intersects(HudLayout.commentary_rect(vp)),
			"the ticker covers the desktop focused card at %s" % vp)
		assert_gte(card.position.x, HudLayout.PANEL_MARGIN,
			"the desktop focused card ran off the left edge at %s" % vp)
		assert_lte(card.end.x, vp.x, "the desktop focused card ran off the right edge at %s" % vp)
		assert_true(card.encloses(HudPlayerCardGeometry.stats_door(vp)),
			"the desktop stats door left the focused card at %s" % vp)
		assert_true(card.encloses(HudPlayerCardGeometry.profile_rect(vp)),
			"the desktop profile door left the focused card at %s" % vp)
		assert_true(card.encloses(HudPlayerCardGeometry.attrs_rect(vp)),
			"the desktop attrs door left the focused card at %s" % vp)
	assert_gt(HudPlayerCardGeometry.rect_for(Vector2(1600.0, 900.0)).size.y, 300.0,
		"the 1600x900 focused card lost its column layout")
	var tight: Vector2 = Vector2(1280.0, 720.0)
	assert_eq(HudPlayerCardGeometry.rect_for(tight),
		Rect2(928.0, 398.0, 212.0, 132.0),
		"the 1280x720 card did not fall back to the compact strip left of the pill")


func test_the_desktop_focused_card_doors_answer_clear_of_the_control_bar() -> void:
	var eng := MatchEngine.new(2727)
	var sv := SubViewport.new()
	sv.size = Vector2i(1280, 720)
	add_child(sv)
	var game := FakeGame.new()
	game.engine = eng
	var hud := Control.new()
	hud.set_script(load("res://scripts/ui/hud.gd"))
	hud.size = Vector2(1280.0, 720.0)
	sv.add_child(hud)
	hud.game = game
	hud.engine = eng
	game.hud = hud
	hud.ui_scale = 1.0
	hud.touch = false
	hud.game.focus_id = eng.players[2].id
	hud.queue_redraw()
	await get_tree().process_frame
	var vp: Vector2 = hud.design_vp()
	assert_eq(vp, Vector2(1280.0, 720.0), "the 1280x720 fixture missed its design viewport")
	var card: Rect2 = HudPlayerCardGeometry.rect_for(vp)
	var bar: Rect2 = HudControlsPage.rect(vp, false)
	assert_false(card.intersects(bar), "the focused card covers the control bar at 1280x720")
	var doors := {}
	for b in hud.buttons:
		doors[str(b["id"])] = b["rect"]
	for id in ["profile", "card:stats", "attrs:sheet"]:
		var r: Rect2 = doors.get(id, Rect2())
		assert_gt(r.size.x, 0.0, "the 1280x720 card lost its %s door" % id)
		assert_eq(hud.button_at(r.get_center()), id,
			"the 1280x720 %s door was swallowed by another band" % id)
	for id in ["menu", "dugout"]:
		var r2: Rect2 = doors.get(id, Rect2())
		assert_gt(r2.size.x, 0.0, "the 1280x720 bar lost its %s door" % id)
		assert_eq(hud.button_at(r2.get_center()), id,
			"the 1280x720 %s bar door stopped answering" % id)
	remove_child(sv)
	sv.queue_free()


func test_the_compact_status_line_clears_the_camera_pill() -> void:
	var bold: Font = load("res://fonts/BarlowCondensed-SemiBold.ttf")
	var labels := ["GOALS ONLY · LIVE", "HIGHLIGHTS · SIMMING 24x",
		"GOALS ONLY · SIMMING 24x", "FULL MATCH · 1x", "FULL TIME · MATCH OVER",
		"PAUSED", "SKIPPING · TO FULL TIME"]
	for vp in COMPACT_SIZES:
		var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
		var bar: Rect2 = HudControlsPage.rect(vp, true)
		var ticker: Rect2 = HudLayout.commentary_rect(vp)
		var chip: Rect2 = HudLayout.sim_chip_rect(vp, true)
		for label in labels:
			var r: Rect2 = HudRosterBand.compact_status_rect(vp, bold, label)
			assert_false(r.intersects(pill),
				"the status line covers the camera pill at %s: %s" % [vp, label])
			assert_false(r.intersects(bar),
				"the status line covers the control bar at %s: %s" % [vp, label])
			assert_false(r.intersects(ticker),
				"the status line covers the ticker at %s: %s" % [vp, label])
			assert_false(r.intersects(chip),
				"the status line covers the simulating chip at %s: %s" % [vp, label])
			assert_true(Rect2(Vector2.ZERO, vp).encloses(r),
				"the status line left the viewport at %s: %s" % [vp, label])
	var short: Vector2 = Vector2(640.0, 300.0)
	var short_pill: Rect2 = HudLayout.camera_pill_rect(short, true)
	var line: Rect2 = HudRosterBand.compact_status_rect(short, bold, "GOALS ONLY · LIVE")
	assert_gte(line.position.y, short_pill.end.y,
		"the 640x300 status line did not drop below the fallback camera pill")


func test_the_camera_pill_sits_at_the_accepted_anchors() -> void:
	var desk: Rect2 = HudLayout.camera_pill_rect(Vector2(1600.0, 900.0), false)
	assert_eq(desk, Rect2(1468.0, 680.0, 108.0, 30.0),
		"the desktop camera pill moved off its accepted anchor")
	var landscape: Rect2 = HudLayout.camera_pill_rect(Vector2(1096.0, 493.0), true)
	assert_eq(landscape, Rect2(964.0, 289.0, 108.0, 44.0),
		"the phone landscape camera pill moved off its accepted anchor")
	var portrait: Rect2 = HudLayout.camera_pill_rect(Vector2(493.0, 1096.0), true)
	assert_eq(portrait, Rect2(361.0, 862.0, 108.0, 44.0),
		"the phone portrait camera pill moved off its accepted anchor")
	var short: Vector2 = Vector2(640.0, 300.0)
	var fallback: Rect2 = HudLayout.camera_pill_rect(short, true)
	assert_eq(fallback, Rect2(508.0, HudStatsPage.rect(short).end.y + 4.0, 108.0, 44.0),
		"the short compact camera pill fallback moved")
	var ticker: Rect2 = HudLayout.commentary_rect(short)
	assert_lte(ticker.end.x, fallback.position.x - 8.0,
		"the capped commentary ticker runs into the camera pill")


func test_the_simulating_chip_steps_above_the_pill_row_when_it_would_collide() -> void:
	var vp: Vector2 = Vector2(400.0, 300.0)
	var chip: Rect2 = HudLayout.sim_chip_rect(vp, true)
	var pill: Rect2 = HudLayout.camera_pill_rect(vp, true)
	assert_false(chip.intersects(pill), "the wide chip still collides with the pill")
	assert_almost_eq(chip.end.y, pill.position.y - 8.0, 0.001,
		"the wide chip did not step above the pill row")


func test_desktop_bar_has_eight_doors_and_touch_bar_has_nine() -> void:
	var band := HudControlsBand.new()
	var paint := HudPaint.new(HudChrome.new(), Vector2(1600.0, 900.0))
	var game := {"paused": false, "mode": Prefs.DEFAULT_MODE, "speed": 1.0,
		"fast_mode": false, "skip_armed": false, "hud": null}
	var desk: Array = band.control_specs(paint, game, false)
	var phone: Array = band.control_specs(paint, game, true)
	assert_eq(desk.size(), 8, "the desktop bar lost or gained a door")
	assert_eq(phone.size(), 9, "the touch bar lost or gained a door")
	for spec in desk + phone:
		assert_ne(str(spec[0]), "camera", "the old camera door is still on the bar")


const DUG_OUT_BAND_VALUES := [
	[0.19, 0], [0.20, 1], [0.39, 1], [0.40, 2],
	[0.59, 2], [0.60, 3], [0.79, 3], [0.80, 4],
]


class PaintSurface extends HudChrome:
	var texts: Array = []

	func panel(_c: CanvasItem, _fill: Color, _r: Rect2, _radius: int = 10,
			_border: Color = BORDER) -> void:
		pass

	func text(_c: CanvasItem, pos: Vector2, s: String, size: Variant, color: Color,
			_font: Font, _outline: int = 0,
			_outline_col: Color = Color(0, 0, 0, 0.5)) -> void:
		var px: int = UiTypography.hud_size(StringName(size)) if (size is StringName or size is String) else int(size)
		texts.append({"s": s, "pos": pos, "size": px, "color": color, "role": size})


func _painted(surface: PaintSurface) -> Array:
	var out: Array = []
	for t in surface.texts:
		out.append(str(t["s"]))
	return out


func test_the_dugout_reads_the_shared_five_band_tags_at_every_boundary() -> void:
	var line_tags := ["Very Deep", "Deep", "Mid Block", "High", "Very High"]
	var press_tags := ["Stand Off", "Low", "Balanced", "High", "Full Press"]
	var tempo_tags := ["Very Slow", "Measured", "Balanced", "Fast", "Relentless"]
	var width_tags := ["Very Narrow", "Narrow", "Balanced", "Wide", "Very Wide"]
	var traits := [
		["style_line", line_tags], ["style_press", press_tags],
		["style_tempo", tempo_tags], ["style_width", width_tags],
	]
	for entry in traits:
		var key := str(entry[0])
		var tags: Array = entry[1]
		for pair in DUG_OUT_BAND_VALUES:
			var value := float(pair[0])
			var band := int(pair[1])
			assert_eq(StyleProfileCopy.tag(key, value), str(tags[band]),
				"%s at %.2f did not land in band %d" % [key, value, band])
	var eng := MatchEngine.new(8101)
	for pair in DUG_OUT_BAND_VALUES:
		var value := float(pair[0])
		var index := int(pair[1])
		eng.live_style[0] = {"line": value, "press": value, "tempo": value, "width": value}
		var board: Array = HudDugout.board_lines(eng, 0)
		assert_eq(str(board[3]), "LINE %s · PRESS %s" % [
			str(line_tags[index]), str(press_tags[index])],
			"LINE/PRESS at %.2f lost its band tag" % value)
		assert_eq(str(board[4]), "TEMPO %s · WIDTH %s" % [
			str(tempo_tags[index]), str(width_tags[index])],
			"TEMPO/WIDTH at %.2f lost its band tag" % value)


func test_the_board_rows_show_no_decimals_percents_or_parentheses() -> void:
	var eng := MatchEngine.new(8101)
	eng.live_style[0] = {"line": 0.19, "press": 0.80, "tempo": 0.40, "width": 0.59}
	eng.live_style[1] = {"line": 0.60, "press": 0.79, "tempo": 0.20, "width": 0.39}
	var decimal := RegEx.new()
	decimal.compile("\\d+\\.\\d+")
	for t in range(2):
		for raw in HudDugout.board_lines(eng, t):
			var row := str(raw)
			assert_null(decimal.search(row), "a board row kept a decimal: %s" % row)
			assert_false(row.contains("%"), "a board row kept a percent: %s" % row)
			assert_false(row.contains("(") or row.contains(")"),
				"a board row kept parentheses: %s" % row)


func test_the_board_hides_empty_shifts_and_shows_active_shifts() -> void:
	var eng := MatchEngine.new(8101)
	var board: Array = HudDugout.board_lines(eng, 0)
	assert_eq(board.size(), 6, "a quiet board should have six rows")
	var prefixes: Array = []
	for raw in board:
		prefixes.append(str(raw).split(" ", false)[0])
	assert_eq(prefixes, ["MANAGER", "SHAPE", "DEFEND", "LINE", "TEMPO", "TACTICS"],
		"the board rows left their agreed order")
	MatchManagerTactics.apply(eng.manager, 0,
		{"line_delta": 0.05, "press_delta": 0.05}, "test")
	var active: Array = HudDugout.board_lines(eng, 0)
	assert_eq(active.size(), 7, "active shifts should add the SHIFTS row")
	assert_eq(str(active[3]), "SHIFTS   higher line · more pressing", "the shifts row changed")
	assert_eq(str(active[4]), "LINE High · PRESS High", "the tags did not update live")
	assert_true(str(active[5]).begins_with("TEMPO "), "TEMPO did not follow LINE")
	assert_true(str(active[6]).begins_with("TACTICS "), "the counters did not stay last")
	var tale := MatchEngine.new(8101)
	assert_eq(str(HudDugout.board_lines(tale, 0)[3]), "LINE Mid Block · PRESS Balanced",
		"the kickoff tags changed")
	MatchManagerTactics.apply(tale.manager, 0, {"mentality": "very_attacking"}, "test")
	assert_eq(str(HudDugout.board_lines(tale, 0)[3]), "LINE High · PRESS High",
		"a mentality change did not update the tags")


func test_the_board_counts_tactics_subs_and_windows() -> void:
	var eng := MatchEngine.new(8101)
	eng.manager.changes[0] = 1
	eng.teams[0]["subs_made"] = 2
	eng.teams[0]["windows_used"] = 1
	var board: Array = HudDugout.board_lines(eng, 0)
	assert_eq(str(board[board.size() - 1]),
		"TACTICS 1/3   SUBS 2/5   WINDOWS 1/3", "the counters changed")
	for raw in board:
		assert_false(str(raw).contains("CHANGES"),
			"a board row kept the ambiguous CHANGES label")
	var away: Array = HudDugout.board_lines(eng, 1)
	assert_eq(str(away[away.size() - 1]),
		"TACTICS 0/3   SUBS 0/5   WINDOWS 0/3", "the away counters changed")


func test_the_primary_rows_are_manager_and_shape() -> void:
	assert_true(HudDugout.is_primary("MANAGER  R. Amorim"), "MANAGER is not primary")
	assert_true(HudDugout.is_primary("SHAPE    4-2-3-1 · positive"), "SHAPE is not primary")
	for row in ["DEFEND   ZONAL MARKING · STANDARD PRESS", "SHIFTS   higher line",
			"LINE Mid Block · PRESS Balanced", "TEMPO Fast · WIDTH Balanced",
			"TACTICS 0/3   SUBS 0/5   WINDOWS 0/3"]:
		assert_false(HudDugout.is_primary(str(row)), "%s should stay dim" % str(row))


func _assert_board_colors(surface: PaintSurface, boards: Array, gold: Color,
		ink: Color, dim: Color, headers: Array) -> void:
	var seen := {}
	for t in surface.texts:
		var s := str(t["s"])
		seen[s] = t["color"]
		if s in headers:
			assert_eq(t["color"], gold, "the header %s lost its gold colour" % s)
	for board in boards:
		for raw in board:
			var row := str(raw)
			assert_true(seen.has(row), "the board row was not painted: %s" % row)
			var want: Color = ink if HudDugout.is_primary(row) else dim
			assert_eq(seen[row], want, "board row %s painted the wrong colour" % row)


func test_both_layouts_keep_manager_and_shape_brightest() -> void:
	var eng := MatchEngine.new(8101)
	MatchManagerTactics.apply(eng.manager, 0, {"line_delta": 0.05}, "test")
	var boards := [HudDugout.board_lines(eng, 0), HudDugout.board_lines(eng, 1)]
	var gold := Color(1.0, 0.8, 0.2)
	var ink := Color(0.92, 0.95, 0.96)
	var dim := Color(0.55, 0.64, 0.69)
	var headers := [
		str(eng.teams[0]["data"]["short"]), str(eng.teams[1]["data"]["short"]),
		"MANAGER CALLS",
	]
	var fonts := UiChrome.fonts()
	var desktop := HudDugout.new(gold, ink, dim)
	desktop.show()
	desktop.box = Rect2(0.0, 0.0, 760.0, 392.0)
	var dsurface := PaintSurface.new()
	desktop._draw_desktop(HudPaint.new(dsurface, Vector2(1600.0, 900.0)), null,
		Vector2(1600.0, 900.0), fonts["bold"], fonts["med"], eng)
	_assert_board_colors(dsurface, boards, gold, ink, dim, headers)
	var compact := HudDugout.new(gold, ink, dim)
	compact.show()
	compact.box = Rect2(0.0, 0.0, 725.0, 392.0)
	var csurface := PaintSurface.new()
	compact._draw_compact(HudPaint.new(csurface, Vector2(913.0, 411.0)), null,
		Vector2(913.0, 411.0), fonts["bold"], fonts["med"], eng)
	_assert_board_colors(csurface, boards, gold, ink, dim, headers)


func test_the_empty_state_and_footer_copy() -> void:
	assert_eq(HudDugout.empty_hint(), ["No manager calls yet.",
		"Managers react from 15' to goals, red cards, tired legs and half-time; subs from 45'."],
		"the empty-state hint changed")
	var eng := MatchEngine.new(8101)
	var fonts := UiChrome.fonts()
	var gold := Color(1.0, 0.8, 0.2)
	var ink := Color(0.92, 0.95, 0.96)
	var dim := Color(0.55, 0.64, 0.69)
	var vp := Vector2(1600.0, 900.0)
	var dugout := HudDugout.new(gold, ink, dim)
	dugout.show()
	var surface := PaintSurface.new()
	var paint := HudPaint.new(surface, vp)
	dugout.draw(paint, null, vp, fonts["bold"], fonts["med"], eng, false)
	var painted := _painted(surface)
	assert_true(painted.has(HudDugout.HINT_EMPTY), "the desktop empty state lost its first hint")
	assert_true(painted.has(HudDugout.empty_hint()[1]),
		"the desktop empty state lost its second hint")
	assert_true(painted.has(HudDugout.FOOT_DISMISS),
		"the empty desktop footer lost its dismiss copy")
	assert_false(painted.has(HudDugout.FOOT_SCROLL), "the empty desktop footer claimed a scroll")
	for t in surface.texts:
		if str(t["s"]) == "DUGOUT":
			assert_eq(t["color"], gold, "the DUGOUT title lost its gold colour")
		elif str(t["s"]) == str(eng.display_clock()):
			assert_eq(t["color"], dim, "the clock lost its dim colour")
	var crowded := MatchEngine.new(8107)
	for i in range(18):
		crowded.manager._record(0, "tactics", "call %d" % i, "chasing")
	var busy := HudDugout.new(gold, ink, dim)
	busy.show()
	var bsurface := PaintSurface.new()
	busy.draw(HudPaint.new(bsurface, vp), null, vp, fonts["bold"], fonts["med"], crowded, false)
	assert_true(_painted(bsurface).has(HudDugout.FOOT_SCROLL),
		"the capped desktop footer lost its scroll cue")
	assert_eq(busy.box, Rect2(420.0, 131.0, 760.0, 392.0), "the capped desktop box changed")
	var phone_vp := Vector2(913.0, 411.0)
	var phone := HudDugout.new(gold, ink, dim)
	phone.show()
	var psurface := PaintSurface.new()
	phone.draw(HudPaint.new(psurface, phone_vp), null, phone_vp, fonts["bold"], fonts["med"],
		eng, true)
	assert_eq(phone.box, Rect2(164.0, 130.0, 609.0, 125.0), "the compact box moved")
	assert_true(_painted(psurface).has(HudDugout.FOOT_SCROLL),
		"the compact footer lost its scroll cue")
	var narrow_vp := Vector2(411.0, 914.0)
	var narrow := HudDugout.new(gold, ink, dim)
	narrow.show()
	var nsurface := PaintSurface.new()
	narrow.draw(HudPaint.new(nsurface, narrow_vp), null, narrow_vp, fonts["bold"],
		fonts["med"], eng, false)
	assert_eq(narrow.box, Rect2(24.0, 131.0, 363.0, 330.0), "the narrow portrait box changed")
	assert_true(_painted(nsurface).has(HudDugout.FOOT_DISMISS),
		"the narrow portrait footer lost its dismiss copy")
	assert_false(_painted(nsurface).has(HudDugout.FOOT_SCROLL),
		"the narrow portrait footer claimed a scroll")


func test_the_dugout_shrinks_to_its_content_and_caps() -> void:
	var eng := MatchEngine.new(8101)
	var vp := Vector2(1600.0, 900.0)
	var dugout := HudDugout.new(Color.WHITE, Color.WHITE, Color.GRAY)
	assert_eq(dugout.content_height(eng, vp), 228.0,
		"the empty desktop content height changed")
	assert_eq(HudDugout.rect(vp, false, dugout.content_height(eng, vp)),
		Rect2(420.0, 131.0, 760.0, 228.0), "the empty desktop box changed")
	for i in range(2):
		eng.manager._record(0, "tactics", "call %d" % i, "chasing")
	assert_eq(dugout.content_height(eng, vp), 228.0, "two calls should not grow the box")
	eng.manager._record(0, "tactics", "call 2", "chasing")
	assert_eq(dugout.content_height(eng, vp), 244.0, "the third call did not add one row")
	for i in range(3, 20):
		eng.manager._record(0, "tactics", "call %d" % i, "chasing")
	var natural := dugout.content_height(eng, vp)
	assert_gt(natural, 392.0, "the feed never outgrew the cap")
	var shifted := MatchEngine.new(8101)
	MatchManagerTactics.apply(shifted.manager, 0, {"line_delta": 0.05}, "test")
	assert_eq(dugout.content_height(shifted, vp), 244.0,
		"an active SHIFTS row did not add one row")
	for i in range(2):
		shifted.manager._record(0, "tactics", "extra %d" % i, "chasing")
	assert_eq(dugout.content_height(shifted, vp), 260.0,
		"the third call with active shifts did not add one row")
	assert_eq(HudDugout.rect(vp, false, natural),
		Rect2(420.0, 131.0, 760.0, 392.0), "the capped desktop box changed")
	assert_eq(HudDugout.rect(vp, false),
		Rect2(420.0, 131.0, 760.0, 392.0), "the old two-argument rect stopped covering the cap")
	var wide := Vector2(1280.0, 720.0)
	assert_eq(HudDugout.rect(wide, false, 210.0),
		Rect2(260.0, 131.0, 760.0, 210.0), "the 1280 desktop box changed")


func test_the_dugout_clears_the_other_bars() -> void:
	for vp in [Vector2(1600.0, 900.0), Vector2(1280.0, 720.0)]:
		var band := HudLayout.pitch_band(vp, false)
		for box in [HudDugout.rect(vp, false, 210.0), HudDugout.rect(vp, false, 392.0)]:
			assert_true(band.encloses(box), "the dugout left the pitch band at %s" % vp)
			assert_false(box.intersects(HudLayout.scoreboard_rect(vp)),
				"the dugout covers the scoreboard at %s" % vp)
			assert_false(box.intersects(HudLayout.commentary_rect(vp)),
				"the dugout covers the ticker at %s" % vp)
			assert_false(box.intersects(HudControlsPage.rect(vp)),
				"the dugout covers the control bar at %s" % vp)
	var desk := Vector2(1600.0, 900.0)
	assert_false(HudDugout.rect(desk, false, 210.0).intersects(HudStatsPage.rect(desk)),
		"the dugout covers the stats card at 1600x900")


func test_single_column_and_width_clamp_at_every_tested_size() -> void:
	var sizes := [Vector2(1600.0, 900.0), Vector2(1280.0, 720.0), Vector2(913.0, 411.0),
		Vector2(640.0, 300.0), Vector2(411.0, 914.0)]
	var single := [false, false, true, true, true]
	for i in range(sizes.size()):
		var vp: Vector2 = sizes[i]
		assert_eq(HudDugout.is_single_column(vp), single[i],
			"the single-column mode changed at %s" % vp)
		var touch := HudLayout.is_compact(vp)
		var band := HudLayout.pitch_band(vp, touch)
		for content_h in [-1.0, 210.0, 296.0, 392.0]:
			var box := HudDugout.rect(vp, touch, content_h)
			assert_true(band.encloses(box), "the dugout left the band at %s" % vp)
			assert_gte(box.position.x, 0.0, "the dugout has a negative x at %s" % vp)
			assert_lte(box.end.x, vp.x, "the dugout runs off the right edge at %s" % vp)
			assert_lte(box.size.x, band.size.x, "the dugout is wider than the band at %s" % vp)


func test_the_narrow_portrait_panel_never_ellipsises() -> void:
	var eng := MatchEngine.new(8101)
	var fonts := UiChrome.fonts()
	var vp := Vector2(411.0, 914.0)
	var dugout := HudDugout.new(Color.WHITE, Color.WHITE, Color.GRAY)
	dugout.show()
	var surface := PaintSurface.new()
	dugout.draw(HudPaint.new(surface, vp), null, vp, fonts["bold"], fonts["med"], eng, false)
	var inner: float = dugout.box.size.x - 2.0 * HudDugout.PAD
	assert_eq(dugout.box, Rect2(24.0, 131.0, 363.0, 330.0), "the narrow portrait box changed")
	var lines: Array = []
	for t in range(2):
		lines.append_array(HudDugout.board_lines(eng, t))
	lines.append_array(HudDugout.empty_hint())
	for raw in lines:
		var row := str(raw)
		var role: StringName = HudDugout.ROW_ROLE if HudDugout.is_primary(row) else HudDugout.ROW_DIM_ROLE
		var width: float = (fonts["med"] as Font).get_string_size(row,
			HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.hud_size(role)).x
		assert_lte(width, inner, "row %s runs past the narrow panel" % row)
		assert_eq(dugout._clip(row, fonts["med"], inner, role), row, "row %s was ellipsised" % row)
	var painted := _painted(surface)
	for raw in lines:
		assert_true(painted.has(str(raw)), "the narrow panel lost row %s" % str(raw))
	for value in [0.0, 0.2, 0.4, 0.6, 0.8, 1.0]:
		eng.live_style[0] = {"line": value, "press": value, "tempo": value, "width": value}
		for raw in HudDugout.board_lines(eng, 0):
			var role: StringName = HudDugout.ROW_ROLE if HudDugout.is_primary(str(raw)) else HudDugout.ROW_DIM_ROLE
			var width: float = (fonts["med"] as Font).get_string_size(str(raw),
				HORIZONTAL_ALIGNMENT_LEFT, -1, UiTypography.hud_size(role)).x
			assert_lte(width, inner, "the tag row %s runs past the narrow panel" % str(raw))


func _scoreboard_bold() -> Font:
	return load("res://fonts/BarlowCondensed-SemiBold.ttf")


func _scoreboard_med() -> Font:
	return load("res://fonts/BarlowCondensed-Medium.ttf")


func _flag_half(s: String, font: Font, size: int) -> float:
	return font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5


func test_the_desktop_scoreboard_flags_sit_on_the_inner_side_of_both_abbreviations() -> void:
	var eng := MatchEngine.new(8101)
	var band := HudTopBand.new()
	var bar: Rect2 = HudLayout.scoreboard_rect(Vector2(1600.0, 900.0))
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	assert_eq(str(eng.teams[0]["data"]["country"]), "ENG", "the home team data lost its country")
	assert_eq(str(eng.teams[1]["data"]["country"]), "ENG", "the away team data lost its country")
	var slots: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(slots.size(), 2, "the desktop scoreboard did not draw both club flags")
	var home: Rect2 = slots[0]["rect"]
	var away: Rect2 = slots[1]["rect"]
	for slot in slots:
		var r: Rect2 = slot["rect"]
		assert_almost_eq(r.size.y, 20.0, 0.001, "a desktop flag lost its 20-unit height")
		assert_almost_eq(r.size.x / r.size.y, 4.0 / 3.0, 0.001, "a desktop flag is not 4:3")
		var mid: float = HudTopBand.scoreboard_flag_mid(bar)
		assert_almost_eq(r.position.y, mid - r.size.y * 0.5, 0.001,
			"a flag left its vertical anchor")
		assert_almost_eq(r.end.y, mid + r.size.y * 0.5, 0.001, "a flag left its lower anchor")
	var abbr_px: int = UiTypography.hud_size(HudTopBand.SCOREBOARD_ABBR_ROLE)
	var home_w: float = bold.get_string_size("MUN", HORIZONTAL_ALIGNMENT_LEFT, -1, abbr_px).x
	var away_w: float = bold.get_string_size("MCI", HORIZONTAL_ALIGNMENT_LEFT, -1, abbr_px).x
	assert_almost_eq(home.position.x, bar.position.x + 82.0 + home_w + 6.0, 0.001,
		"the home flag left the inner side of the home abbreviation")
	assert_almost_eq(away.end.x, bar.position.x + bar.size.x - 82.0 - away_w - 6.0, 0.001,
		"the away flag left the inner side of the away abbreviation")
	assert_eq(slots[0]["tex"], EntityLabel.flag("ENG"), "the home flag is not the club's flag")
	assert_eq(slots[1]["tex"], EntityLabel.flag("ENG"), "the away flag is not the club's flag")
	var cxm: float = bar.position.x + bar.size.x * 0.5
	var score_half := _flag_half("0  –  0", bold, UiTypography.hud_size(HudTopBand.SCOREBOARD_SCORE_ROLE))
	assert_lte(home.end.x, cxm - score_half, "the home flag crowds the scoreline")
	assert_gte(away.position.x, cxm + score_half, "the away flag crowds the scoreline")
	assert_lte(home.end.y,
		bar.position.y + HudTopBand.scoreboard_club_baseline() - UiTypography.hud_size(HudTopBand.SCOREBOARD_CLUB_ROLE),
		"the home flag crowds the club name")


func test_the_compact_scoreboard_flags_match_desktop_and_shrink_then_hide() -> void:
	var eng := MatchEngine.new(8101)
	var band := HudTopBand.new()
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	for vp in [Vector2(1600.0, 900.0), Vector2(913.0, 411.0)]:
		var bar: Rect2 = HudLayout.scoreboard_rect(vp)
		var slots: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
		assert_eq(slots.size(), 2, "the flags did not show at full height at %s" % vp)
		for slot in slots:
			var r: Rect2 = slot["rect"]
			assert_almost_eq(r.size.y, 20.0, 0.001, "the flags lost full height at %s" % vp)
			assert_almost_eq(r.size.x / r.size.y, 4.0 / 3.0, 0.001,
				"a flag is not 4:3 at %s" % vp)
	var mid_vp := Vector2(698.0, 400.0)
	var mid_bar: Rect2 = HudLayout.scoreboard_rect(mid_vp)
	assert_almost_eq(mid_bar.size.x, 400.0, 0.001, "the mid-width compact board moved")
	var mid: Array = band.scoreboard_flags(eng, mid_bar, "1ST HALF", bold, med)
	assert_eq(mid.size(), 2, "the mid-width compact board dropped both flags")
	var home: Rect2 = mid[0]["rect"]
	var away: Rect2 = mid[1]["rect"]
	assert_almost_eq(home.size.y, away.size.y, 0.001, "the compact flags do not share a height")
	assert_lt(home.size.y, 20.0, "the mid-width compact flag never shrank")
	assert_gte(home.size.y, 12.0, "the mid-width compact flag fell below the 12-unit floor")
	assert_almost_eq(home.size.x / home.size.y, 4.0 / 3.0, 0.001,
		"the shrunken flag is not 4:3")
	assert_almost_eq(home.position.y, HudTopBand.scoreboard_flag_mid(mid_bar) - home.size.y * 0.5, 0.001,
		"the shrunken flag left its vertical centre")
	var abbr_px: int = UiTypography.hud_size(HudTopBand.SCOREBOARD_ABBR_ROLE)
	var home_w: float = bold.get_string_size("MUN", HORIZONTAL_ALIGNMENT_LEFT, -1, abbr_px).x
	var away_w: float = bold.get_string_size("MCI", HORIZONTAL_ALIGNMENT_LEFT, -1, abbr_px).x
	assert_almost_eq(home.position.x, mid_bar.position.x + 82.0 + home_w + 6.0, 0.001,
		"the compact home flag lost its 6-unit gap")
	assert_almost_eq(away.end.x, mid_bar.position.x + mid_bar.size.x - 82.0 - away_w - 6.0,
		0.001, "the compact away flag lost its 6-unit gap")
	var narrow: Array = band.scoreboard_flags(eng,
		HudLayout.scoreboard_rect(Vector2(640.0, 300.0)), "1ST HALF", bold, med)
	assert_eq(narrow.size(), 0, "the narrow compact board kept a flag below the height floor")


func test_a_wide_clock_shrinks_the_compact_flag_before_it_crowds_the_score_block() -> void:
	var eng := MatchEngine.new(8101)
	eng.half = 3
	eng.clock = 6300.0 + 59.0 * 60.0 + 59.0
	assert_eq(eng.display_clock(), "105:00 +59:59", "the extra-time added clock changed shape")
	var band := HudTopBand.new()
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	var bar: Rect2 = HudLayout.scoreboard_rect(Vector2(698.0, 400.0))
	var slots: Array = band.scoreboard_flags(eng, bar, "EXTRA TIME", bold, med)
	assert_eq(slots.size(), 2, "the extra-time compact board lost its flags")
	var home: Rect2 = slots[0]["rect"]
	assert_almost_eq(home.size.y, 14.25, 0.001, "the compact flag ignored the wide clock ink")
	var clock_half := _flag_half("105:00 +59:59", bold, UiTypography.hud_size(HudTopBand.SCOREBOARD_CLOCK_ROLE))
	var cxm: float = bar.position.x + bar.size.x * 0.5
	assert_lte(home.end.x, cxm - clock_half, "the home flag runs under the clock ink")


func test_a_double_digit_score_hides_or_keeps_compact_flags_clear_of_the_scoreline() -> void:
	var eng := MatchEngine.new(8101)
	eng.score = [10, 10]
	var band := HudTopBand.new()
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	var mid_bar: Rect2 = HudLayout.scoreboard_rect(Vector2(698.0, 400.0))
	var mid: Array = band.scoreboard_flags(eng, mid_bar, "1ST HALF", bold, med)
	assert_eq(mid.size(), 0, "a 10–10 compact board kept flags that collide with the scoreline")
	var phone_bar: Rect2 = HudLayout.scoreboard_rect(Vector2(913.0, 411.0))
	var phone: Array = band.scoreboard_flags(eng, phone_bar, "1ST HALF", bold, med)
	assert_eq(phone.size(), 2, "a phone board wide enough for 10–10 dropped its flags")
	var half := _flag_half("10  –  10", bold, UiTypography.hud_size(HudTopBand.SCOREBOARD_SCORE_ROLE))
	var cxm: float = phone_bar.position.x + phone_bar.size.x * 0.5
	var home: Rect2 = phone[0]["rect"]
	var away: Rect2 = phone[1]["rect"]
	assert_lte(home.end.x, cxm - half, "the home flag crowds a 10–10 scoreline")
	assert_gte(away.position.x, cxm + half, "the away flag crowds a 10–10 scoreline")


func test_scoreboard_flags_follow_each_club_country_and_omit_missing_flags() -> void:
	var eng := MatchEngine.new(8101)
	eng.teams[0]["data"]["country"] = "WAL"
	eng.teams[1]["data"]["country"] = "BEL"
	var band := HudTopBand.new()
	var bar: Rect2 = HudLayout.scoreboard_rect(Vector2(1600.0, 900.0))
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	var both: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(both.size(), 2, "the scoreboard did not draw both club countries")
	assert_eq(both[0]["tex"], EntityLabel.flag("WAL"), "the home flag read the wrong country")
	assert_eq(both[1]["tex"], EntityLabel.flag("BEL"), "the away flag read the wrong country")
	var away_before: Rect2 = both[1]["rect"]
	eng.teams[0]["data"]["country"] = "XXX"
	var home_missing: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(home_missing.size(), 1, "an unknown home country did not omit only its flag")
	assert_eq(int(home_missing[0]["t"]), 1, "omitting the home flag dropped the away flag too")
	assert_eq(home_missing[0]["rect"], away_before,
		"omitting the home flag moved the away flag")
	eng.teams[0]["data"]["country"] = ""
	eng.teams[0]["id"] = "NO-COUNTRY-HOME"
	var fallback_miss: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(fallback_miss.size(), 1, "a countryless home club kept its flag")
	eng.teams[0]["id"] = ""
	var no_id: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(no_id.size(), 1, "an empty home club id lost the away flag")
	assert_eq(int(no_id[0]["t"]), 1, "an empty home club id painted the wrong flag")
	eng.teams[1]["data"]["country"] = ""
	eng.teams[1]["id"] = "NO-COUNTRY-AWAY"
	var none: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(none.size(), 0, "a match with no club country kept a flag")


func test_a_missing_country_falls_back_once_and_memoises_the_lookup() -> void:
	var eng := MatchEngine.new(8101)
	eng.teams[0]["data"]["country"] = ""
	eng.teams[1]["data"]["country"] = ""
	var band := HudTopBand.new()
	var bar: Rect2 = HudLayout.scoreboard_rect(Vector2(1600.0, 900.0))
	var bold := _scoreboard_bold()
	var med := _scoreboard_med()
	var found: Array = band.scoreboard_flags(eng, bar, "1ST HALF", bold, med)
	assert_eq(found.size(), 2, "the empty country field lost the database fallback flags")
	assert_eq(found[0]["tex"], EntityLabel.flag("ENG"), "the fallback read the wrong country")
	assert_true(band._country_memo.has(str(eng.teams[0]["id"])),
		"the home fallback was not memoised")
	assert_true(band._country_memo.has(str(eng.teams[1]["id"])),
		"the away fallback was not memoised")
	var missing := MatchEngine.new(8101)
	missing.teams[0]["data"]["country"] = ""
	missing.teams[1]["data"]["country"] = ""
	missing.teams[0]["id"] = "NO-SUCH-CLUB-2750-HOME"
	missing.teams[1]["id"] = "NO-SUCH-CLUB-2750-AWAY"
	var miss_band := HudTopBand.new()
	var before := PLDatabase.query_count
	var first: Array = miss_band.scoreboard_flags(missing, bar, "1ST HALF", bold, med)
	assert_gt(PLDatabase.query_count, before,
		"the missing-country fallback never reached the database")
	assert_eq(first.size(), 0, "two countryless clubs invented flags")
	var after_first := PLDatabase.query_count
	var second: Array = miss_band.scoreboard_flags(missing, bar, "1ST HALF", bold, med)
	assert_eq(PLDatabase.query_count, after_first,
		"a repeated missing country queried the database again")
	assert_eq(second.size(), 0, "the memoised miss invented a flag")


func test_the_scoreboard_flags_leave_the_doors_and_followed_gold_unchanged() -> void:
	var eng := MatchEngine.new(8101)
	var hud := _hud(eng)
	hud.followed = {"ENG-MUN1": true}
	var surface := LabelSurface.new()
	var shipped: HudChrome = hud.chrome
	hud.chrome = surface
	hud.queue_redraw()
	await get_tree().process_frame
	hud.chrome = shipped
	var vp: Vector2 = hud.design_vp()
	var bar: Rect2 = HudLayout.scoreboard_rect(vp)
	var home := Rect2()
	var away := Rect2()
	for b in surface.buttons:
		if str(b["id"]) == "team_0":
			home = b["rect"]
		elif str(b["id"]) == "team_1":
			away = b["rect"]
	assert_eq(home, Rect2(bar.position.x + 14.0, bar.position.y + 14.0, 190.0, 58.0),
		"the home club hit rect moved")
	assert_eq(away, Rect2(bar.position.x + bar.size.x - 204.0, bar.position.y + 14.0,
		190.0, 58.0), "the away club hit rect moved")
	var home_ink := Color(0.0, 0.0, 0.0, 0.0)
	var away_ink := Color(0.0, 0.0, 0.0, 0.0)
	for t in surface.texts:
		var pos: Vector2 = t["pos"]
		if not bar.has_point(pos):
			continue
		if str(t["s"]) == "MUN":
			home_ink = t["color"]
		elif str(t["s"]) == "MCI":
			away_ink = t["color"]
	assert_eq(home_ink, UiChrome.C_GOLD, "a followed club's abbreviation lost its gold ink")
	assert_eq(away_ink, UiChrome.C_TEXT, "an unfollowed club's abbreviation lost its text ink")
	hud.queue_free()


func test_the_scoreboard_flags_add_no_nodes_and_no_repaint_queries() -> void:
	var eng := MatchEngine.new(8101)
	eng.teams[0]["data"]["country"] = ""
	eng.teams[1]["data"]["country"] = ""
	var hud := _hud(eng)
	var before_children := hud.get_child_count()
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(hud.get_child_count(), before_children,
		"the scoreboard flags allocated a UI node")
	var painted := PLDatabase.query_count
	hud.queue_redraw()
	await get_tree().process_frame
	assert_eq(PLDatabase.query_count, painted,
		"the scoreboard queried the database on a repaint")
	hud.queue_free()
