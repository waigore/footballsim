extends GdToolsTest


var rig: TestLeagueUiRig


func before_all() -> void:
	rig = TestLeagueUiRig.new(self)
	rig.setup()


func after_all() -> void:
	await rig.teardown()


func test_the_menu_offers_new_and_load_league() -> void:
	var ids: Array = []
	for b in MenuLayout.door_rects(rig.vp(), false):
		ids.append(str(b["id"]))
	assert_true(ids.has("new_league"), "the menu has no New League door")
	assert_true(ids.has("load_league"), "the menu has no Load League door")
	assert_eq(ids.size(), 7, "the menu door count moved")

func test_new_league_opens_the_wizard_and_takes_the_setup() -> void:
	rig.game.menus.open_menu()
	rig.open_new_league()
	assert_true(rig.game.menus.league_active(), "New League did not open the league surface")
	assert_eq(rig.screen().mode, LeagueModes.MODE_WIZARD, "the wizard did not open")
	rig.press_id("mode:real")
	assert_eq(str(rig.screen().state.wizard["calendar_mode"]), "real", "the fixture mode was not taken")
	rig.press_id("wcups:England")
	assert_eq(rig.screen().state.wizard["cups_off"], ["England"],
		"the wizard's cups switch did not turn England off")


	for i in range(str(rig.screen().state.wizard["name"]).length() + 2):
		rig.screen().key(KEY_BACKSPACE)
	assert_eq(str(rig.screen().state.wizard["name"]), "", "the wizard's default name did not clear")
	rig.screen().key(KEY_A)
	rig.screen().key(KEY_B)
	assert_eq(str(rig.screen().state.wizard["name"]), "AB", "typing did not reach the name")
	rig.create_season_now()
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "Create did not land on the hub")
	assert_not_null(LeagueSeason.active, "no season is active")

func test_a_phone_new_league_presses_create_in_the_header() -> void:
	var saved: float = rig.screen().ui_scale if rig.screen() != null else 1.0
	rig.game.menus.open_menu()
	rig.open_new_league()
	assert_eq(rig.screen().mode, LeagueModes.MODE_WIZARD, "the wizard did not open on a phone")
	rig.phone_scale()
	var vp: Vector2 = rig.screen().design_vp()
	var create := Rect2()
	for item in rig.screen().buttons:
		if str(item["id"]) == "create":
			create = item["rect"]
			assert_true(bool(item.get("pinned", false)),
				"a phone's CREATE SEASON was left to scroll away")
	assert_gt(create.size.y, 0.0, "the phone wizard laid out no CREATE SEASON")
	assert_lte(create.end.y, rig.screen().body.position.y + 0.01,
		"a phone's CREATE SEASON sits below the header")
	assert_almost_eq(create.end.x, vp.x - 24.0, 0.01,
		"a phone's CREATE SEASON left the sheet's right margin")
	assert_eq(rig.screen().button_at(create.get_center()), "create",
		"a press on the header door reached nothing")
	assert_true(rig.screen().body.more_below(), "the clipped sheet drew no cue that it continues")
	rig.press_id("wcups:England")
	rig.create_season_now()
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "the header CREATE SEASON started no season")
	assert_not_null(LeagueSeason.active, "the header door created no save")
	rig.screen().ui_scale = saved
	rig.screen().refresh()


func test_the_hub_plans_and_toggles_a_fixture() -> void:
	var plan: Array = rig.league_plan()
	assert_gte(plan.size(), 1, "the hub does not list the matchday")
	var fixture_id := str(plan[0]["id"])
	var full: int = (rig.screen().current_view()["plan"] as Array).size()
	var toggle_id := "toggle:" + fixture_id
	rig.press_id(toggle_id)
	assert_eq(rig.screen().current_view()["plan"].size(), full, "the planner lost a row")
	assert_eq(rig.watched(fixture_id), 1, "the watch flag did not stick")
	rig.press_id(toggle_id)
	assert_eq(rig.watched(fixture_id), 0, "the watch flag did not clear")

