extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_system_109")
var CACHE_DIR := TestScratch.dir("cache_test_system_109")
var PREFS := TestScratch.file("test_league_system_109.cfg")
const SEED := 7

var game = null
var open_ready := false

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("_system_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the system pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	open_ready = true
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.shell.prefs_path = PREFS
	game.menus.open_menu()

func after_all() -> void:
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
		game.queue_free()
	LeagueSeason.active = null
	LeagueSave.close()
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func screen():
	return game.menus.league.screen


func press(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p * game.menus.shell.ui_scale
		game._input(ev)

func press_id(id: String) -> void:
	for item in screen().buttons:
		if str(item["id"]) == id:
			press((item["rect"] as Rect2).get_center())
			return
	if PANEL_DOORS.has(id):
		_press_panel_row(str(PANEL_DOORS[id]))
		return
	assert_true(false, "no button %s on screen %s" % [id, screen().mode])


const PANEL_DOORS := {
	"system": "nav:system", "table": "nav:table", "calendar": "nav:calendar",
	"stats": "nav:stats", "interest": "nav:interest", "podium": "stats:podium",
}

func _press_panel_row(id: String) -> void:
	var panel: LeaguePanel = screen().panel
	panel.open()
	panel.settle()
	screen().refresh()
	var list: Array = panel.items()
	for i in range(list.size()):
		if str(list[i]["id"]) == id:
			press(panel.item_rect(screen().design_vp(), i).get_center())
			panel.settle()
			return
	for item in screen().buttons:
		if str(item["id"]) == id:
			press((item["rect"] as Rect2).get_center())
			panel.settle()
			return
	assert_true(false, "no panel door %s" % id)


func _season(name: String) -> LeagueSeason:
	assert_true(open_ready, "the system pristine was never minted")
	var previous: LeagueSeason = LeagueSeason.active
	var slug := LeagueSaveCatalog.slugify(name)
	var season := TestSeasonMint.restore(SAVE_DIR, slug, TestSeasonMint.PRISTINE, previous)
	assert_not_null(season, "could not restore %s: %s" % [name, LeagueSave.last_error])
	season.save.put_meta("name", name.strip_edges())
	game.menus.league.show_season(season)
	return season


func _system(season: LeagueSeason) -> void:
	game.menus.league.show_season(season)
	press_id("system")
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "the hub's fourth door did not open System")

func test_the_hub_opens_the_system_sheet_and_back_returns() -> void:
	var season := _season("System Door")
	press_id("system")
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "the hub door did not open the System sheet")
	var rows: Array = []
	for item in screen().buttons:
		if str(item["kind"]) == "row":
			rows.append(str(item["id"]))
	assert_eq(rows, ["sys:quick", "sys:save", "sys:load", "sys:menu", "sys:quit", "sys:advance"],
		"the System sheet is missing an action")
	press_id("back")
	assert_eq(screen().mode, LeagueScreen.MODE_HUB, "BACK did not return to the hub")
	assert_not_null(LeagueSeason.active, "BACK out of System unloaded the season")
	_leave()

func test_quick_save_stamps_the_save_and_acknowledges_on_the_sheet() -> void:
	var season := _season("Quick Saved")
	_system(season)
	press_id("sys:quick")
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "Quick Save left the sheet")
	assert_true(str(screen().state.sys["status"]).begins_with("SAVED"),
		"Quick Save gave no acknowledgement")
	var saved_at := str(season.save.read_meta().get("saved_at", ""))
	assert_true(saved_at != "", "Quick Save did not stamp the save")
	assert_eq(LeagueSave.current.slug, season.save.slug, "Quick Save moved the live save")
	_leave()

func test_save_as_takes_a_typed_name_and_writes_a_copy() -> void:
	var season := _season("Named Origin")
	_system(season)
	press_id("sys:save")
	assert_true(bool(screen().state.sys["naming"]), "SAVE AS did not open the name field")
	screen().key(KEY_BACKSPACE)
	screen().key(KEY_BACKSPACE)
	screen().key(KEY_BACKSPACE)
	screen().key(KEY_BACKSPACE)
	screen().key(KEY_C)
	screen().key(KEY_O)
	screen().key(KEY_P)
	screen().key(KEY_Y)
	assert_eq(str(screen().state.sys["name"]), "Named Origin COPY",
		"the name field did not take the typing")
	press_id("sys:commit")
	assert_false(bool(screen().state.sys["naming"]), "SAVE AS left the name field open")
	assert_true(str(screen().state.sys["status"]).begins_with("SAVED AS"),
		"SAVE AS gave no acknowledgement")
	var slugs: Array = []
	for entry in LeagueSaveCatalog.list():
		slugs.append(str(entry["slug"]))
	assert_true(slugs.has("named-origin-copy"), "the copy is not in the load list")
	assert_eq(season.save.slug, "named-origin", "SAVE AS moved play onto the copy")
	assert_eq(screen().season.save.slug, "named-origin", "the sheet followed the copy")
	_leave()

