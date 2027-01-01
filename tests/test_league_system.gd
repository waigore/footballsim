extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_system_109")
var CACHE_DIR := TestScratch.dir("cache_test_system_109")
var PREFS := TestScratch.file("test_league_system_109.cfg")
const SEED := 7
const DETAIL_PRISTINE := "_detail_pristine.sqlite"

var game = null
var open_ready := false

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("_system_pristine", "generated", "", SEED)
	assert_not_null(built, "the system pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
	var detail = LeagueSeason.create("_detail_ui_pristine", "generated", "", SEED, ["PL", "LL"])
	assert_not_null(detail, "the detail UI pristine was not created")
	PLDatabase.execute(
		"UPDATE save_competition SET detail = 'fast' WHERE competition_id = 'LL';")
	detail.save.reload()
	TestSeasonMint.snapshot(detail, SAVE_DIR, DETAIL_PRISTINE)
	detail.close()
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
	PLDatabase.invalidate_caches()

func screen():
	return game.menus.league.screen


func press(p: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p * game.menus.shell.ui_scale
		game._input(ev)
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())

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
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "the hub's fourth door did not open System")

func test_the_hub_opens_the_system_sheet_and_back_returns() -> void:
	var season := _season("System Door")
	press_id("system")
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "the hub door did not open the System sheet")
	var rows: Array = []
	for item in screen().buttons:
		if str(item["kind"]) == "row":
			rows.append(str(item["id"]))
	assert_eq(rows, ["sys:detail", "sys:quick", "sys:save", "sys:load", "sys:menu", "sys:quit"],
		"the System sheet is missing an action")
	press_id("back")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "BACK did not return to the hub")
	assert_not_null(LeagueSeason.active, "BACK out of System unloaded the season")
	_leave()

func test_quick_save_stamps_the_save_and_acknowledges_on_the_sheet() -> void:
	var season := _season("Quick Saved")
	_system(season)
	press_id("sys:quick")
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "Quick Save left the sheet")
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
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "SAVE AS left the sheet")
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
	assert_eq(screen().mode, LeagueModes.MODE_TABLE, "the table did not open")
	press_id("back")
	press_id("system")
	press_id("sys:load")
	assert_eq(screen().mode, LeagueModes.MODE_LOAD, "LOAD did not open the load list")
	press_id("open:" + second_slug)
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "opening a save did not land on its hub")
	assert_eq(LeagueSeason.active.save.slug, second_slug, "the loaded save is not active")
	assert_eq(screen().season.save.slug, second_slug, "the screen kept the old season")
	assert_eq(PLDatabase.current_path(), LeagueSave.current.path,
		"the connection is not on the loaded save")
	assert_eq(LeagueSave.current.slug, second_slug, "the old save is still the live one")
	assert_true((screen().state.report as Dictionary).is_empty(), "the old report survived the load")
	assert_true((screen().state.roundup as Array).is_empty(), "the old roundup survived the load")
	assert_eq(screen().sheets.book.table.order.key, "", "the old table pose survived the load")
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
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "Esc left the season sheet instead of the dialog")
	assert_false(game.menus.shell.active(), "Esc left the confirmation up")
	assert_not_null(LeagueSeason.active, "Esc dropped the season")
	assert_lte(game.menus.layer.layer, game.menus.league.layer.layer,
		"the shell stayed above the season sheet after the cancel")
	press_id("sys:quit")
	var vp: Vector2 = game.menus.shell.design_vp()
	_click(game.menus.shell.confirm.rect_for("cancel").get_center())
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM, "CANCEL left the season sheet instead of the dialog")
	assert_not_null(LeagueSeason.active, "CANCEL dropped the season")
	_leave()

func _key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)
	LeagueBusy.tick(screen())
	LeagueBusy.run_to_end(screen())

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
	assert_eq(screen().mode, LeagueModes.MODE_SYSTEM,
		"BACK from a load list opened over the season did not return to System")
	press_id("back")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "BACK from System did not return to the hub")
	_leave()


func _detail_season(name: String) -> LeagueSeason:
	assert_true(open_ready, "the detail pristine was never minted")
	var previous: LeagueSeason = LeagueSeason.active
	var slug := LeagueSaveCatalog.slugify("detail-" + name)
	var season := TestSeasonMint.restore(SAVE_DIR, slug, DETAIL_PRISTINE, previous)
	assert_not_null(season, "could not restore %s: %s" % [name, LeagueSave.last_error])
	season.save.put_meta("name", name.strip_edges())
	game.menus.league.show_season(season)
	return season