func test_watching_a_fixture_hands_it_to_the_viewer_and_back() -> void:
	var plan: Array = rig.league_plan()
	assert_gte(plan.size(), 1, "the hub does not list the matchday")
	var fixture_id := str(plan[0]["id"])
	var day := str(LeagueSeason.active.state()["date"])
	rig.press_id("toggle:" + fixture_id)
	rig.press_id("fixture:" + fixture_id)
	assert_false(rig.game.paused, "the watched match did not start")
	assert_eq(str(rig.game.home_id), str(plan[0]["home_club_id"]), "the viewer started another fixture")
	rig.game.engine.score[0] = 3
	rig.game.engine.score[1] = 0
	rig.game.engine.phase = "full_time"
	rig.game._process(0.016)


	assert_false(rig.game.menus.league_active(), "the hub took the screen before the card was read")
	assert_true(rig.game.menus.league_holding(), "the finished broadcast was not held")
	assert_true(bool(rig.game.hud_layer.visible), "the FULL TIME card was hidden with the whistle")
	assert_true(bool(rig.game.result_hold), "the broadcast was not told to hold")


	rig.key(KEY_R)
	assert_true(rig.game.menus.league_holding(), "a key dismissed the card by accident")
	assert_eq(str(rig.game.engine.phase), "full_time", "R restarted a fixture already in the ledger")
	assert_false(rig.game.menus.league.result.take({}), "an unrelated report took the held card")
	rig.key(KEY_SPACE)
	assert_true(rig.game.menus.league_active(), "the dismissed card did not hand the hub back")
	assert_false(bool(rig.game.result_hold), "the broadcast is still holding the card")
	assert_false(bool(rig.game.hud_layer.visible), "the broadcast stayed over the hub")
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "the result did not land on the hub")
	var stored := (LeagueSeason.active as LeagueSeason).report(fixture_id)
	assert_true(bool(stored["played"]), "the watched result is not on the save")
	assert_eq((stored["score"] as Array)[0], 3, "the watched score is wrong")


	assert_eq(str(LeagueSeason.active.state()["date"]), day, "the hub left the day it just played")
	var row := {}
	for fx in rig.screen().current_view()["plan"]:
		if str(fx["id"]) == fixture_id:
			row = fx
	assert_false(row.is_empty(), "the played fixture left the hub")
	assert_eq(str(row["status"]), "played", "the hub row is not marked played")
	assert_eq(int(row["home_goals"]), 3, "the hub row lost the score")
	for item in rig.screen().buttons:
		assert_ne(str(item["id"]), "toggle:" + fixture_id, "a played row still offers AUTO/WATCH")

func test_continue_plays_the_autos_and_shows_the_roundup() -> void:
	var before := int(LeagueSeason.active.record.fixtures.played())
	rig.press_id("continue")
	if rig.screen().mode == LeagueModes.MODE_REPORT:
		var results: Array = rig.screen().state.roundup
		assert_gt(results.size(), 0, "the roundup is empty")
		assert_eq(int(LeagueSeason.active.record.fixtures.played()), before + results.size(), "the ledger lost matches")
		rig.press_id("back")
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "Continue did not settle on the hub")
	assert_gte(int(LeagueSeason.active.record.fixtures.played()), before, "the ledger went backwards")


func test_a_report_play_door_plays_the_stored_clip_and_comes_back() -> void:
	var season := LeagueSeason.active
	_ensure_full_clip(season)
	var fixture := _first_clip_fixture()
	assert_true(fixture != "", "no fixture has a stored clip")
	rig.game.menus.league.show_season(season)
	rig.screen().pages.show_report(fixture)
	assert_eq(rig.screen().mode, LeagueModes.MODE_REPORT, "the report did not open")
	var door := ""
	for item in rig.screen().buttons:
		if str(item["id"]).begins_with("goal:"):
			door = str(item["id"])
			break
	assert_true(door != "", "the report offers no play door")
	rig.press_id(door)
	for i in range(40):
		if rig.game.replay != null:
			break
		rig.game.menus.league.watch.tick()
	assert_not_null(rig.game.replay, "the play door did not start a clip")
	assert_false(bool(rig.game.menus.league.layer.visible), "the report stayed over the pitch")
	assert_true(str(rig.game.home_id) != "" and str(rig.game.away_id) != "", "the viewer has no clubs")
	var clock_before := float(rig.game.engine.clock)
	for i in range(24):
		rig.game._process(0.1)
	assert_gt(float(rig.game.engine.clock), clock_before, "the clip is not playing")
	rig.game._skip()
	assert_eq(rig.screen().mode, LeagueModes.MODE_REPORT, "skipping did not return to the report")
	assert_true(bool(rig.game.menus.league.layer.visible), "the report did not come back")
	rig.screen().pages.open_season(season)

