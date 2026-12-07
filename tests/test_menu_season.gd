extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_menu_season_issue805")
var CACHE_DIR := TestScratch.dir("cache_test_menu_season_issue805")
var PREFS := TestScratch.file("test_menu_season_issue805.cfg")
const SEED := 805
const SLUG := "menu-season"

var game = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_menu_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the menu season pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	var minted := TestSeasonMint.restore(SAVE_DIR, SLUG)
	assert_not_null(minted, "the menu season save was not minted")
	minted.close()
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.shell.prefs_path = PREFS
	game.menus.restore_hud()
	game.menus.open_menu()


func after_all() -> void:
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
		game.queue_free()
	LeagueSeason.active = null
	LeagueSave.close()
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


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


func test_a_cold_start_keeps_the_five_door_menu() -> void:
	assert_eq(MenuLayout.door_ids(false, false).size(), 5, "a cold start changed its door count")
	assert_eq(MenuLayout.primary_id(false, false), "start", "a cold start lost Start Sim's gold")
	assert_eq(door("resume_season").size.x, 0.0, "a cold-start menu offered a resume door")
	assert_gt(door("start").size.x, 0.0, "the start door is missing")
	assert_false(MenuLayout.footer_hint(false, false).contains("RESUME"), "a cold start named a resume door")


func test_a_loaded_season_adds_the_resume_door() -> void:
	load_season()
	assert_true(game.menus.shell.has_season, "the shell does not know a season waits")
	var ids := MenuLayout.door_ids(false, true)
	assert_eq(str(ids[0]), "resume_season", "Resume Season is not the leading door")
	assert_eq(ids.size(), 6, "a season-waiting menu lost a door")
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
	assert_true(MenuLayout.footer_hint(false, false, true).begins_with("ENTER  RESUME SEASON"),
		"the footer names the wrong door: %s" % MenuLayout.footer_hint(false, false, true))
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter was not taken by the menu")
	assert_false(game.menus.shell.visible, "Enter left the menu over the season")
	assert_true(game.menus.league.is_open(), "Enter did not reopen the season")
	assert_eq(game.menus.league.screen.mode, LeagueScreen.MODE_HUB, "Enter did not land on the hub")
	assert_false(game.select_open, "Enter opened the fixture picker instead")


func test_a_waiting_match_keeps_gold_and_the_season_sits_one_row_under() -> void:
	load_season()
	game.match_started = true
	game.menus.open_menu()
	var ids := MenuLayout.door_ids(true, true)
	assert_eq(ids.size(), 7, "a match and a season lost a door")
	assert_eq(str(ids[0]), "resume", "a waiting match lost its gold door")
	assert_eq(str(ids[1]), "resume_season", "Resume Season is not one row under Resume Match")
	assert_eq(MenuLayout.primary_id(true, true), "resume", "the match lost the gold door to the season")
	assert_eq(str(MenuLayout.door_hints(true, true)["resume"]), "ENTER", "Resume Match lost Enter")
	assert_eq(str(MenuLayout.door_hints(true, true)["resume_season"]), "R", "Resume Season has no key")
	assert_true(MenuLayout.footer_hint(true, false, true).begins_with("ENTER  RESUME MATCH"),
		"the footer named the season over the match")
	var menu_doors := MenuLayout.door_rects(vp(), true, true)
	var first: Rect2 = menu_doors[0]["rect"]
	var second: Rect2 = menu_doors[1]["rect"]
	assert_false(first.intersects(second), "Resume Season overlaps Resume Match")
	assert_true(game.menus.shell.key(KEY_R), "R was not taken by the menu")
	assert_true(game.menus.league.is_open(), "R did not reopen the season")
	assert_false(game.menus.shell.visible, "R left the menu over the season")
	game.match_started = false


func test_seven_doors_stay_on_every_handset() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	for size in [Vector2(1600, 900), Vector2(1280, 800), Vector2(1024, 600),
			Vector2(913, 411), Vector2(800, 480), Vector2(640, 360), Vector2(640, 300),
			Vector2(411, 914), Vector2(375, 812)]:
		var sheet := MenuLayout.layout(size, true, true, bold)
		var doors: Array = sheet["doors"]
		assert_eq(doors.size(), 7, "a door went missing at %s" % size)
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
			var foot: float = MenuLayout.TAGLINE_FOOT if bool(title["tagline"]) else 0.0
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
	assert_eq(game.menus.league.screen.mode, LeagueScreen.MODE_WIZARD, "Confirm did not land on the wizard")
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
	assert_eq(game.menus.league.screen.mode, LeagueScreen.MODE_WIZARD,
		"ENTER did not land on the wizard")


func test_start_sim_still_detaches_the_waiting_season() -> void:
	load_season()
	press("start")
	assert_true(game.select_open, "Start Sim did not open fixture setup")
	assert_true(game.menus.league.season == null, "Start Sim kept the old season loaded")
	game._close_select()
	game.menus.open_menu()
	assert_eq(door("resume_season").size.x, 0.0, "the resume door outlived the detached season")
	assert_gt(door("start").size.x, 0.0, "Start Sim left the menu")
