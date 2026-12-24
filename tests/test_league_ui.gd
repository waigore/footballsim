extends TestLeagueUiCase


func test_the_menu_offers_new_and_load_league() -> void:
	var ids: Array = []
	for b in MenuLayout.door_rects(vp(), false):
		ids.append(str(b["id"]))
	assert_true(ids.has("new_league"), "the menu has no New League door")
	assert_true(ids.has("load_league"), "the menu has no Load League door")
	assert_eq(ids.size(), 7, "the menu door count moved")

func test_new_league_opens_the_wizard_and_takes_the_setup() -> void:
	game.menus.open_menu()
	open_new_league()
	assert_true(game.menus.league_active(), "New League did not open the league surface")
	assert_eq(screen().mode, LeagueModes.MODE_WIZARD, "the wizard did not open")
	press_id("mode:real")
	assert_eq(str(screen().state.wizard["calendar_mode"]), "real", "the fixture mode was not taken")
	press_id("wcups:England")
	assert_eq(screen().state.wizard["cups_off"], ["England"],
		"the wizard's cups switch did not turn England off")


	for i in range(str(screen().state.wizard["name"]).length() + 2):
		screen().key(KEY_BACKSPACE)
	assert_eq(str(screen().state.wizard["name"]), "", "the wizard's default name did not clear")
	screen().key(KEY_A)
	screen().key(KEY_B)
	assert_eq(str(screen().state.wizard["name"]), "AB", "typing did not reach the name")
	create_season_now()
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "Create did not land on the hub")
	assert_not_null(LeagueSeason.active, "no season is active")

func test_a_phone_new_league_presses_create_in_the_header() -> void:
	var saved: float = screen().ui_scale if screen() != null else 1.0
	game.menus.open_menu()
	open_new_league()
	assert_eq(screen().mode, LeagueModes.MODE_WIZARD, "the wizard did not open on a phone")
	_phone_scale()
	var vp: Vector2 = screen().design_vp()
	var create := Rect2()
	for item in screen().buttons:
		if str(item["id"]) == "create":
			create = item["rect"]
			assert_true(bool(item.get("pinned", false)),
				"a phone's CREATE SEASON was left to scroll away")
	assert_gt(create.size.y, 0.0, "the phone wizard laid out no CREATE SEASON")
	assert_lte(create.end.y, screen().body.position.y + 0.01,
		"a phone's CREATE SEASON sits below the header")
	assert_almost_eq(create.end.x, vp.x - 24.0, 0.01,
		"a phone's CREATE SEASON left the sheet's right margin")
	assert_eq(screen().button_at(create.get_center()), "create",
		"a press on the header door reached nothing")
	assert_true(screen().body.more_below(), "the clipped sheet drew no cue that it continues")
	press_id("wcups:England")
	create_season_now()
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "the header CREATE SEASON started no season")
	assert_not_null(LeagueSeason.active, "the header door created no save")
	screen().ui_scale = saved
	screen().refresh()


func test_the_hub_plans_and_toggles_a_fixture() -> void:
	var plan: Array = _league_plan()
	assert_gte(plan.size(), 1, "the hub does not list the matchday")
	var fixture_id := str(plan[0]["id"])
	var full: int = (screen().current_view()["plan"] as Array).size()
	var toggle_id := "toggle:" + fixture_id
	press_id(toggle_id)
	assert_eq(screen().current_view()["plan"].size(), full, "the planner lost a row")
	assert_eq(_watched(fixture_id), 1, "the watch flag did not stick")
	press_id(toggle_id)
	assert_eq(_watched(fixture_id), 0, "the watch flag did not clear")