func test_the_number_keys_play_report_goals() -> void:
	var season := LeagueSeason.active
	_ensure_full_clip(season)
	var fixture := _fewest_clip_fixture()
	assert_true(fixture != "", "no fixture has a stored clip")
	var fewest := season.record.clips.list(fixture).size()
	rig.game.menus.league.show_season(season)
	rig.screen().pages.show_report(fixture)
	assert_eq(rig.screen().mode, LeagueModes.MODE_REPORT, "the report did not open")
	assert_true(rig.screen().key(KEY_1), "the first goal key was not taken")
	for i in range(40):
		if rig.game.replay != null:
			break
		rig.game.menus.league.watch.tick()
	assert_not_null(rig.game.replay, "the key did not start a clip")
	assert_false(rig.screen().has_clip(fewest), "a goal beyond the report claims a clip")
	rig.game._skip()
	assert_null(rig.game.replay, "the clip did not end")
	rig.screen().pages.open_season(season)

func test_the_report_still_reads_a_goal_less_match() -> void:
	var season := LeagueSeason.active
	rig.game.menus.league.show_season(season)
	rig.screen().state.report = {"fixture": {"id": "", "home_name": "Home", "away_name": "Away"}, "events": [], "highlights": []}
	rig.screen().mode = LeagueModes.MODE_REPORT
	rig.screen().refresh()
	assert_false(rig.screen().has_clip(0), "an empty report claims a clip")
	rig.screen().click("goal:0")
	assert_null(rig.game.replay, "an empty report started a clip")
	assert_eq(rig.screen().mode, LeagueModes.MODE_REPORT, "the empty report left")
	rig.screen().pages.open_season(LeagueSeason.active)

func test_the_table_shows_the_saved_bands() -> void:
	rig.press_id("table")
	assert_eq(rig.screen().mode, LeagueModes.MODE_TABLE, "the table did not open")
	var rows: Array = rig.screen().current_view()["table"]
	assert_eq(rows.size(), 20, "the table is short")
	var cucl := false
	var crel := false
	for item in rig.screen().buttons:
		if str(item["kind"]) == "table_row":
			cucl = cucl or str(item["zone"]) == "ucl"
			crel = crel or str(item["zone"]) == "relegation"
	assert_true(cucl, "the table has no European band")
	assert_true(crel, "the table has no relegation band")
	rig.press_id("back")
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "Back did not leave the table")

func test_the_calendar_opens_a_day_and_a_report() -> void:
	rig.press_id("calendar")
	assert_eq(rig.screen().mode, LeagueModes.MODE_CALENDAR, "the calendar did not open")
	var day_id := ""
	for item in rig.screen().buttons:
		if str(item["kind"]) == "cell" and int((item["info"] as Dictionary).get("n", 0)) > 0:
			day_id = str(item["id"])
			break
	assert_true(day_id != "", "no day has fixtures")
	rig.press_id(day_id)
	assert_gt(rig.screen().state.day_fixtures.size(), 0, "the day list is empty")
	rig.press_id("month:1")
	var next_month := str(rig.screen().current_view()["month"])
	assert_ne(next_month, "", "the month did not move")
	rig.press_id("back")
	assert_eq(rig.screen().mode, LeagueModes.MODE_HUB, "Back did not leave the calendar")

func test_the_podium_reads_a_finished_season() -> void:
	var season := LeagueSeason.active
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 1, away_goals = 0, status = 'played';")
	season.record.standings.recompute()
	season.save.set_status("complete")
	season.save.reload()
	rig.screen().pages.open_season(season)
	assert_eq(rig.screen().mode, LeagueModes.MODE_PODIUM, "a finished season did not land on the podium")
	var summary: Dictionary = rig.screen().current_view()["summary"]
	assert_false(summary.is_empty(), "the podium has no summary")
	assert_eq((summary["relegated"] as Array).size(), 3, "the podium lost the drop")
	var champion := str(summary["champion"]["club"])
	assert_true(champion != "", "the podium has no champion")
	rig.leave_season()
	assert_false(rig.game.menus.league_active(), "Main Menu did not leave the league")