func test_save_as_writes_the_default_name_without_a_keyboard() -> void:
	var season := _season("No Keyboard")
	_system(season)
	press_id("sys:save")
	press_id("sys:commit")
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "SAVE AS left the sheet")
	var slugs: Array = []
	for entry in LeagueSaveCatalog.list():
		slugs.append(str(entry["slug"]))
	assert_true(slugs.has("no-keyboard-copy"), "the default name did not write a copy")
	assert_eq(screen().season.save.slug, "no-keyboard", "the season followed its copy")
	_leave()


func test_load_unloads_the_previous_season_first() -> void:
	var first := _season("Swap A")
	first.advance()
	var first_date := str(first.state()["date"])
	var first_slug := str(first.save.slug)
	var second := _season("Swap B")
	var second_slug := str(second.save.slug)
	game.menus.league.show_season(LeagueSeason.open(first_slug))
	press_id("table")
	assert_eq(screen().mode, LeagueScreen.MODE_TABLE, "the table did not open")
	press_id("back")
	press_id("system")
	press_id("sys:load")
	assert_eq(screen().mode, LeagueScreen.MODE_LOAD, "LOAD did not open the load list")
	press_id("open:" + second_slug)
	assert_eq(screen().mode, LeagueScreen.MODE_HUB, "opening a save did not land on its hub")
	assert_eq(LeagueSeason.active.save.slug, second_slug, "the loaded save is not active")
	assert_eq(screen().season.save.slug, second_slug, "the screen kept the old season")
	assert_eq(PLDatabase.current_path(), LeagueSave.current.path,
		"the connection is not on the loaded save")
	assert_eq(LeagueSave.current.slug, second_slug, "the old save is still the live one")
	assert_true((screen().state.report as Dictionary).is_empty(), "the old report survived the load")
	assert_true((screen().state.roundup as Array).is_empty(), "the old roundup survived the load")
	assert_eq(screen().book.table.order.key, "", "the old table pose survived the load")
	assert_ne(str(LeagueSeason.active.state()["date"]), first_date,
		"the freshly loaded save already played the old one's matchdays")
	_leave()


func test_a_b_a_keeps_each_seasons_own_state() -> void:
	var a := _season("Cycle A")
	a.advance()
	var a_date := str(a.state()["date"])
	var a_matchday := int(a.state()["matchday"])
	var a_slug := str(a.save.slug)
	var b := _season("Cycle B")
	var b_slug := str(b.save.slug)
	assert_ne(str(b.state()["date"]), a_date, "the two seasons share a clock")
	game.menus.league.show_season(LeagueSeason.open(a_slug))
	for step in [b_slug, a_slug]:
		press_id("system")
		press_id("sys:load")
		press_id("open:" + str(step))
	assert_eq(LeagueSeason.active.save.slug, a_slug, "the round trip did not land on A")
	assert_eq(str(LeagueSeason.active.state()["date"]), a_date, "A lost its clock")
	assert_eq(int(LeagueSeason.active.state()["matchday"]), a_matchday, "A lost its gameweek")
	assert_eq(LeagueSave.current.slug, a_slug, "the connection is not on A")
	_leave()


func test_main_menu_returns_to_the_menu_and_keeps_the_session() -> void:
	var season := _season("Leaving")
	_system(season)
	press_id("sys:menu")
	assert_false(game.menus.league_active(), "Main Menu did not leave the league")
	assert_true(game.menus.active(), "Main Menu did not land on the menu")
	assert_not_null(LeagueSeason.active, "Main Menu dropped the session")
	assert_eq(LeagueSave.current.slug, season.save.slug, "Main Menu unbound the save")
	LeagueSystemActions.unload(screen())
	assert_null(LeagueSeason.active, "the unload kept the season")