func test_watching_a_fixture_hands_it_to_the_viewer_and_back() -> void:
	var plan: Array = _league_plan()
	assert_gte(plan.size(), 1, "the hub does not list the matchday")
	var fixture_id := str(plan[0]["id"])
	var day := str(LeagueSeason.active.state()["date"])
	press_id("toggle:" + fixture_id)
	press_id("fixture:" + fixture_id)
	assert_false(game.paused, "the watched match did not start")
	assert_eq(str(game.home_id), str(plan[0]["home_club_id"]), "the viewer started another fixture")
	game.engine.score[0] = 3
	game.engine.score[1] = 0
	game.engine.phase = "full_time"
	game._process(0.016)


	assert_false(game.menus.league_active(), "the hub took the screen before the card was read")
	assert_true(game.menus.league_holding(), "the finished broadcast was not held")
	assert_true(bool(game.hud_layer.visible), "the FULL TIME card was hidden with the whistle")
	assert_true(bool(game.result_hold), "the broadcast was not told to hold")


	key(KEY_R)
	assert_true(game.menus.league_holding(), "a key dismissed the card by accident")
	assert_eq(str(game.engine.phase), "full_time", "R restarted a fixture already in the ledger")
	assert_false(game.menus.league.result.take({}), "an unrelated report took the held card")
	key(KEY_SPACE)
	assert_true(game.menus.league_active(), "the dismissed card did not hand the hub back")
	assert_false(bool(game.result_hold), "the broadcast is still holding the card")
	assert_false(bool(game.hud_layer.visible), "the broadcast stayed over the hub")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "the result did not land on the hub")
	var stored := (LeagueSeason.active as LeagueSeason).report(fixture_id)
	assert_true(bool(stored["played"]), "the watched result is not on the save")
	assert_eq((stored["score"] as Array)[0], 3, "the watched score is wrong")


	assert_eq(str(LeagueSeason.active.state()["date"]), day, "the hub left the day it just played")
	var row := {}
	for fx in screen().current_view()["plan"]:
		if str(fx["id"]) == fixture_id:
			row = fx
	assert_false(row.is_empty(), "the played fixture left the hub")
	assert_eq(str(row["status"]), "played", "the hub row is not marked played")
	assert_eq(int(row["home_goals"]), 3, "the hub row lost the score")
	for item in screen().buttons:
		assert_ne(str(item["id"]), "toggle:" + fixture_id, "a played row still offers AUTO/WATCH")

func test_continue_plays_the_autos_and_shows_the_roundup() -> void:
	var before := int(LeagueSeason.active.record.fixtures.played())
	press_id("continue")
	if screen().mode == LeagueModes.MODE_REPORT:
		var results: Array = screen().state.roundup
		assert_gt(results.size(), 0, "the roundup is empty")
		assert_eq(int(LeagueSeason.active.record.fixtures.played()), before + results.size(), "the ledger lost matches")
		press_id("back")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "Continue did not settle on the hub")
	assert_gte(int(LeagueSeason.active.record.fixtures.played()), before, "the ledger went backwards")


func test_a_report_play_door_plays_the_stored_clip_and_comes_back() -> void:
	var season := LeagueSeason.active
	var fixture := ""
	for row in season.record.fixtures.all():
		if not season.record.clips.list(str(row["id"])).is_empty():
			fixture = str(row["id"])
			break
	assert_true(fixture != "", "no fixture has a stored clip")
	game.menus.league.show_season(season)
	screen().pages.show_report(fixture)
	assert_eq(screen().mode, LeagueModes.MODE_REPORT, "the report did not open")
	var door := ""
	for item in screen().buttons:
		if str(item["id"]).begins_with("goal:"):
			door = str(item["id"])
			break
	assert_true(door != "", "the report offers no play door")
	press_id(door)
	for i in range(40):
		if game.replay != null:
			break
		game.menus.league.watch.tick()
	assert_not_null(game.replay, "the play door did not start a clip")
	assert_false(bool(game.menus.league.layer.visible), "the report stayed over the pitch")
	assert_true(str(game.home_id) != "" and str(game.away_id) != "", "the viewer has no clubs")
	var clock_before := float(game.engine.clock)
	for i in range(24):
		game._process(0.1)
	assert_gt(float(game.engine.clock), clock_before, "the clip is not playing")
	game._skip()
	assert_eq(screen().mode, LeagueModes.MODE_REPORT, "skipping did not return to the report")
	assert_true(bool(game.menus.league.layer.visible), "the report did not come back")
	screen().pages.open_season(season)

func test_the_number_keys_play_report_goals() -> void:
	var season := LeagueSeason.active
	var fixture := ""


	var fewest := 1 << 30
	for row in season.record.fixtures.all():
		var goals := season.record.clips.list(str(row["id"])).size()
		if goals > 0 and goals < fewest:
			fewest = goals
			fixture = str(row["id"])
	game.menus.league.show_season(season)
	screen().pages.show_report(fixture)
	assert_eq(screen().mode, LeagueModes.MODE_REPORT, "the report did not open")
	assert_true(screen().key(KEY_1), "the first goal key was not taken")
	for i in range(40):
		if game.replay != null:
			break
		game.menus.league.watch.tick()
	assert_not_null(game.replay, "the key did not start a clip")
	assert_false(screen().has_clip(fewest), "a goal beyond the report claims a clip")
	game._skip()
	assert_null(game.replay, "the clip did not end")
	screen().pages.open_season(season)