func test_the_load_list_opens_and_deletes_a_save() -> void:
	rig.game.menus.open_menu()
	rig.press(rig.door("load_league").get_center())
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "Load League did not open the list")
	assert_gte(rig.screen().state.saves.size(), 1, "the load list is empty")
	var slug := _listed_save(rig.screen().state.saves, "ui-hub")
	rig.press_id("open:" + slug)
	assert_true(rig.screen().mode == LeagueModes.MODE_HUB or rig.screen().mode == LeagueModes.MODE_PODIUM,
		"opening a save did not land on its season")
	rig.leave_season()
	rig.game.menus.open_menu()
	rig.press(rig.door("load_league").get_center())
	var count_before: int = rig.screen().state.saves.size()
	var victim := _other_save(rig.screen().state.saves, "ui-hub")
	rig.press_id("delete:" + victim)
	assert_true(rig.screen().delete.is_open(), "the delete door did not ask")
	assert_eq(rig.screen().state.saves.size(), count_before, "the save went before the answer")
	rig.press(rig.screen().delete.rect_for("yes").get_center())
	assert_eq(rig.screen().state.saves.size(), count_before - 1, "the delete door did not remove the save")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "answering DELETE left the load list")


func test_every_save_on_a_long_load_list_is_reachable() -> void:
	rig.game.menus.open_menu()
	rig.press(rig.door("load_league").get_center())
	var many: Array = []
	for i in range(90):
		many.append({"slug": "lib%d" % i, "name": "Library %d" % i, "status": "in_progress",
			"current_date": "2026-09-01", "matchday": i + 1, "path": "", "modified": i})
	rig.screen().state.saves = many
	rig.screen().body.scroll_to(0.0)
	rig.screen().refresh()
	var tail := "open:lib89"
	var row := Rect2()
	var laid := false
	for item in rig.screen().buttons:
		if str(item["id"]) == tail:
			row = item["rect"]
			laid = true
	assert_true(laid, "the last save was laid out nowhere")
	assert_gt(row.end.y, rig.screen().design_vp().y, "the last save already fits; the case proves nothing")
	assert_eq(rig.screen().button_at(row.get_center()), "", "a row below the fold answered a press")
	rig.screen().scroll_by(4000.0)
	rig.screen().refresh()
	assert_gt(rig.screen().body.scroll, 0.0, "a load list longer than the window does not scroll")
	for item in rig.screen().buttons:
		if str(item["id"]) == tail:
			row = item["rect"]
	assert_eq(rig.screen().button_at(row.get_center()), tail, "the last save is stranded below the fold")
	rig.screen().state.saves = []
	rig.screen().body.scroll_to(0.0)
	rig.screen().refresh()

func test_a_phone_viewport_still_hits_every_door() -> void:
	var original: Vector2 = rig.game.menus.league.screen.design_vp()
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
	rig.game.menus.open_menu()
	rig.open_new_league()
	rig.screen().pages.open_save("no-such-save")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "a broken save left Load League")
	assert_true(str(rig.screen().state.load_error) != "", "Load League hid the error")
	await get_tree().process_frame
	rig.screen().queue_redraw()
	await get_tree().process_frame
	rig.press_id("back")

func test_menu_keys_open_both_league_doors() -> void:
	rig.game.menus.open_menu()
	assert_true(rig.game.menus.shell.key(KEY_N), "N was ignored on the menu")
	if rig.game.menus.shell.screen == AppShell.SCREEN_CONFIRM:
		assert_true(rig.game.menus.shell.confirm.title.begins_with("START A NEW SEASON?"),
			"N asked something else over a live season")
		rig.press(rig.game.menus.shell.confirm.rect_for("confirm").get_center())
	assert_true(rig.game.menus.league_active(), "N did not open New League")
	rig.press_id("back")
	rig.game.menus.open_menu()
	assert_true(rig.game.menus.shell.key(KEY_L), "L was ignored on the menu")
	assert_true(rig.game.menus.league_active(), "L did not open Load League")
	rig.press_id("back")

func test_the_host_opens_a_save_by_slug_and_syncs() -> void:
	rig.game.menus.open_menu()
	assert_gte(LeagueSaveCatalog.list().size(), 1, "there is no save to open")
	var slug := _listed_save(LeagueSaveCatalog.list(), "ui-hub")
	rig.game.menus.league.open_save(slug)
	assert_true(rig.game.menus.league_active(), "the host did not open the save")
	rig.game.menus.league.sync(Transform2D.IDENTITY, 1.0, false)
	assert_true(rig.game.menus.league.is_open(), "syncing closed the league layer")
	rig.leave_season()
	assert_false(rig.game.menus.league_active(), "the league stayed open after MENU")