func _nation(nations: Array, country: String) -> Dictionary:
	for raw in nations:
		if str((raw as Dictionary).get("country", "")) == country:
			return raw
	return {}


func _nation_title(items: Array, country: String) -> Dictionary:
	for raw in items:
		var item: Dictionary = raw
		if str(item.get("kind", "")) == "nation" and str(item.get("country", "")) == country:
			return item
	return {}


func _row_item(items: Array, id: String) -> Dictionary:
	for raw in items:
		if str((raw as Dictionary).get("id", "")) == id:
			return raw
	return {}


func test_simulation_detail_queues_cancels_locks_and_shows_locks() -> void:
	var restored = _detail_season("detail_flow")
	var scr: Control = screen()
	assert_true(LeagueDetailDoors.open(scr), "the detail screen did not open")
	assert_eq(scr.mode, LeagueModes.MODE_DETAIL, "the detail screen did not open")
	var view: Dictionary = scr.current_view()
	assert_eq(int(view["pending_count"]), 0, "a fresh save had pending detail")
	var regions: Array = view["regions"]
	assert_eq(regions.size(), 1, "the Europe-only save drew another region")
	var europe: Dictionary = regions[0]
	assert_true(bool(europe["expanded"]), "a region with a Full nation started collapsed")
	var england := _nation(europe["nations"], "England")
	var spain := _nation(europe["nations"], "Spain")
	assert_eq(str(england["badge"]), "FULL", "the Full nation lost its badge")
	assert_eq(str(spain["badge"]), "FAST", "the Fast nation lost its badge")
	scr.click("detail:floor:Spain")
	view = scr.current_view()
	assert_eq(str(view["floor_open"]), "Spain", "the Spain floor list did not open")
	var lights: Array = []
	for item in scr.buttons:
		lights.append(str(item.get("id", "")))
	assert_true(lights.has("wpick:Spain:LL"), "the floor list did not offer La Liga")
	scr.click("wpick:Spain:LL")
	assert_eq(restored.save.pending_detail_of("LL"), "full", "the Spain pick did not queue")
	view = scr.current_view()
	assert_eq(int(view["pending_count"]), 1, "the queued pick is not counted")
	assert_true(str(view["pending_summary"]).contains("Queued: Spain"),
		"the queued line lost Spain")
	assert_true(str(view["pending_summary"]).contains("FULL"),
		"the queued line lost its target detail")
	assert_true(str(_nation(view["regions"][0]["nations"], "Spain")["badge"]).begins_with("→ FULL"),
		"the Spain badge lost its target")
	var items: Array = scr.sheets.detail.layout(scr.design_vp(), view)
	assert_false(_row_item(items, "detail:cancel:Spain").is_empty(),
		"the pending nation lost its CANCEL chip")
	scr.click("detail:cancel:Spain")
	assert_eq(restored.save.pending_detail_of("LL"), "", "CANCEL did not clear the queued pick")
	assert_eq(int(scr.current_view()["pending_count"]), 0, "CANCEL left a pending count")
	scr.click("detail:floor:England")
	scr.click("wpick:England:")
	view = scr.current_view()
	assert_eq(str(view["error"]), SimulationDetail.LAST_FULL_REASON,
		"dropping the last Full league gave no reason")
	assert_eq(restored.save.pending_detail_of("PL"), "",
		"a rejected downgrade wrote a pending switch")
	restored.save.put_meta(CustomClubLoadCheck.META_KEY,
		JSON.stringify([{"slot_id": "ENG-ARS1", "club_name": "Redbridge FC"}]))
	scr.refresh()
	view = scr.current_view()
	var locked := _nation(view["regions"][0]["nations"], "England")
	assert_eq(str(locked["badge"]), "LOCKED · FULL", "a custom-club nation lost its lock badge")
	assert_eq(str(locked["lock_reason"]), "Locked to Full: hosts custom club Redbridge FC",
		"the custom-club lock lost its reason")
	restored.save.put_meta(CustomClubLoadCheck.META_KEY, "[]")
	scr.refresh()
	scr.click("back")
	LeagueBusy.run_to_end(scr)
	assert_eq(scr.mode, LeagueModes.MODE_HUB, "BACK did not return to the hub")
	_leave()