func test_main_menu_offers_resume_season_over_a_loaded_session() -> void:
	var season := _season("Season Door")
	_system(season)
	press_id("sys:menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "Main Menu did not land on the menu")
	assert_true(game.menus.shell.has_season, "the menu did not know a season waits")
	var menu: MenuScreen = game.menus.shell.menu
	assert_gt(menu.rect_for("resume_season").size.x, 0.0, "the season-waiting menu has no resume door")
	assert_eq(MenuLayout.primary_id(bool(game.menus.shell.has_match),
		bool(game.menus.shell.has_season)), "resume_season",
		"a waiting season is not the gold door")
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter was not taken by the season-waiting menu")
	assert_true(game.menus.league_active(), "Enter did not reopen the season")
	assert_eq(screen().mode, LeagueScreen.MODE_HUB, "Resume Season did not reopen Today's Fixtures")
	assert_not_null(LeagueSeason.active, "Resume Season dropped the session")
	assert_eq(LeagueSave.current.slug, season.save.slug, "Resume Season rebound a different save")
	_leave()


func test_resume_season_reopens_the_podium_when_the_season_is_complete() -> void:
	var season := _season("Done Season")
	TestSeasonMint.mark_finished(season)
	game.menus.league.show_season(season, false)
	assert_eq(screen().mode, LeagueScreen.MODE_PODIUM, "a finished season did not open its podium")
	press_id("menu")
	assert_false(game.menus.league_active(), "the podium's Main Menu did not leave the season")
	assert_true(game.menus.shell.has_season, "the menu forgot the finished season")
	assert_true(game.menus.shell.key(KEY_ENTER), "Enter did not resume the finished season")
	assert_eq(screen().mode, LeagueScreen.MODE_PODIUM, "Resume Season reopened the wrong page")
	_leave()


func test_new_league_over_a_live_season_asks_once_then_opens_the_wizard() -> void:
	var season := _season("Before New")
	_system(season)
	press_id("sys:menu")
	assert_true(game.menus.shell.has_season, "the menu did not know a season waits")
	assert_true(game.menus.shell.key(KEY_N), "N was not taken by the season-waiting menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM, "New League skipped its confirm")
	assert_false(game.menus.league_active(), "the confirm left the wizard open behind it")
	assert_not_null(LeagueSeason.active, "the confirm dropped the season before the answer")
	var cancel: Vector2 = game.menus.shell.confirm.rect_for("cancel").get_center()
	_click(cancel)
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_MENU, "CANCEL did not return to the menu")
	assert_true(game.menus.shell.has_season, "CANCEL forgot the waiting season")
	assert_not_null(LeagueSeason.active, "CANCEL dropped the season")
	assert_true(game.menus.shell.key(KEY_N), "N did not raise the confirm again")
	_click(game.menus.shell.confirm.rect_for("confirm").get_center())
	assert_true(game.menus.league_active(), "confirming New League did not open the wizard")
	assert_eq(screen().mode, LeagueScreen.MODE_WIZARD, "the confirm did not land on the wizard")
	LeagueSystemActions.unload(screen())


func test_new_league_on_a_cold_start_skips_the_confirm() -> void:
	game.menus.open_menu()
	assert_false(game.menus.shell.has_season, "a cold start claims a waiting season")
	assert_true(game.menus.shell.key(KEY_N), "N was not taken on a cold-start menu")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_NONE, "a cold start raised a New League confirm")
	assert_true(game.menus.league_active(), "New League did not open the wizard")
	assert_eq(screen().mode, LeagueScreen.MODE_WIZARD, "a cold start's New League did not open the wizard")
	LeagueSystemActions.unload(screen())
	game.menus.open_menu()

func test_quit_asks_the_shell_to_confirm() -> void:
	var season := _season("Quitting")
	_system(season)
	press_id("sys:quit")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"Quit skipped the shell's confirmation")
	assert_not_null(LeagueSeason.active, "Quit unloaded the season before the confirm")
	game.menus.shell.nav.back_to_menu()
	LeagueSystemActions.leave(screen())
	assert_false(game.menus.league_active(), "the league stayed open")
	LeagueSystemActions.unload(screen())
	assert_null(LeagueSeason.active, "the unload kept the season")


func test_quit_from_the_system_sheet_raises_an_answerable_confirm() -> void:
	var season := _season("Confirm Cut")
	_system(season)
	press_id("sys:quit")
	assert_eq(game.menus.shell.screen, AppShell.SCREEN_CONFIRM,
		"Quit from the System sheet skipped the confirmation")
	assert_gt(game.menus.layer.layer, game.menus.league.layer.layer,
		"the quit confirmation is stacked under the season sheet")
	_key(KEY_ESCAPE)
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "Esc left the season sheet instead of the dialog")
	assert_false(game.menus.shell.active(), "Esc left the confirmation up")
	assert_not_null(LeagueSeason.active, "Esc dropped the season")
	assert_lte(game.menus.layer.layer, game.menus.league.layer.layer,
		"the shell stayed above the season sheet after the cancel")
	press_id("sys:quit")
	var vp: Vector2 = game.menus.shell.design_vp()
	_click(game.menus.shell.confirm.rect_for("cancel").get_center())
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM, "CANCEL left the season sheet instead of the dialog")
	assert_not_null(LeagueSeason.active, "CANCEL dropped the season")
	_leave()

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)

func _click(at: Vector2) -> void:
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = at * game.menus.shell.ui_scale
		game._input(ev)

func test_back_from_the_load_list_returns_to_the_system_sheet() -> void:
	var season := _season("Load Back")
	_system(season)
	press_id("sys:load")
	press_id("back")
	assert_eq(screen().mode, LeagueScreen.MODE_SYSTEM,
		"BACK from a load list opened over the season did not return to System")
	press_id("back")
	assert_eq(screen().mode, LeagueScreen.MODE_HUB, "BACK from System did not return to the hub")
	_leave()


func _leave() -> void:
	if screen().mode == LeagueScreen.MODE_SYSTEM:
		press_id("sys:menu")
	elif game.menus.league_active():
		press_id("system")
		press_id("sys:menu")

	LeagueSystemActions.unload(screen())
	assert_null(LeagueSeason.active, "a case left a season in memory")

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		DirAccess.make_dir_recursive_absolute(folder)
		for name in DirAccess.get_files_at(folder):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(name)))
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