func test_pointer_motion_and_drag_are_not_clicks() -> void:
	rig.game.menus.open_menu()
	rig.open_new_league()
	var before := str(rig.screen().state.wizard["name"])
	var motion := InputEventMouseMotion.new()
	motion.position = Vector2(10, 10) * rig.game.menus.shell.ui_scale
	rig.game._input(motion)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(200, 200)
	rig.game._input(down)
	var drag := InputEventMouseMotion.new()
	drag.position = Vector2(320, 240)
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	rig.game._input(drag)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(320, 240)
	rig.game._input(up)
	assert_eq(str(rig.screen().state.wizard["name"]), before, "a drag clicked through to the wizard")
	rig.press_id("back")

func _open_system_load() -> void:
	rig.open_hub()
	rig.press_id("system")
	rig.press_id("sys:load")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "SYSTEM LOAD did not open the list")


func _listed_save(saves: Array, preferred: String) -> String:
	for raw in saves:
		if str((raw as Dictionary).get("slug", "")) == preferred:
			return preferred
	if saves.is_empty():
		return ""
	return str((saves[0] as Dictionary).get("slug", ""))


func _other_save(saves: Array, keep: String) -> String:
	for raw in saves:
		var slug := str((raw as Dictionary).get("slug", ""))
		if slug != "" and slug != keep:
			return slug
	if saves.is_empty():
		return ""
	return str((saves[0] as Dictionary).get("slug", ""))


func _clip_total() -> int:
	return int(PLDatabase.row("SELECT COUNT(*) AS n FROM goal_highlight;").get("n", 0))


func _first_clip_fixture() -> String:
	var row := PLDatabase.row(
		"SELECT fixture_id AS id FROM goal_highlight ORDER BY fixture_id, goal_index LIMIT 1;")
	return str(row.get("id", ""))


func _fewest_clip_fixture() -> String:
	var row := PLDatabase.row(
		"SELECT fixture_id AS id FROM goal_highlight GROUP BY fixture_id "
		+ "ORDER BY COUNT(*) ASC, fixture_id ASC LIMIT 1;")
	return str(row.get("id", ""))


