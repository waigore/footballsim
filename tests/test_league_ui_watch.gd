extends TestLeagueUiCase


func scratch_tag() -> String:
	return "watch"


func test_continue_opens_the_pending_watch() -> void:
	var plan := _matchday_hub()
	var held := str(plan[0]["id"])
	if int(plan[0]["watched"]) != 1:
		press_id("toggle:" + held)
	press_id("continue")
	assert_false(game.paused, "Continue did not open the watched match")
	assert_eq(str(game.home_id), str(plan[0]["home_club_id"]), "Continue opened another fixture")
	assert_eq(season().watching_fixture, held, "the season is not waiting for that watch")
	game.engine.score[0] = 2
	game.engine.score[1] = 1
	game.engine.phase = "full_time"
	game._process(0.016)

	assert_true(game.menus.league_holding(), "Continue's watch skipped its full-time card")
	press(Vector2(400.0, 200.0))
	assert_true(game.menus.league_active(), "the hub did not come back after the card")
	var stored := season().report(held)
	assert_true(bool(stored["played"]), "Continue's watch was not saved")
	assert_eq(int((stored["score"] as Array)[0]), 2, "the watched score was not stored")


func test_leaving_a_watch_early_finishes_and_saves_it() -> void:
	assert_false(game.menus.league.watch.leave(), "a season with nothing watched left the viewer")
	var plan := _matchday_hub()
	var held := str(plan[0]["id"])
	if int(plan[0]["watched"]) != 1:
		press_id("toggle:" + held)
	press_id("continue")
	assert_false(game.paused, "Continue did not open the watched match")


	game.engine.half = 2
	game.engine.clock = 5399.9
	game.engine.added[1] = 0.0
	game.engine.score[0] = 1
	game.menus.open_menu()
	assert_true(game.menus.league_active(), "MENU left the season")
	assert_eq(screen().mode, MODE_HUB, "MENU did not land on the hub")
	assert_true(bool(screen().current_view().get("settling", false)), "the hub hides the finishing match")
	assert_true(game.menus.league.watch.settling(), "the host is not finishing the match")

	screen().body._process(0.016)
	for i in range(60):
		if not game.menus.league.watch.settling():
			break
		game.menus.league.watch.tick()
	assert_false(game.menus.league.watch.settling(), "the match never finished")
	assert_true(game.menus.league_active(), "the hub did not stay up for the result")
	var stored := season().report(held)
	assert_true(bool(stored["played"]), "the left-behind watch was not saved")
	assert_eq(int((stored["score"] as Array)[0]), int(game.engine.score[0]),
		"the saved score is not the engine's")
	assert_false(bool(screen().current_view().get("settling", false)), "the hub still says finishing")
	_leave_season()


func test_a_leftover_watch_finishes_behind_the_main_menu() -> void:
	var plan := _matchday_hub()
	var held := str(plan[0]["id"])
	if int(plan[0]["watched"]) != 1:
		press_id("toggle:" + held)
	press_id("continue")
	assert_false(game.paused, "Continue did not open the watched match")
	game.engine.half = 2
	game.engine.clock = 5399.9
	game.engine.added[1] = 0.0
	game.engine.score[0] = 1
	game.menus.open_menu()
	_leave_season()
	assert_true(game.menus.shell.active(), "the hub's MENU did not reach the main menu")
	assert_false(bool(game.menus.league.layer.visible), "the hub stayed over the menu")
	for i in range(60):
		if not game.menus.league.watch.settling():
			break
		game.menus.league.watch.tick()
	assert_false(game.menus.league.watch.settling(), "the leftover match never finished")
	assert_true(bool(season().report(held)["played"]), "the result was lost behind the menu")
	assert_false(bool(game.menus.league.layer.visible), "the hub popped over the main menu")
	game.menus.shell.nav.close()

func test_a_leftover_watch_shows_live_and_reopens_the_match() -> void:
	var plan := _matchday_hub()
	var held := str(plan[0]["id"])
	if int(plan[0]["watched"]) != 1:
		press_id("toggle:" + held)
	press_id("continue")
	assert_false(game.paused, "Continue did not open the watched match")
	game.engine.half = 2
	game.engine.clock = 5399.9
	game.engine.added[1] = 0.0
	key(KEY_M)
	assert_true(game.menus.league_active(), "MENU left the season")
	assert_true(game.menus.league.watch.settling(), "the host is not finishing the match")
	var row := {}
	for fx in screen().current_view()["plan"]:
		if str(fx["id"]) == held:
			row = fx
	assert_true(bool(row.get("live", false)), "the watched row is not marked live")
	var live_door := ""
	for item in screen().buttons:
		if str(item["id"]) == "toggle:" + held:
			live_door = str(item["id"])
	assert_eq(live_door, "toggle:" + held, "the live chip offers no way back")
	press_id("toggle:" + held)
	assert_false(game.menus.league_active(), "the live chip did not leave the hub")
	assert_false(season().finishing, "the chip left the season finishing")
	key(KEY_M)
	assert_true(game.menus.league.watch.settling(), "the second MENU did not settle the watch")
	press_id("fixture:" + held)
	assert_false(game.menus.league_active(), "the live row did not leave the hub")
	assert_false(game.paused, "the resumed match stayed paused")
	assert_false(season().finishing, "the season still believes it is finishing")
	assert_eq(season().watching_fixture, held, "the resumed watch lost its fixture")
	assert_false(game.menus.league.watch.settling(), "the watch kept fast-forwarding the match")
	game.engine.score[0] = 1
	game.engine.phase = "full_time"
	game._process(0.016)
	assert_true(bool(season().report(held)["played"]), "the resumed match was not saved")
	assert_eq(season().watching_fixture, "", "the watch was not cleared at full time")
	key(KEY_SPACE)
	assert_true(game.menus.league_active(), "the full-time card did not hand the hub back")
	_leave_season()

func test_a_new_match_drops_a_leftover_watch() -> void:
	var plan := _matchday_hub()
	var held := str(plan[0]["id"])
	press_id("toggle:" + held)
	press_id("continue")
	assert_false(game.paused, "Continue did not open the watched match")
	assert_true(game.menus.league.watch.leave(), "the viewer did not hand the season back")
	assert_false(game.menus.league.watch.leave(), "the leftover match left twice")
	game.menus.league.detach_season()
	assert_false(game.menus.league.watch.settling(), "the leftover match outlived its season")
	assert_null(game.menus.league.season, "the host kept the season a friendly took")
	assert_null(season(), "the season stayed bound to the cached seed")
	game.paused = true