func test_system_row_shows_queued_count_and_cancel_all() -> void:
	var restored = _detail_season("system_entry")
	var scr: Control = screen()
	LeagueSystemActions.open(scr)
	var row := _row_item(scr.buttons, "sys:detail")
	assert_false(row.is_empty(), "SYSTEM lost the SIMULATION DETAIL row")
	assert_true(str(row.get("hint", "")).contains(
		"switch leagues between Full and Fast at next season boundary"),
		"the detail row lost its hint")
	var queued := SimulationDetail.queue_nation_floor(restored.save, "Spain", "LL")
	assert_true(bool(queued.get("ok", false)), "the API could not queue Spain")
	scr.refresh()
	row = _row_item(scr.buttons, "sys:detail")
	assert_true(str(row.get("hint", "")).contains("· 1 queued"),
		"the SYSTEM row lost its queued count")
	scr.click("sys:detail")
	assert_eq(scr.mode, LeagueModes.MODE_DETAIL, "the SYSTEM row did not open detail")
	var items: Array = scr.sheets.detail.layout(scr.design_vp(), scr.current_view())
	var cancel_all := _row_item(items, "detail:cancelall")
	assert_false(bool(cancel_all.get("disabled", true)),
		"CANCEL ALL stayed disabled with a queued switch")
	scr.click("detail:cancelall")
	assert_eq(int(scr.current_view()["pending_count"]), 0,
		"CANCEL ALL did not clear the queue")
	scr.click("back")
	LeagueBusy.run_to_end(scr)
	assert_eq(scr.mode, LeagueModes.MODE_SYSTEM, "BACK did not return to SYSTEM")
	_leave()


func test_detail_region_fold_and_floor_keyboard() -> void:
	var restored = _detail_season("detail_keys")
	var scr: Control = screen()
	LeagueDetailDoors.open(scr)
	scr.click("detail:fold:europe")
	assert_false(bool(scr.current_view()["regions"][0]["expanded"]),
		"fold did not collapse Europe")
	scr.click("detail:fold:europe")
	assert_true(bool(scr.current_view()["regions"][0]["expanded"]),
		"fold did not reopen Europe")
	scr.click("detail:floor:Spain")
	var list: FloorList = scr.pinned.list
	assert_not_null(list, "the floor list overlay did not mount")
	assert_true(list.visible, "the floor list stayed hidden")
	assert_true(scr.key(KEY_DOWN), "Down was not claimed by the open floor list")
	assert_true(scr.key(KEY_ENTER), "Enter was not claimed by the open floor list")
	assert_eq(restored.save.pending_detail_of("LL"), "full",
		"keyboard pick did not queue La Liga")
	scr.click("detail:floor:Spain")
	assert_true(scr.key(KEY_ESCAPE), "Esc was not claimed by the open floor list")
	assert_eq(str(scr.current_view()["floor_open"]), "",
		"Esc did not close the floor list")
	scr.click("back")
	LeagueBusy.run_to_end(scr)
	assert_eq(scr.mode, LeagueModes.MODE_HUB, "BACK did not return to the hub")
	_leave()


func test_detail_nation_cards_carry_flags_and_drop_to_codes_when_narrow() -> void:
	_detail_season("detail_nation_label")
	var scr: Control = screen()
	assert_true(LeagueDetailDoors.open(scr), "the detail screen did not open")
	var view: Dictionary = scr.current_view()
	var items: Array = scr.sheets.detail.layout(scr.design_vp(), view)
	var england := _nation_title(items, "England")
	assert_false(england.is_empty(), "the detail card lost its nation title")
	assert_eq(str(england.get("label", "")), "ENGLAND", "a wide detail card lost its full name")
	assert_false(bool(england.get("compact", true)), "a wide detail card dropped to its code")
	assert_not_null(england.get("flag"), "a wide detail card lost its flag")
	var floor_item := _row_item(items, "detail:floor:England")
	assert_false(floor_item.has("flag"), "the detail floor select kept its own flag")
	var compact_items: Array = scr.sheets.detail.layout(Vector2(411, 914), view)
	var compact := _nation_title(compact_items, "England")
	assert_eq(str(compact.get("label", "")), "ENG", "a narrow detail card lost its code")
	assert_true(bool(compact.get("compact", false)),
		"a narrow detail card was not marked compact")
	assert_not_null(compact.get("flag"), "a narrow detail card lost its flag")
	scr.click("back")
	LeagueBusy.run_to_end(scr)
	assert_eq(scr.mode, LeagueModes.MODE_HUB, "BACK did not return to the hub")
	_leave()


func _leave() -> void:
	if screen().mode == LeagueModes.MODE_SYSTEM:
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