func _ensure_full_clip(season: LeagueSeason) -> void:
	if season == null or season.save == null or season.record == null:
		return
	season.save.ensure_open()
	if _clip_total() > 0:
		return
	var fx := _clip_seed_fixture(season)
	if fx.is_empty():
		return
	var fixture := str(fx.get("id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	if fixture == "" or home == "" or away == "":
		return
	var home_goals := int(fx.get("home_goals", 0))
	var away_goals := int(fx.get("away_goals", 0))
	if str(fx.get("status", "")) != "played" or home_goals + away_goals <= 0:
		home_goals = 1
		away_goals = 0
		season.record.report.save_result(fixture, home_goals, away_goals, home, away)
	var events: Array = season.record.report.events(fixture)
	if _goal_event_count(events) == 0:
		var scorer := PLDatabase.row(
			"SELECT id, name FROM player WHERE club_id = ? ORDER BY id LIMIT 1;", [home])
		season.record.report.add_events([{
			"fixture_id": fixture, "minute": 20, "kind": "goal",
			"player_id": str(scorer.get("id", "")), "club_id": home,
			"detail": str(scorer.get("name", "")),
		}])
		events = season.record.report.events(fixture)
	LeagueHighlights.store_auto(season.record, int(season.rng.seed), fixture, events, home, away)


func _clip_seed_fixture(season: LeagueSeason) -> Dictionary:
	var fallback := {}
	for raw in season.record.fixtures.all():
		var row: Dictionary = raw
		if str(row.get("stage", "")) != "":
			continue
		if int(row.get("summary_only", 0)) == 1:
			continue
		if fallback.is_empty():
			fallback = row
		if str(row.get("status", "")) == "played" and int(row.get("home_goals", 0)) + int(row.get("away_goals", 0)) > 0:
			return row
	return fallback


func _goal_event_count(events: Array) -> int:
	var n := 0
	for raw in events:
		if str((raw as Dictionary).get("kind", "")) == "goal":
			n += 1
	return n


func test_delete_all_names_the_exact_count_and_cancel_changes_nothing() -> void:
	_open_system_load()
	var saves: Array = rig.screen().state.saves
	assert_gte(saves.size(), 1, "the load list is empty")
	var files: Array = []
	for row in saves:
		files.append(str(row["path"]))
	rig.press_id("delete:all")
	assert_true(rig.screen().delete.is_open(), "DELETE ALL SAVES did not ask")
	var sheet: ConfirmSheet = rig.screen().overlay.confirm
	assert_eq(sheet.title, "DELETE ALL SAVES?", "the bulk confirm title is wrong")
	var head := "Delete 1 save?" if saves.size() == 1 else "Delete all %d saves?" % saves.size()
	assert_eq(sheet.body, head + " Your open season will also be closed. This cannot be undone.",
		"the bulk confirm body is wrong")
	rig.press(rig.screen().delete.rect_for("no").get_center())
	assert_false(rig.screen().delete.is_open(), "CANCEL left the dialog open")
	assert_not_null(rig.screen().season, "CANCEL closed the open season")
	assert_eq(rig.screen().state.saves.size(), saves.size(), "CANCEL dropped a save")
	for file in files:
		assert_true(FileAccess.file_exists(str(file)), "CANCEL deleted a save file")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "CANCEL left the load list")


func test_delete_all_confirm_unloads_the_open_season_and_empties_the_list() -> void:
	var pristine := FileAccess.get_file_as_bytes(rig.SAVE_DIR.path_join(TestSeasonMint.PRISTINE))
	_open_system_load()
	var saves: Array = rig.screen().state.saves
	assert_gte(saves.size(), 1, "the load list is empty")
	var files: Array = []
	for row in saves:
		files.append(str(row["path"]))
	rig.press_id("delete:all")
	assert_true(rig.screen().delete.is_open(), "DELETE ALL SAVES did not ask")
	rig.press(rig.screen().delete.rect_for("yes").get_center())
	assert_false(rig.screen().delete.is_open(), "DELETE ALL left the dialog open")
	assert_null(rig.screen().season, "DELETE ALL kept the open season")
	assert_null(LeagueSeason.active, "DELETE ALL kept the season active")
	assert_true(rig.screen().state.saves.is_empty(), "DELETE ALL kept a save in the list")
	assert_true(LeagueSaveCatalog.list().is_empty(), "DELETE ALL left a save on disk")
	assert_eq(str(rig.screen().state.load_error), "", "DELETE ALL kept a load error")
	for file in files:
		assert_false(FileAccess.file_exists(str(file)), "DELETE ALL left %s on disk" % file)
	assert_true(FileAccess.file_exists(rig.SAVE_DIR.path_join(TestScratch.LIVE)),
		"DELETE ALL deleted a non-save file")
	var has_button := false
	for item in rig.screen().buttons:
		if str(item["id"]) == "delete:all":
			has_button = true
	assert_false(has_button, "DELETE ALL SAVES stayed after the list emptied")
	var note := false
	for row in rig.screen().sheets.load_sheet.board.extras:
		if str(row.get("label", "")).begins_with("No saves yet"):
			note = true
	assert_true(note, "DELETE ALL hid the empty state note")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "DELETE ALL left Load League")
	assert_true(rig.screen().nav.is_empty(), "DELETE ALL kept the SYSTEM page history")
	rig.press_id("back")
	assert_true(rig.game.menus.active(), "Back from the emptied list did not close to the menu")
	assert_false(rig.game.menus.shell.has_season, "the menu still offers RESUME SEASON")
	var out := FileAccess.open(rig.SAVE_DIR.path_join(TestSeasonMint.PRISTINE), FileAccess.WRITE)
	out.store_buffer(pristine)
	out.close()


func test_deleting_the_active_save_returns_to_the_list() -> void:


	if LeagueSeason.active == null:
		rig.game.menus.open_menu()
		rig.press(rig.door("load_league").get_center())
		rig.press_id("open:" + str(rig.screen().state.saves[0]["slug"]))
	var season := LeagueSeason.active
	assert_not_null(season, "no season is active to delete")
	var slug := str(season.save.slug)
	rig.game.menus.open_menu()
	rig.press(rig.door("load_league").get_center())
	rig.press_id("delete:" + slug)
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "the delete question left the list")
	rig.press(rig.screen().delete.rect_for("yes").get_center())
	assert_null(LeagueSeason.active, "the deleted season stayed active")
	assert_null(rig.screen().season, "the screen kept a deleted season")
	assert_eq(rig.screen().mode, LeagueModes.MODE_LOAD, "the delete did not stay on the list")
	rig.press_id("back")
	assert_true(rig.game.menus.active(), "Back from the load list did not reach the menu")