func test_the_report_still_reads_a_goal_less_match() -> void:
	var season := LeagueSeason.active
	game.menus.league.show_season(season)
	screen().state.report = {"fixture": {"id": "", "home_name": "Home", "away_name": "Away"}, "events": [], "highlights": []}
	screen().mode = LeagueModes.MODE_REPORT
	screen().refresh()
	assert_false(screen().has_clip(0), "an empty report claims a clip")
	screen().click("goal:0")
	assert_null(game.replay, "an empty report started a clip")
	assert_eq(screen().mode, LeagueModes.MODE_REPORT, "the empty report left")
	screen().pages.open_season(LeagueSeason.active)

func test_the_table_shows_the_saved_bands() -> void:
	press_id("table")
	assert_eq(screen().mode, LeagueModes.MODE_TABLE, "the table did not open")
	var rows: Array = screen().current_view()["table"]
	assert_eq(rows.size(), 20, "the table is short")
	var cucl := false
	var crel := false
	for item in screen().buttons:
		if str(item["kind"]) == "table_row":
			cucl = cucl or str(item["zone"]) == "ucl"
			crel = crel or str(item["zone"]) == "relegation"
	assert_true(cucl, "the table has no European band")
	assert_true(crel, "the table has no relegation band")
	press_id("back")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "Back did not leave the table")

func test_the_calendar_opens_a_day_and_a_report() -> void:
	press_id("calendar")
	assert_eq(screen().mode, LeagueModes.MODE_CALENDAR, "the calendar did not open")
	var day_id := ""
	for item in screen().buttons:
		if str(item["kind"]) == "cell" and int((item["info"] as Dictionary).get("n", 0)) > 0:
			day_id = str(item["id"])
			break
	assert_true(day_id != "", "no day has fixtures")
	press_id(day_id)
	assert_gt(screen().state.day_fixtures.size(), 0, "the day list is empty")
	press_id("month:1")
	var next_month := str(screen().current_view()["month"])
	assert_ne(next_month, "", "the month did not move")
	press_id("back")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "Back did not leave the calendar")

func test_the_podium_reads_a_finished_season() -> void:
	var season := LeagueSeason.active
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 1, away_goals = 0, status = 'played';")
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()
	screen().pages.open_season(season)
	assert_eq(screen().mode, LeagueModes.MODE_PODIUM, "a finished season did not land on the podium")
	var summary: Dictionary = screen().current_view()["summary"]
	assert_false(summary.is_empty(), "the podium has no summary")
	assert_eq((summary["relegated"] as Array).size(), 3, "the podium lost the drop")
	var champion := str(summary["champion"]["club"])
	assert_true(champion != "", "the podium has no champion")
	_leave_season()
	assert_false(game.menus.league_active(), "Main Menu did not leave the league")

func test_the_load_list_opens_and_deletes_a_save() -> void:
	game.menus.open_menu()
	press(door("load_league").get_center())
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "Load League did not open the list")
	assert_gte(screen().state.saves.size(), 1, "the load list is empty")
	var slug := str(screen().state.saves[0]["slug"])
	press_id("open:" + slug)
	assert_true(screen().mode == LeagueModes.MODE_HUB or screen().mode == LeagueModes.MODE_PODIUM,
		"opening a save did not land on its season")
	_leave_season()
	game.menus.open_menu()
	press(door("load_league").get_center())
	var count_before: int = screen().state.saves.size()
	var victim := str(screen().state.saves[0]["slug"])
	press_id("delete:" + victim)
	assert_true(screen().delete.is_open(), "the delete door did not ask")
	assert_eq(screen().state.saves.size(), count_before, "the save went before the answer")
	press(screen().delete.rect_for("yes").get_center())
	assert_eq(screen().state.saves.size(), count_before - 1, "the delete door did not remove the save")
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "answering DELETE left the load list")


func test_every_save_on_a_long_load_list_is_reachable() -> void:
	game.menus.open_menu()
	press(door("load_league").get_center())
	var many: Array = []
	for i in range(30):
		many.append({"slug": "lib%d" % i, "name": "Library %d" % i, "status": "in_progress",
			"current_date": "2026-09-01", "matchday": i + 1, "path": "", "modified": i})
	screen().state.saves = many
	screen().body.scroll_to(0.0)
	screen().refresh()
	var tail := "open:lib29"
	var row := Rect2()
	var laid := false
	for item in screen().buttons:
		if str(item["id"]) == tail:
			row = item["rect"]
			laid = true
	assert_true(laid, "the last save was laid out nowhere")
	assert_gt(row.end.y, screen().design_vp().y, "the last save already fits; the case proves nothing")
	assert_eq(screen().button_at(row.get_center()), "", "a row below the fold answered a press")
	screen().scroll_by(4000.0)
	screen().refresh()
	assert_gt(screen().body.scroll, 0.0, "a load list longer than the window does not scroll")
	for item in screen().buttons:
		if str(item["id"]) == tail:
			row = item["rect"]
	assert_eq(screen().button_at(row.get_center()), tail, "the last save is stranded below the fold")
	screen().state.saves = []
	screen().body.scroll_to(0.0)
	screen().refresh()

func test_a_phone_viewport_still_hits_every_door() -> void:
	var original: Vector2 = game.menus.league.screen.design_vp()
	var fixtures: Array = []
	for i in range(10):
		fixtures.append({"id": "gw01-A%d-B%d" % [i, i], "home_abbr": "HOM", "away_abbr": "AWY",
			"kickoff_time": "15:00", "kickoff": "2026-08-15", "watched": 0 if i % 2 == 0 else 1,
			"suggested": 0, "status": "pending", "home_goals": 0, "away_goals": 0})
	var table: Array = []
	for i in range(20):
		table.append({"position": i + 1, "club_id": "C%d" % i, "club_abbr": "C%d" % i,
			"played": 0, "gf": 0, "ga": 0, "points": 0})
	var state := {"name": "X", "day": "15/AUG/2026", "date": "2026-08-15", "matchday": 1,
		"played": 0, "total": 380, "plan": fixtures, "table": table,
		"rules": LeagueRules.defaults(), "can_suggest": false, "complete": false}
	for size in [Vector2(1600, 900), Vector2(913, 411)]:
		var sheet := LeagueSheet.new()
		for item in sheet.hub_layout(size, state):
			var rect: Rect2 = item["rect"]
			assert_gte(rect.size.y, 16.0, "a hub row is too short at %s" % size)
			assert_lte(rect.end.y, size.y, "a hub row runs off the bottom at %s" % size)
	assert_gt(original.x, 0.0, "the live viewport collapsed")

func test_load_league_reports_a_save_it_cannot_open() -> void:
	game.menus.open_menu()
	open_new_league()
	screen().pages.open_save("no-such-save")
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "a broken save left Load League")
	assert_true(str(screen().state.load_error) != "", "Load League hid the error")
	await get_tree().process_frame
	screen().queue_redraw()
	await get_tree().process_frame
	press_id("back")

func test_menu_keys_open_both_league_doors() -> void:
	game.menus.open_menu()
	assert_true(game.menus.shell.key(KEY_N), "N was ignored on the menu")
	if game.menus.shell.screen == AppShell.SCREEN_CONFIRM:
		assert_true(game.menus.shell.confirm.title.begins_with("START A NEW SEASON?"),
			"N asked something else over a live season")
		press(game.menus.shell.confirm.rect_for("confirm").get_center())
	assert_true(game.menus.league_active(), "N did not open New League")
	press_id("back")
	game.menus.open_menu()
	assert_true(game.menus.shell.key(KEY_L), "L was ignored on the menu")
	assert_true(game.menus.league_active(), "L did not open Load League")
	press_id("back")

func test_the_host_opens_a_save_by_slug_and_syncs() -> void:
	game.menus.open_menu()
	assert_gte(LeagueSaveCatalog.list().size(), 1, "there is no save to open")
	var slug := str(LeagueSaveCatalog.list()[0]["slug"])
	game.menus.league.open_save(slug)
	assert_true(game.menus.league_active(), "the host did not open the save")
	game.menus.league.sync(Transform2D.IDENTITY, 1.0, false)
	assert_true(game.menus.league.is_open(), "syncing closed the league layer")
	_leave_season()
	assert_false(game.menus.league_active(), "the league stayed open after MENU")

func test_pointer_motion_and_drag_are_not_clicks() -> void:
	game.menus.open_menu()
	open_new_league()
	var before := str(screen().state.wizard["name"])
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(10, 10) * game.menus.shell.ui_scale
	game._input(motion)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(200, 200)
	game._input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(320, 240)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	game._input(drag)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(320, 240)
	game._input(up)
	assert_eq(str(screen().state.wizard["name"]), before, "a drag clicked through to the wizard")
	press_id("back")

func test_deleting_the_active_save_returns_to_the_list() -> void:


	if LeagueSeason.active == null:
		game.menus.open_menu()
		press(door("load_league").get_center())
		press_id("open:" + str(screen().state.saves[0]["slug"]))
	var season := LeagueSeason.active
	assert_not_null(season, "no season is active to delete")
	var slug := str(season.save.slug)
	game.menus.open_menu()
	press(door("load_league").get_center())
	press_id("delete:" + slug)
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "the delete question left the list")
	press(screen().delete.rect_for("yes").get_center())
	assert_null(LeagueSeason.active, "the deleted season stayed active")
	assert_null(screen().season, "the screen kept a deleted season")
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "the delete did not stay on the list")
	press_id("back")
	assert_true(game.menus.active(), "Back from the load list did not reach the menu")
