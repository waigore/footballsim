extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_surface")
var CACHE_DIR := TestScratch.dir("cache_test_league_surface")
const SEED := 411
const TEXT_SAVE_DIR := "user://saves_test_league_surface_fields"
const TEXT_CACHE_DIR := "user://cache_test_league_surface_fields"
const PANEL_DOORS := {"system": "nav:system", "interest": "nav:interest",
	"table": "nav:table", "calendar": "nav:calendar", "stats": "nav:stats"}
const PRISTINE := "_pristine.sqlite"

var season: LeagueSeason = null
var opened: Array = []
var screen: LeagueScreen = null
var asked: Array = []
var game = null
var hidden := [0]
var keyboard_up := [false]
var open_ready := false
var slug := ""

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	var built := LeagueSeason.create("Doors Season", "generated", "", SEED)
	assert_not_null(built, "the league surface pristine was not created")
	slug = built.save.slug
	TestSeasonMint.snapshot(built, SAVE_DIR, PRISTINE)
	built.close()
	search_before_all()
	open_ready = true
	screen = LeagueScreen.new()
	add_child(screen)

func before_each() -> void:
	season = _fresh()
	_hub()

func after_each() -> void:
	if screen != null:
		screen.season = null
		screen.busy = false
		screen.busy_work = Callable()
	if season != null:
		season.close()
		season = null
	SoftKeyboard.on_show = Callable()
	SoftKeyboard.on_hide = Callable()
	SoftKeyboard.on_shown = Callable()
	asked.clear()
	keyboard_up[0] = false
	LeagueSave.dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.close()
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func after_all() -> void:
	if game != null:
		if game.menus.league != null:
			game.menus.league.close()
		game.queue_free()
		game = null
	search_after_all()
	for open_season in opened:
		(open_season as LeagueSeason).close()
	opened.clear()
	if screen != null:
		screen.queue_free()
		screen = null
	if season != null:
		season.close()
		season = null
	LeagueSeason.active = null
	open_ready = false
	_clean()
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR, TEXT_SAVE_DIR, TEXT_CACHE_DIR]:
		TestScratch.clear(folder)

func _hub() -> void:
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.nav.clear()
	screen.busy = false
	screen.busy_door = ""
	screen.busy_work = Callable()
	screen.visible = true
	screen.refresh()

func _root() -> void:
	screen.season = season
	screen.nav.clear()
	screen.mode = LeagueScreen.MODE_HUB
	screen.refresh()

func _settle() -> void:
	for i in range(4):
		await get_tree().process_frame
		if not screen.busy:
			return
	LeagueBusy.run_to_end(screen)
	await get_tree().process_frame

func _fixture(watched: int = 0) -> Dictionary:
	for fx in season.record.fixtures.all():
		if str(fx["status"]) == "pending":
			season.set_watch(str(fx["id"]), watched == 1)
			return season.record.fixtures.one(str(fx["id"]))
	return {}

func _fresh() -> LeagueSeason:
	if season != null:
		season.close()
		season = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(SAVE_DIR.path_join(PRISTINE))
	var dest := SAVE_DIR.path_join(slug + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the league surface pristine was missing")
	out.store_buffer(bytes)
	out.close()
	var restored := LeagueSeason.open(slug)
	assert_not_null(restored, "the league surface pristine did not reopen")
	opened.append(restored)
	return restored

func _track(opened_season: LeagueSeason) -> LeagueSeason:
	opened.append(opened_season)
	return opened_season

func _reset_club_requested() -> void:
	screen.club_requested.disconnect(_note_club)

func _reset_match_requested() -> void:
	screen.match_requested.disconnect(_note_match)

func _reset_goal_highlight_requested() -> void:
	screen.goal_highlight_requested.disconnect(_note_goal)

func _note_club(id: String) -> void:
	asked.append("club:" + id)

func _note_match(_home: String, _away: String, fixture_id: String) -> void:
	asked.append(fixture_id)

func _note_goal(fixture_id: String, index: int) -> void:
	asked.append("%s#%d" % [fixture_id, index])

func test_the_key_map_walks_a_sheet_without_a_window() -> void:
	_hub()
	for code in [KEY_UP, KEY_W, KEY_DOWN, KEY_S, KEY_PAGEUP, KEY_PAGEDOWN, KEY_HOME, KEY_END]:
		assert_true(screen.key(code), "the sheet did not take scroll key %d" % code)
	assert_false(screen.key(KEY_TAB), "an unbound key was taken")
	var body := screen.body
	screen.body = null
	assert_true(screen.key(KEY_DOWN), "a screen without a window stopped taking scroll keys")
	screen.body = body

func test_enter_continues_the_hub_and_escape_walks_it_back() -> void:
	_hub()
	assert_true(screen.key(KEY_ENTER), "Enter did not press Continue")
	await _settle()
	assert_ne(screen.mode, LeagueScreen.MODE_HUB, "Continue left the hub without settling")
	_hub()
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table door did not open the table")
	assert_true(screen.key(KEY_ESCAPE), "Esc was not taken on a reading")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Esc did not return to the hub")
	assert_true(screen.key(KEY_BACKSPACE), "Backspace was not taken on the hub")
	LeagueBusy.tick(screen)
	assert_true(screen.visible, "BACK at the root closed the season")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK at the root moved the sheet")
	screen.pages.close()

func test_the_wizard_and_the_report_take_their_own_keys() -> void:
	screen.mode = LeagueScreen.MODE_WIZARD
	screen.state.wizard = {"name": "", "calendar_mode": "generated", "error": ""}
	assert_true(screen.key(KEY_A), "the wizard did not take a letter")
	assert_eq(str(screen.state.wizard["name"]), "A", "the typed letter did not reach the name")
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = {"fixture": {"id": "gw01-HOM-AWY"}, "events": [], "highlights": []}
	assert_false(screen.key(KEY_5), "a goal key with no clip was taken")
	assert_false(screen.has_clip(0), "an empty report claims a clip")

func test_the_pose_doors_move_the_surface_between_its_sheets() -> void:
	_hub()
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table door did not open the table")
	screen.click("calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar door did not open the calendar")
	screen.click("podium")
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "the podium door did not open the podium")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "BACK did not return to the calendar")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "BACK did not return to the table")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not return to the hub")
	assert_true(screen.visible, "BACK at the root closed the surface")
	screen.click("")
	assert_true(screen.visible, "an empty press reopened something")
	screen.mode = LeagueScreen.MODE_PODIUM
	screen.refresh()
	screen.click("menu")
	assert_false(screen.visible, "MAIN MENU did not close the surface")

func test_the_table_door_opens_without_a_season() -> void:
	screen.season = null
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table door needed a season it does not")
	screen.click("tbl:sort:club")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "a table press left the table")

func test_the_simple_doors_reach_the_surface_and_the_season() -> void:
	asked = []
	screen.club_requested.connect(_note_club)
	_hub()
	screen.click("club:ENG-MCI1")
	assert_eq(asked, ["club:ENG-MCI1"], "a club row did not ask for the team page")
	screen.click("suggest")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "the Suggest door moved the surface")
	screen.click("name")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a repaint door changed the pose")
	screen.click("mode:real")
	assert_eq(str(screen.state.wizard["calendar_mode"]), "real", "a wizard choice was not taken")
	_reset_club_requested()

func test_continue_settles_a_day_and_opens_the_roundup() -> void:
	_hub()
	screen.click("continue")
	await _settle()
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "the settled day did not show its roundup")
	assert_false((screen.state.roundup as Array).is_empty(), "the roundup is empty")

func test_continue_opens_a_pending_watch_before_settling() -> void:
	asked = []
	screen.match_requested.connect(_note_match)
	_hub()
	var fx := _fixture(1)
	screen.click("continue")
	await _settle()
	assert_eq(asked, [str(fx["id"])], "Continue did not open the watched fixture")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a pending watch left the hub")
	_reset_match_requested()

func test_continue_is_inert_without_a_season_or_while_finishing() -> void:
	screen.season = null
	screen.mode = LeagueScreen.MODE_HUB
	screen.click("continue")
	await _settle()
	assert_null(screen.season, "Continue invented a season")
	_hub()
	var before := str(season.state()["date"])
	season.finishing = true
	screen.click("continue")
	await _settle()
	assert_eq(str(season.state()["date"]), before, "Continue moved the clock while finishing")
	season.finishing = false
	screen.mode = LeagueScreen.MODE_REPORT
	screen.nav.clear()
	screen.click("continue")
	await _settle()
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a root Results reading did not land on the hub")

func test_a_fixture_row_watches_starts_or_opens_a_report() -> void:
	asked = []
	screen.match_requested.connect(_note_match)
	_hub()
	var fx := _fixture(0)
	screen.click("toggle:" + str(fx["id"]))
	assert_eq(int(season.record.fixtures.one(str(fx["id"]))["watched"]), 1, "the toggle did not watch the fixture")
	screen.click("fixture:" + str(fx["id"]))
	assert_eq(asked, [str(fx["id"])], "a watched fixture did not start its match")
	season.set_watch(str(fx["id"]), false)
	screen.click("fixture:" + str(fx["id"]))
	assert_eq(int(season.record.fixtures.one(str(fx["id"]))["watched"]), 1, "a pending row did not flip its watch")
	var played := {}
	for row in season.record.fixtures.all():
		if str(row["status"]) == "played":
			played = row
			break
	if not played.is_empty():
		screen.click("fixture:" + str(played["id"]))
		assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a played fixture did not open its report")
		screen.mode = LeagueScreen.MODE_HUB
		screen.click("toggle:" + str(played["id"]))
		assert_eq(int(season.record.fixtures.one(str(played["id"]))["watched"]),
			int(played["watched"]), "a played fixture changed its watch")
	_reset_match_requested()

func test_fixture_rows_are_inert_without_a_season_and_ignore_unknown_ids() -> void:
	screen.season = null
	screen.click("toggle:gw01-HOM-AWY")
	screen.click("fixture:gw01-HOM-AWY")
	assert_null(screen.season, "a fixture row invented a season")
	_hub()
	var watched := 0
	for row in season.record.fixtures.all():
		watched += int(row["watched"])
	screen.click("fixture:no-such-fixture")
	screen.click("toggle:no-such-fixture")
	var after := 0
	for row in season.record.fixtures.all():
		after += int(row["watched"])
	assert_eq(after, watched, "an unknown fixture changed a watch flag")

func test_a_report_row_opens_the_sheet_for_its_fixture() -> void:
	_hub()
	var played := ""
	for row in season.record.fixtures.all():
		if str(row["status"]) == "played":
			played = str(row["id"])
			break
	if played == "":
		season.advance()
		for row in season.record.fixtures.all():
			if str(row["status"]) == "played":
				played = str(row["id"])
				break
	assert_true(played != "", "the settled day left no played fixture")
	screen.click("match:" + played)
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a report row did not open its report")
	assert_eq(str((screen.state.report.get("fixture", {}) as Dictionary).get("id", "")), played,
		"the report is for another fixture")

func test_a_goal_door_plays_a_stored_clip_and_names_its_fixture() -> void:
	screen.goal_highlight_requested.connect(_note_goal)
	_hub()
	screen.click("goal:0")
	assert_true(asked.is_empty(), "a goal away from the report was played")
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = {"fixture": {"id": "gw01-HOM-AWY"}, "highlights": [{"goal_index": 0}]}
	assert_true(screen.has_clip(0), "the report's own goal clip was not seen")
	screen.click("goal:0")
	assert_eq(asked, ["gw01-HOM-AWY#0"], "the goal door did not name the clip's fixture")
	assert_true(screen.key(KEY_1), "the report's goal key was not taken")
	assert_eq(asked.size(), 2, "the report's goal key did not play the clip")
	_reset_goal_highlight_requested()

func test_the_moved_doors_answer_on_their_own() -> void:
	LeagueGoalDoors.play(screen, 7)
	assert_false(LeagueGoalDoors.has_clip(screen, 7), "an ordinal the report never stored claimed a clip")
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = {"fixture": {"id": "gw01-HOM-AWY"}, "highlights": [{"goal_index": 0}]}
	assert_false(LeagueGoalDoors.has_clip(screen, 3), "a missing ordinal claimed a clip")
	_hub()
	assert_false(LeagueSeasonDoors.set_interest(screen, "", true), "an empty club is never a shortlist entry")
	assert_true(LeagueSeasonDoors.set_interest(screen, "ENG-ARS1", true), "an add was refused")
	assert_eq(str(screen.state.interest_query), "", "an add kept the search")
	assert_true(LeagueSeasonDoors.set_interest(screen, "ENG-ARS1", false), "a remove was refused")
	screen.season = null
	assert_false(LeagueSeasonDoors.set_interest(screen, "ENG-ARS1", true), "a surface with no season took a shortlist")
	screen.mode = LeagueScreen.MODE_STATS
	LeagueSeasonDoors.open_day(screen, "1990-01-01")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "a day with no season moved the sheet")
	assert_eq(screen.state.report_back, LeagueScreen.MODE_HUB, "an inert day door moved the report's return")

func test_the_panel_doors_jump_pose_and_bind_the_table() -> void:
	_hub()
	var depth: int = screen.nav.depth()
	LeaguePanelDoors.nav(screen, "table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table destination did not open the table")
	assert_false(screen.panel.is_open(), "the panel did not head back in")
	assert_eq(screen.sheets.book.table.order.key, str(season.save.read_meta().get(LeagueTableView.META_SORT, "")),
		"the table did not read the season save's own sort")
	assert_eq(screen.nav.depth(), depth + 1, "the jump did not become one page of history")
	LeaguePanelDoors.nav(screen, "interest")
	assert_eq(screen.mode, LeagueScreen.MODE_INTEREST, "the shortlist does not open from its panel row")
	assert_eq(str(screen.state.interest_query), "", "the shortlist kept a search it never asked for")
	LeaguePanelDoors.nav(screen, "calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar does not open from its panel row")
	assert_false(screen.state.days_cache.is_empty(), "the calendar opened with no day index")
	LeaguePanelDoors.stats(screen, "stats:podium")
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "the podium does not open from the Stats sheet")
	LeaguePanelDoors.stats(screen, "stats:reports")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "the reports reading did not come back")
	_hub()
	LeaguePanelDoors.nav(screen, "fixtures")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Today's Fixtures did not land on the hub")
	LeaguePanelDoors.nav(screen, "cups")
	assert_eq(screen.mode, LeagueScreen.MODE_CUPS, "CUPS does not open from its panel row")
	var held := LeagueSeasonDoors._held([
		{"id": "a", "watched": 0}, {"id": "b", "watched": 1}, {"id": "c", "watched": 0},
	])
	assert_eq(str(held["id"]), "b", "Continue did not prefer the watched tie")
	var first := LeagueSeasonDoors._held([{"id": "only", "watched": 0}])
	assert_eq(str(first["id"]), "only", "Continue lost the only pending fixture")

func test_each_domain_door_claims_only_its_own_prefixes() -> void:
	_hub()
	assert_false(LeagueSeasonDoors.press(screen, "club:ENG-ARS1"), "the season doors claimed a club")
	assert_false(LeagueSaveDoors.press(screen, "match:gw01"), "the save doors claimed a report row")
	assert_false(LeagueGoalDoors.press(screen, "match:gw01"), "the goal doors claimed a report row")
	assert_false(LeagueWizardActions.press(screen, "nav:table"), "the wizard doors claimed a panel jump")
	assert_false(LeaguePanelDoors.press(screen, "suggest"), "the panel doors claimed a season chip")
	assert_false(LeagueSystemActions.press(screen, "sysx"), "the system doors claimed a foreign id")
	assert_false(LeagueDoors.press(screen, ""), "an empty id was claimed")
	assert_false(LeagueDoors.press(screen, "nobody"), "a foreign id was claimed")
	var depth: int = screen.nav.depth()
	assert_true(LeagueDoors.press(screen, "panel"), "the menu door was not claimed")
	assert_true(screen.panel.is_open(), "the menu door did not slide the panel in")
	assert_true(LeagueDoors.press(screen, "panel:close"), "the close door was not claimed")
	assert_false(screen.panel.is_open(), "the close door left the panel in")
	assert_eq(screen.nav.depth(), depth, "opening and closing the panel moved the history")

func test_the_wizard_and_season_doors_take_their_own_prefixes() -> void:
	screen.mode = LeagueScreen.MODE_WIZARD
	screen.state.wizard = {"name": "", "calendar_mode": "fixture_days", "competitions": ["PL"], "floors": {"England": "PL"}, "floor_open": "",
		"cups_off": [], "uefa": true, "error": ""}
	assert_true(LeagueWizardActions.press(screen, "mode:calendar_days"), "the wizard mode chip was not claimed")
	assert_eq(str(screen.state.wizard["calendar_mode"]), "calendar_days", "the calendar mode did not change")
	screen.state.wizard["floors"] = {"England": "PL"}
	screen.state.wizard["floor_open"] = ""
	screen.state.wizard["cups_off"] = []
	assert_true(LeagueWizardActions.press(screen, "wfloor:England"), "the floor door was not claimed")
	assert_eq(LeagueWizardActions.floor_open(screen), "England", "the floor list did not open")
	assert_true(LeagueWizardActions.press(screen, "wpick:England:PL"), "the floor pick was not claimed")
	assert_true(LeagueWizardActions.press(screen, "wlist:close"), "the floor close was not claimed")
	assert_eq(LeagueWizardActions.floor_open(screen), "", "the floor list stayed open")
	assert_true(LeagueWizardActions.press(screen, "wcups:England"), "the cup chip was not claimed")
	assert_eq(screen.state.wizard["cups_off"], ["England"], "the cup chip did not switch off")
	if LeagueWizardActions.uefa_live(screen):
		var uefa_before := bool(screen.state.wizard["uefa"])
		assert_true(LeagueWizardActions.press(screen, "wuefa"), "the UEFA chip was not claimed")
		assert_eq(bool(screen.state.wizard["uefa"]), not uefa_before, "the UEFA chip did not flip")
	_hub()
	screen.mode = LeagueScreen.MODE_CALENDAR
	screen.state.month = "2000-01"
	assert_true(LeagueSeasonDoors.press(screen, "month:1"), "the month door was not claimed")
	assert_eq(str(screen.state.month), LeagueMonth.shift("2000-01", 1), "the month door did not step")
	screen.mode = LeagueScreen.MODE_HUB
	assert_true(LeagueSeasonDoors.press(screen, "suggest"), "the suggest door was not claimed")

func test_the_root_and_panel_doors_claim_their_own_ids() -> void:
	_hub()
	var club_seen: Array = []
	screen.club_requested.connect(func(club_id: String) -> void: club_seen.append(club_id))
	assert_true(LeagueDoors.press(screen, "club:ENG-ARS1"), "the club link was not claimed")
	assert_eq(club_seen, ["ENG-ARS1"], "the club link did not name its club")
	assert_true(LeagueDoors.press(screen, "calendar"), "the calendar door was not claimed")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar door did not open the calendar")
	_hub()
	assert_true(LeagueDoors.press(screen, "podium"), "the podium door was not claimed")
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "the podium door did not open the podium")
	_hub()
	assert_true(LeagueDoors.press(screen, "table"), "the table door was not claimed")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table door did not open the table")
	_hub()
	assert_true(LeaguePanelDoors.press(screen, "nav:stats"), "the panel jump was not claimed")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "the panel jump did not open Stats")
	assert_true(LeaguePanelDoors.press(screen, "interest:add:ENG-ARS1"), "the shortlist add was not claimed")
	assert_true(LeaguePanelDoors.press(screen, "interest:remove:ENG-ARS1"), "the shortlist remove was not claimed")
	screen.state.saves = LeagueSaveCatalog.list()
	assert_true(LeagueSaveDoors.press(screen, "delete:nope"), "the delete door was not claimed")
	screen.delete.clear()

func test_the_door_registry_covers_every_owner_and_root_door() -> void:
	_hub()
	assert_false(LeagueDoorRegistry.press(screen, ""), "the registry claimed an empty id")
	assert_false(LeagueDoorRegistry.press(screen, "nobody"), "the registry claimed a foreign id")
	assert_false(LeagueDoorRegistry.press(screen, "club"), "a bare address prefix was claimed")
	assert_false(LeagueDoorRegistry.press(screen, "player"), "a bare player prefix was claimed")
	_hub()
	assert_true(LeagueDoorRegistry.press(screen, "table"), "the colon-less table door was not claimed")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the colon-less table door left the hub")
	_hub()
	var seen: Array = []
	screen.club_requested.connect(func(club_id: String) -> void: seen.append(club_id))
	assert_true(LeagueDoorRegistry.press(screen, "club:ENG-ARS1"), "the club address was not claimed")
	assert_eq(seen, ["ENG-ARS1"], "the registry lost the club id after the colon")
	var depth: int = screen.nav.depth()
	assert_true(screen.visible, "the registry test began behind a closed surface")
	assert_true(LeagueDoorRegistry.press(screen, "menu"), "the menu door was not claimed")
	assert_false(screen.visible, "the registry menu door left the surface up")
	assert_eq(screen.nav.depth(), depth, "the registry menu moved the history")
	screen.visible = true
	for pose in LeagueDoorRegistry.navigation():
		assert_true(LeagueDoorRegistry.press(screen, str(pose)), "%s was not claimed" % pose)
		_hub()
	for owner in LeagueDoorRegistry.owners():
		assert_true((owner as GDScript).has_method("press"),
			"%s has no press door" % (owner as GDScript).resource_path)

func test_deleting_the_open_save_unloads_it_first() -> void:
	var copy_slug := season.save.write_copy("Doors Throwaway")
	assert_true(copy_slug != "", "the throwaway save was not written")
	var throwaway := _track(LeagueSeason.open(copy_slug))
	assert_not_null(throwaway, "the throwaway season was not opened")
	screen.season = throwaway
	screen.mode = LeagueScreen.MODE_LOAD
	screen.state.saves = LeagueSaveCatalog.list()
	screen.refresh()
	var slug := throwaway.save.slug
	screen.click("delete:" + slug)
	assert_true(screen.delete.is_open(), "the delete door did not ask")
	assert_eq(screen.delete.name, "Doors Throwaway", "the question did not name the save")
	assert_true(screen.season == throwaway, "asking to delete unloaded the season already")
	var still: Array = []
	for row in LeagueSaveCatalog.list():
		still.append(str(row["slug"]))
	assert_true(still.has(slug), "the save went before the answer")
	screen.click("delete_yes")
	assert_null(screen.season, "the deleted save stayed bound to the surface")
	assert_false(screen.delete.is_open(), "the question outlived its answer")
	var left: Array = []
	for row in LeagueSaveCatalog.list():
		left.append(str(row["slug"]))
	assert_false(left.has(slug), "the deleted save is still on disk")
	var copy := season.save.write_copy("Doors other copy")
	assert_true(copy != "", "the stand-in save was not written")
	screen.season = season
	screen.state.saves = LeagueSaveCatalog.list()
	screen.refresh()
	screen.click("delete:" + copy)
	assert_eq(screen.season, season, "asking to delete another save unloaded the open one")
	screen.click("delete_yes")
	assert_eq(screen.season, season, "deleting another save unloaded the open one")
	assert_false(screen.delete.is_open(), "the question outlived its answer")

func test_the_delete_question_is_a_door_of_its_own() -> void:
	var copy := season.save.write_copy("Doors kept copy")
	assert_true(copy != "", "the kept save was not written")
	screen.season = season
	screen.mode = LeagueScreen.MODE_LOAD
	screen.state.saves = LeagueSaveCatalog.list()
	screen.refresh()
	var vp: Vector2 = screen.design_vp()
	screen.click("delete:" + copy)
	assert_eq(screen.button_at(screen.delete.rect_for("yes").get_center()), "delete_yes",
		"the dialog's DELETE is not its own door")
	assert_eq(screen.button_at(screen.delete.rect_for("no").get_center()), "delete_no",
		"the dialog's CANCEL is not its own door")
	assert_eq(screen.button_at(Vector2(4.0, vp.y - 4.0)), "", "a press behind the dialog reached the list")
	screen.overlay._process(0.0)
	assert_true(screen.key(KEY_ESCAPE), "Esc was not taken by the dialog")
	assert_false(screen.delete.is_open(), "Esc did not put the question away")
	var kept: Array = []
	for row in LeagueSaveCatalog.list():
		kept.append(str(row["slug"]))
	assert_true(kept.has(copy), "cancelling deleted the save")
	screen.click("delete:" + copy)
	screen.click("delete_no")
	assert_false(screen.delete.is_open(), "the dialog's CANCEL did not put the question away")
	screen.click("delete:" + copy)
	assert_true(screen.key(KEY_ENTER), "Enter was not taken by the dialog")
	assert_false(screen.delete.is_open(), "Enter did not answer the dialog")
	var gone: Array = []
	for row in LeagueSaveCatalog.list():
		gone.append(str(row["slug"]))
	assert_false(gone.has(copy), "Enter did not delete the save")
	assert_eq(screen.mode, LeagueScreen.MODE_LOAD, "answering the dialog left the load list")

func test_create_season_asks_before_a_taken_name_is_overwritten() -> void:
	var target := _legacy_named("Overwrite Target")
	var before := LeagueSaveCatalog.list().size()
	screen.season = null
	screen.pages.open_wizard()
	screen.state.wizard["name"] = "Overwrite Target"
	screen.refresh()
	LeagueDoors.press(screen, "create")
	assert_true(screen.overwrite.is_open(), "CREATE took a taken name without asking")
	assert_false(screen.busy, "CREATE started before the answer")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "the question left the wizard")
	screen.click("overwrite_no")
	assert_false(screen.overwrite.is_open(), "CANCEL left the question up")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "CANCEL left the wizard")
	assert_eq(LeagueSaveCatalog.list().size(), before, "CANCEL wrote something")
	assert_true(LeagueSaveCatalog.find_by_name("Overwrite Target").has(target),
		"CANCEL removed the old save")
	LeagueDoors.press(screen, "create")
	assert_true(screen.overwrite.is_open(), "the second CREATE did not ask")
	screen.click("overwrite_yes")
	LeagueBusy.run_to_end(screen)
	assert_false(screen.overwrite.is_open(), "the answer left the question up")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "the confirmed CREATE did not open a season")
	_track(screen.season)
	var found := LeagueSaveCatalog.find_by_name("Overwrite Target")
	assert_eq(found.size(), 1, "two saves share one display name after the overwrite")
	assert_false(found.has(target), "the old save survived the overwrite")

func test_create_cancel_leaves_the_wizard_as_it_was() -> void:
	var target := _legacy_named("Kept Name")
	screen.season = null
	screen.pages.open_wizard()
	screen.state.wizard["name"] = "Kept Name"
	LeagueWizardActions.set_floor(screen, "Spain", "LL")
	var floors: Dictionary = (screen.state.wizard["floors"] as Dictionary).duplicate(true)
	LeagueDoors.press(screen, "create")
	assert_true(screen.overwrite.is_open(), "CREATE did not ask")
	screen.key(KEY_ESCAPE)
	assert_false(screen.overwrite.is_open(), "Esc left the question up")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "Esc left the wizard")
	assert_eq(str(screen.state.wizard["name"]), "Kept Name", "Esc cleared the typed name")
	assert_eq(screen.state.wizard["floors"], floors, "Esc rebuilt the wizard")

func test_save_as_asks_before_taking_another_saves_name() -> void:
	var other := _legacy_named("Other Season")
	var before := LeagueSaveCatalog.list().size()
	screen.season = season
	screen.mode = LeagueScreen.MODE_SYSTEM
	screen.state.sys["naming"] = true
	screen.state.sys["name"] = "Other Season"
	LeagueSystemActions.save_as(screen)
	assert_true(screen.overwrite.is_open(), "SAVE AS took another save's name without asking")
	assert_eq(LeagueSaveCatalog.list().size(), before, "SAVE AS wrote before the answer")
	screen.click("overwrite_no")
	assert_false(screen.overwrite.is_open(), "CANCEL left the question up")
	assert_true(LeagueSaveCatalog.find_by_name("Other Season").has(other),
		"CANCEL removed the other save")
	assert_true(bool(screen.state.sys["naming"]), "CANCEL shut the name field")
	LeagueSystemActions.save_as(screen)
	screen.click("overwrite_yes")
	assert_false(screen.overwrite.is_open(), "the answer left the question up")
	assert_false(bool(screen.state.sys["naming"]), "the confirmed SAVE AS left the name field open")
	assert_true(str(screen.state.sys["status"]).begins_with("SAVED AS"), "the copy was not acknowledged")
	var found := LeagueSaveCatalog.find_by_name("Other Season")
	assert_eq(found.size(), 1, "two saves share one display name after the copy")
	assert_false(found.has(other), "the old file survived the copy")

func _legacy_named(name: String) -> String:
	var copied := season.save.write_copy("Legacy Copy")
	assert_true(copied != "", "the legacy copy was not written")
	var stale := LeagueSave.open(copied)
	assert_not_null(stale, "the legacy copy did not reopen")
	stale.put_meta("name", name)
	LeagueSave.close()
	assert_true(season.save.ensure_open(), "the open season did not rebind")
	return copied


func test_save_as_with_the_open_saves_own_name_is_a_silent_quick_save() -> void:
	screen.season = season
	screen.mode = LeagueScreen.MODE_SYSTEM
	screen.state.sys["naming"] = true
	screen.state.sys["name"] = season.save.name()
	var before := LeagueSaveCatalog.list().size()
	LeagueSystemActions.save_as(screen)
	assert_false(screen.overwrite.is_open(), "the open save's own name raised a question")
	assert_false(bool(screen.state.sys["naming"]), "the silent save left the name field open")
	assert_eq(LeagueSaveCatalog.list().size(), before, "the silent save wrote a second file")
	assert_true(str(season.save.read_meta().get("saved_at", "")) != "", "the silent save did not write")

func test_the_overwrite_question_is_a_door_of_its_own() -> void:
	_legacy_named("Doors Other")
	screen.season = season
	screen.mode = LeagueScreen.MODE_SYSTEM
	screen.state.sys["naming"] = true
	screen.state.sys["name"] = "Doors Other"
	LeagueSystemActions.save_as(screen)
	assert_true(screen.overwrite.is_open(), "the question did not open")
	var vp: Vector2 = screen.design_vp()
	screen.overlay._process(0.0)
	assert_eq(screen.button_at(screen.overwrite.rect_for("yes").get_center()), "overwrite_yes",
		"the dialog's OVERWRITE is not its own door")
	assert_eq(screen.button_at(screen.overwrite.rect_for("no").get_center()), "overwrite_no",
		"the dialog's CANCEL is not its own door")
	assert_eq(screen.button_at(Vector2(4.0, vp.y - 4.0)), "", "a press behind the dialog reached the sheet")
	assert_true(screen.key(KEY_TAB), "a stray key was not held by the dialog")
	assert_true(screen.key(KEY_ESCAPE), "Esc was not taken by the dialog")
	assert_false(screen.overwrite.is_open(), "Esc did not put the question away")

func test_market_and_save_doors_answer_through_the_hub() -> void:
	_hub()
	screen.click("transfer:news")
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS, "transfer news did not open")
	assert_false(LeagueMarketDoors.press(screen, "nope"), "an unknown market id was claimed")
	LeagueMarketDoors.god(screen, "nocolon")
	assert_true(LeagueMarketDoors.rewrite_terms("missing").is_empty(),
		"a missing deal still yielded rewrite terms")
	var held := screen.season
	screen.season = null
	LeagueSaveDoors.start_season(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS, "a null season start moved the surface")
	screen.season = held
	screen.click("deal:")
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS, "an empty deal id left the news sheet")

func test_a_short_watch_opens_the_report_instead_of_a_match() -> void:
	asked = []
	screen.match_requested.connect(_note_match)
	_hub()
	var fx := _fixture(1)
	var club := str(fx["away_club_id"])
	var ids: Array = []
	for row in PLDatabase.rows("SELECT id FROM player WHERE club_id = ? ORDER BY ord;", [club]):
		ids.append(str(row["id"]))
	for i in range(ids.size() - 1, 5, -1):
		PLDatabase.execute("UPDATE player SET club_id = 'ENG-NOPE1' WHERE id = ?;", [ids[i]])
	PLRepository.shared().invalidate()
	LeagueSeasonDoors.press_fixture(screen, str(fx["id"]))
	await _settle()
	assert_eq(asked, [], "a short fixture opened a live match")
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a short fixture did not open its report")
	for id in ids:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLRepository.shared().invalidate()
	_reset_match_requested()
	season.set_watch(str(fx["id"]), false)

func test_the_stack_keeps_thirty_pages_and_drops_the_oldest() -> void:
	var stack := LeagueNavStack.new()
	assert_true(stack.is_empty(), "a new stack is not empty")
	for i in range(35):
		stack.push({"page": i})
	assert_eq(stack.depth(), LeagueNavStack.CAPACITY, "the stack grew past its cap")
	var first := stack.pop()
	assert_eq(int(first.get("page", -1)), 34, "the newest page was not on top")
	var oldest := -1
	while not stack.is_empty():
		oldest = int(stack.pop().get("page", -1))
	assert_eq(oldest, 5, "the oldest page was kept instead of dropped")
	assert_true(stack.pop().is_empty(), "an empty stack popped a page")

func test_back_at_the_root_is_disabled_and_never_leaves_the_season() -> void:
	_root()
	for code in [KEY_ESCAPE, KEY_BACKSPACE]:
		assert_true(screen.key(code), "a back key was not taken at the root")
		assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a back key moved the root")
		assert_true(screen.visible, "a back key left the season")
	var door := {}
	for item in screen.buttons:
		if str(item["id"]) == "back":
			door = item
	assert_false(door.is_empty(), "the root has no BACK door")
	assert_true(bool(door.get("disabled", false)), "the root BACK door is not disabled")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_true(screen.visible, "pressing the disabled BACK door left the season")

func test_a_panel_jump_pushes_a_page_and_back_undoes_it() -> void:
	_root()
	screen.click("table")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the table did not open")
	assert_eq(screen.nav.depth(), 1, "the table did not leave a page behind")
	screen.click("calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar did not open")
	assert_eq(screen.nav.depth(), 2, "the calendar did not leave a page behind")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "BACK did not return to the table")
	assert_eq(screen.nav.depth(), 1, "BACK did not pop one page")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not return to the hub")
	assert_eq(screen.nav.depth(), 0, "the root still holds a page")

func test_the_calendar_day_and_stats_are_pages_of_their_own() -> void:
	_root()
	screen.click("calendar")
	var date := ""
	for item in screen.buttons:
		if str(item["kind"]) == "cell" and int((item["info"] as Dictionary).get("n", 0)) > 0:
			date = str(item["date"])
			break
	assert_true(date != "", "the calendar lists no fixture day")
	screen.click("day:" + date)
	assert_eq(screen.state.day, date, "the day did not open")
	screen.panel.open()
	screen.panel.settle()
	screen.click("nav:stats")
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "Stats did not open")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "BACK did not return to the calendar")
	assert_eq(screen.state.day, date, "the calendar forgot its day")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "the calendar's page was lost")

func test_a_report_returns_to_the_page_that_opened_it() -> void:
	_hub()
	var played := ""
	for row in season.record.fixtures.all():
		if str(row["status"]) == "played":
			played = str(row["id"])
			break
	if played == "":
		season.advance()
		for row in season.record.fixtures.all():
			if str(row["status"]) == "played":
				played = str(row["id"])
				break
	assert_true(played != "", "there is no played fixture to open")
	screen.mode = LeagueScreen.MODE_STATS
	screen.nav.clear()
	screen.refresh()
	var day := ""
	for item in screen.buttons:
		if str(item["id"]).begins_with("statsday:"):
			day = str(item["id"])
			break
	assert_true(day != "", "Stats listed no played matchday")
	screen.click(day)
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a matchday did not open its roundup")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_STATS, "BACK did not return to Stats")
	screen.mode = LeagueScreen.MODE_HUB
	screen.nav.clear()
	screen.pages.show_report(played)
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "the report did not open")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "BACK did not return to the hub")

func test_the_system_sheet_returns_to_the_page_it_covered() -> void:
	_root()
	screen.click("calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar did not open")
	screen.click("system")
	assert_eq(screen.mode, LeagueScreen.MODE_SYSTEM, "System did not open over the calendar")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR,
		"BACK from System did not return to the page it covered")
	screen.click("system")
	screen.click("sys:load")
	assert_eq(screen.mode, LeagueScreen.MODE_LOAD, "Load did not open over the season")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_SYSTEM, "BACK from Load did not return to System")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "BACK from System lost the calendar")

func test_main_menu_leaves_the_season_and_clears_the_history() -> void:
	_root()
	screen.click("table")
	assert_eq(screen.nav.depth(), 1, "the table left no page")
	screen.click("back")
	LeagueBusy.tick(screen)
	screen.click("system")
	screen.click("sys:menu")
	assert_false(screen.visible, "MAIN MENU left the season on screen")
	assert_eq(screen.nav.depth(), 0, "MAIN MENU kept the season's history")

func test_the_history_is_session_state_and_is_never_saved() -> void:
	_root()
	screen.click("table")
	screen.click("calendar")
	assert_gte(screen.nav.depth(), 2, "the season kept no history to lose")
	season.save.touch()
	assert_false(str(season.save.read_meta()).contains("nav"),
		"the page history was written into the save")
	screen.pages.close()
	assert_eq(screen.nav.depth(), 0, "closing the season kept its history")
	screen.pages.open_season(season)
	assert_eq(screen.nav.depth(), 0, "a reopened season remembered a page")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "a reopened season did not land on its hub")

func test_a_new_season_follows_nobody() -> void:
	assert_true(season.record.interest.interests().is_empty(), "a new season already follows a club")
	assert_eq((season.state()["interests"] as Array).size(), 0, "the view lists a followed club")

func test_a_club_the_save_does_not_know_is_refused() -> void:
	assert_false(season.set_interest("NOPE", true), "an unknown club was marked")
	assert_true(season.record.interest.interests().is_empty(), "an unknown club reached the shortlist")

func test_marking_a_club_puts_all_its_games_on_watch() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	var open := _open_fixtures(club_id).size()
	assert_eq(open, 38, "a generated season does not give the club 38 games")
	assert_true(season.set_interest(club_id, true), "the club was not marked")
	assert_eq(_watched(club_id), open, "not every game of a followed club is on Watch")
	assert_true(season.record.interest.interests().has(club_id), "the shortlist lost the club")
	assert_true((season.state()["interests"] as Array).has(club_id), "the view does not carry the shortlist")

func test_unmarking_reverts_to_auto_unless_the_opponent_is_followed() -> void:
	var fx: Dictionary = _open_fixtures("ENG-MUN1")[0]
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var other := _fixture_against_neither(home, away)
	assert_false(other.is_empty(), "the season has no game against a third club")
	season.set_interest(home, true)
	season.set_interest(away, true)
	assert_eq(int(season.record.fixtures.one(str(fx["id"]))["watched"]), 1, "the shared fixture is not on Watch")
	season.set_interest(home, false)
	assert_eq(int(season.record.fixtures.one(str(fx["id"]))["watched"]), 1,
		"unmarking one side dropped a fixture the other side still follows")
	assert_eq(int(season.record.fixtures.one(str(other["id"]))["watched"]), 0,
		"the unmarked club kept its other games on Watch")
	season.set_interest(away, false)
	assert_eq(int(season.record.fixtures.one(str(fx["id"]))["watched"]), 0,
		"both sides unmarked and the fixture stayed on Watch")


func _fixture_against_neither(club_id: String, followed: String) -> Dictionary:
	for fx in _open_fixtures(club_id):
		var other := str(fx["away_club_id"]) if str(fx["home_club_id"]) == club_id else str(fx["home_club_id"])
		if other != followed:
			return fx
	return {}

func test_a_followed_club_s_game_cannot_be_switched_to_auto() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var open := _open_fixtures(club_id)
	var fixture_id := str(open[0]["id"])
	assert_false(season.set_watch(fixture_id, false), "a followed fixture was switched to Auto")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1, "the refusal still wrote the flag")

func test_continue_holds_the_clock_for_a_followed_club() -> void:
	var today: Array = season.plan()
	assert_eq(today.size(), 10, "the first matchday does not have ten games")
	var club_id := str(today[0]["home_club_id"])
	season.set_interest(club_id, true)
	var result := season.advance()
	var pending: Array = result.get("pending", [])
	assert_eq(pending.size(), 1, "the followed game was not held for the viewer")
	assert_eq(str(pending[0]["home_club_id"]), club_id, "the wrong game was held")
	assert_eq((result.get("played", []) as Array).size(), 9, "the other games were not settled")
	assert_eq(str(season.record.fixtures.one(str(pending[0]["id"]))["status"]), "pending",
		"the followed game was auto-simmed")


func test_the_shortlist_survives_a_reopen() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var slug := season.save.slug
	season.close()
	season = LeagueSeason.open(slug)
	assert_not_null(season, "the save did not reopen")
	assert_true(season.record.interest.interests().has(club_id), "the reopened save lost the shortlist")
	assert_eq(_watched(club_id), 38, "the reopened save left the followed club's games on Auto")

func test_a_save_written_before_interest_opens_with_an_empty_shortlist() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var path := season.save.path
	var slug := season.save.slug
	season.close()


	PLDatabase.open_path(path)
	PLDatabase.execute("DROP TABLE league_interest;")


	PLDatabase.execute("UPDATE league_fixture SET watched = 0;")
	PLDatabase.reset()
	season = LeagueSeason.open(slug)
	assert_not_null(season, "the older save did not open")
	assert_true(season.record.interest.interests().is_empty(), "the migration invented a shortlist")
	assert_eq(_watched(club_id), 0, "the migration left games on Watch")


func test_the_hub_and_the_table_mark_a_followed_club() -> void:
	var club_id := str(season.plan()[0]["home_club_id"])
	season.set_interest(club_id, true)
	var view := season.state().duplicate()
	view["plan"] = season.plan()
	var hub_items := LeagueSheet.new().hub_layout(Vector2(1200.0, 900.0), view)
	var row := _hub_row(hub_items, str(view["plan"][0]["id"]))
	assert_true((row.get("home_ink", Color.BLACK) as Color).is_equal_approx(
		LeagueInterestMark.ink(LeagueSheet.interest_view(view), club_id)),
		"the hub row is missing the interest mark")
	assert_true((row.get("away_ink", UiChrome.C_TEXT) as Color).is_equal_approx(
		LeagueInterestMark.ink(LeagueSheet.interest_view(view), str(view["plan"][0]["away_club_id"]))),
		"the hub row painted the wrong club's ink")


	var chip := _hub_chip(hub_items, str(view["plan"][0]["id"]))
	assert_true(bool(chip.get("followed", false)), "the followed game still offers an AUTO/WATCH chip")
	assert_eq(str(chip["id"]), "", "the followed game's chip is still a door")


	var table_items: Array = LeagueTableView.new().layout(Vector2(1200.0, 900.0),
		{"table": view["table"], "rules": view["rules"], "interests": view["interests"]})
	var full_row := _item_with(table_items, "table_row", club_id)
	assert_true(bool(full_row.get("interested", false)), "the full table does not mark the followed club")
	var other := _item_with(table_items, "table_row", str(season.record.standings.table()[1]["club_id"]))
	assert_false(bool(other.get("interested", true)), "an unfollowed club is marked too")

func _hub_chip(items: Array, fixture_id: String) -> Dictionary:
	for item in items:
		if str(item["kind"]) != "chip" or not item.has("fixture"):
			continue
		if str((item["fixture"] as Dictionary)["id"]) == fixture_id:
			return item
	return {}

func _hub_row(items: Array, fixture_id: String) -> Dictionary:
	for item in items:
		if str(item["id"]) == "fixture:" + fixture_id:
			return item
	return {}

func _item_with(items: Array, kind: String, club_id: String) -> Dictionary:
	for item in items:
		if str(item["kind"]) != kind:
			continue
		if str(item["id"]) == "club:" + club_id:
			return item
	return {}

func _open_fixtures(club_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT id, watched, home_club_id, away_club_id FROM league_fixture "
		+ "WHERE status <> 'played' AND (home_club_id = ? OR away_club_id = ?);",
		[club_id, club_id])

func _watched(club_id: String) -> int:
	var n := 0
	for fx in _open_fixtures(club_id):
		if int(fx["watched"]) == 1:
			n += 1
	return n

func _mind() -> void:
	if game != null:
		return
	_dir(TEXT_SAVE_DIR)
	_dir(TEXT_CACHE_DIR)
	PLDatabase.cache_dir = TEXT_CACHE_DIR
	LeagueSave.dir = TEXT_SAVE_DIR
	TestScratch.clear(TEXT_SAVE_DIR)
	TestScratch.clear(TEXT_CACHE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	asked.clear()
	hidden[0] = 0
	keyboard_up[0] = false
	SoftKeyboard.on_show = func(text: String, frame: Rect2, max_length: int) -> void:
		asked.append({"text": text, "frame": frame, "max_length": max_length})
		keyboard_up[0] = true
	SoftKeyboard.on_hide = func() -> void:
		hidden[0] += 1
		keyboard_up[0] = false
	SoftKeyboard.on_shown = func() -> bool:
		return keyboard_up[0]
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	game.menus.open_menu()

func _dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func _surface() -> LeagueScreen:
	_mind()
	return game.menus.league.screen

func _field_season() -> LeagueSeason:
	_mind()
	if season != null:
		season.close()
		season = null
	PLDatabase.close()
	var bytes := FileAccess.get_file_as_bytes(SAVE_DIR.path_join(PRISTINE))
	var dest := TEXT_SAVE_DIR.path_join("keyboard" + LeagueSave.EXT)
	var out := FileAccess.open(dest, FileAccess.WRITE)
	assert_true(out != null and not bytes.is_empty(), "the keyboard pristine was missing")
	out.store_buffer(bytes)
	out.close()
	var restored := LeagueSeason.open("keyboard")
	assert_not_null(restored, "the keyboard pristine did not reopen")
	season = restored
	return season

func _press(id: String) -> void:
	var wanted: String = str(PANEL_DOORS.get(id, id))
	var surface := _surface()
	for item in surface.buttons:
		if str(item["id"]) == wanted:
			surface.click(wanted)
			return
	if PANEL_DOORS.values().has(wanted):
		surface.click(wanted)
		return
	assert_true(false, "no button %s on %s" % [wanted, surface.mode])

func test_pressing_the_wizard_name_asks_for_the_keyboard_on_that_field() -> void:
	_mind()
	asked.clear()
	game.menus.league.open_wizard()
	var surface := _surface()
	var field := LeagueFieldFocus.field_rect(surface, LeagueFieldFocus.WIZARD)
	assert_gt(field.size.y, 0.0, "the wizard painted no name field")
	_press("name")
	assert_eq(asked.size(), 1, "pressing the name field did not ask for a keyboard")
	assert_eq(str(surface.focus.kind), LeagueFieldFocus.WIZARD, "the field did not take focus")
	assert_eq(str(asked[0]["text"]), str(surface.state.wizard["name"]),
		"the keyboard did not open on the name the field holds")
	assert_almost_eq((asked[0]["frame"] as Rect2).position.x, field.position.x * surface.ui_scale, 0.5,
		"the keyboard points at a different box than the one pressed")
	surface.pages.close()

func test_a_repaint_leaves_the_keyboard_alone_but_a_fresh_press_raises_it() -> void:
	_mind()
	game.menus.league.open_wizard()
	asked.clear()
	_press("name")
	assert_eq(asked.size(), 1, "the field did not take the keyboard")
	var surface := _surface()
	surface.text_key(0, "q".unicode_at(0))
	surface.refresh()
	assert_eq(asked.size(), 1, "a repaint restarted the keyboard under the player's hands")
	keyboard_up[0] = false
	_press("name")
	assert_eq(asked.size(), 2, "a field pressed again did not raise the keyboard again")
	surface.pages.close()

func test_the_keyboard_is_put_away_by_another_press_and_by_back() -> void:
	_mind()
	game.menus.league.open_wizard()
	_press("name")
	hidden[0] = 0
	_press("mode:real")
	var surface := _surface()
	assert_eq(hidden[0], 1, "pressing another door left the keyboard up")
	assert_eq(str(surface.focus.kind), "", "the field kept the keyboard after another press")
	_press("name")
	hidden[0] = 0
	surface.key(KEY_ESCAPE)
	LeagueBusy.tick(surface)
	assert_gte(hidden[0], 1, "BACK left the keyboard up")
	assert_eq(str(surface.focus.kind), "", "BACK did not release the field")

func test_the_wizard_opens_on_a_blank_field_and_types_a_fresh_name() -> void:
	_mind()
	game.menus.league.open_wizard()
	var surface := _surface()
	assert_eq(str(surface.state.wizard["name"]), "",
		"the wizard prefilled the field a player has to type into")
	asked.clear()
	_press("name")
	assert_eq(asked.size(), 1, "the blank name field did not take the keyboard")
	assert_eq(str(asked[0]["text"]), "", "the keyboard opened on text the player never typed")
	for ch in ["w", "i", "n", "t", "e", "r"]:
		assert_true(surface.text_key(0, ch.unicode_at(0)),
			"the blank field refused the character '%s'" % ch)
	assert_eq(str(surface.state.wizard["name"]), "Winter",
		"typing into the wizard did not start a fresh, capitalised name")
	assert_eq(LeagueStartSheet.save_name(str(surface.state.wizard["name"])), "Winter",
		"the season would be saved under the wizard's default instead of the typed name")
	surface.pages.close()

func test_a_soft_keyboards_characters_reach_the_name() -> void:
	_mind()
	game.menus.league.open_wizard()
	var surface := _surface()
	surface.state.wizard["name"] = ""
	_press("name")
	for ch in ["h", "e", "r", "o", "e", "s"]:
		assert_true(surface.text_key(0, ch.unicode_at(0)), "the field refused the character '%s'" % ch)
	assert_eq(str(surface.state.wizard["name"]), "Heroes", "the typed characters did not reach the name")
	surface.text_key(0, "2".unicode_at(0))
	surface.text_key(0, " ".unicode_at(0))
	surface.text_key(0, "x".unicode_at(0))
	assert_eq(str(surface.state.wizard["name"]), "Heroes2 x", "a digit or the space broke the name")
	for i in range(40):
		surface.text_key(0, "y".unicode_at(0))
	assert_lte(str(surface.state.wizard["name"]).length(), LeagueTextField.MAX_CHARS,
		"the name grew past the field's limit")
	surface.pages.close()

func test_a_physical_key_still_types_the_letter_printed_on_it() -> void:
	_mind()
	game.menus.league.open_wizard()
	var surface := _surface()
	surface.state.wizard["name"] = ""
	var ev := InputEventKey.new()
	ev.keycode = KEY_A
	ev.unicode = "A".unicode_at(0)
	ev.pressed = true
	assert_true(surface.text_key(ev.keycode, ev.unicode) == false,
		"the physical key was taken twice")
	surface.key(KEY_A)
	assert_eq(str(surface.state.wizard["name"]), "A", "the physical key did not reach the name")
	surface.pages.close()

func test_save_as_opens_the_keyboard_and_takes_a_typed_name() -> void:
	var field_season := _field_season()
	game.menus.league.show_season(field_season)
	_press("system")
	asked.clear()
	_press("sys:save")
	var surface := _surface()
	assert_true(bool(surface.state.sys["naming"]), "SAVE AS did not open its field")
	assert_eq(asked.size(), 1, "SAVE AS did not ask for the keyboard")
	assert_eq(str(asked[0]["text"]), str(surface.state.sys["name"]),
		"the keyboard did not open on the suggested name")
	for ch in ["o", "k"]:
		surface.text_key(0, ch.unicode_at(0))
	assert_true(str(surface.state.sys["name"]).to_lower().ends_with("ok"),
		"the typed characters did not reach the field")
	hidden[0] = 0
	_press("sys:cancel")
	assert_false(bool(surface.state.sys["naming"]), "CANCEL left the field open")
	assert_gte(hidden[0], 1, "the keyboard stayed up over a sheet with no field")
	surface.pages.close()

func test_committing_save_as_shuts_the_keyboard() -> void:
	var field_season := _field_season()
	game.menus.league.show_season(field_season)
	_press("system")
	_press("sys:save")
	hidden[0] = 0
	_press("sys:commit")
	var surface := _surface()
	assert_false(bool(surface.state.sys["naming"]), "SAVE left the field open")
	assert_gte(hidden[0], 1, "the keyboard stayed up after the copy was written")
	assert_eq(str(surface.focus.kind), "", "the field kept focus after the copy was written")
	surface.pages.close()

func test_the_shortlist_search_raises_its_keyboard_and_takes_text() -> void:
	var field_season := _field_season()
	game.menus.league.show_season(field_season)
	_press("interest")
	asked.clear()
	_press("interest:search")
	var surface := _surface()
	assert_eq(asked.size(), 1, "the search field did not ask for the keyboard")
	surface.text_key(0, "L".unicode_at(0))
	surface.text_key(0, "I".unicode_at(0))
	assert_eq(str(surface.state.interest_query), "li", "the typed characters did not reach the search")
	assert_eq(str(surface.focus.kind), LeagueFieldFocus.INTEREST, "the search did not take focus")
	surface.pages.close()

const PREFS := "user://test_league_search.cfg"

var search_game = null


func search_before_all() -> void:
	EntitySearch.invalidate()
	search_game = Node2D.new()
	search_game.set_script(load("res://scripts/main.gd"))
	add_child(search_game)
	search_game.menus.shell.prefs_path = PREFS
	search_game.menus.open_menu()


func search_after_all() -> void:
	if search_game != null:
		if search_game.menus.league != null:
			search_game.menus.league.close()
		search_game.queue_free()
		search_game = null
	EntitySearch.invalidate()
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


func _search_screen() -> LeagueScreen:
	return search_game.menus.league.screen


func search_hub() -> void:
	if search_wiki().is_open():
		search_wiki().close()
	search_game.menus.close()
	var previous: LeagueSeason = season if season != null else LeagueSeason.active
	var slug := LeagueSaveCatalog.slugify("Search Hub")
	var restored := TestSeasonMint.restore(SAVE_DIR, slug, TestSeasonMint.PRISTINE, previous)
	assert_not_null(restored, "could not restore the hub: %s" % LeagueSave.last_error)
	search_game.menus.league.show_season(restored)
	assert_eq(_search_screen().mode, LeagueScreen.MODE_HUB, "the hub did not open")
	if opened.has(previous):
		opened.erase(previous)
	season = restored
	var s := _search_screen()
	assert_eq(s.mode, LeagueScreen.MODE_HUB, "the hub did not open")
	s.search.prefs_path = PREFS
	s.search.load_prefs()
	s.refresh()


func search_type(text: String) -> void:
	for i in range(text.length()):
		var ev := InputEventKey.new()
		ev.keycode = text.unicode_at(i)
		ev.unicode = text.unicode_at(i)
		ev.pressed = true
		search_game._input(ev)
	LeagueBusy.run_to_end(_search_screen())


func search_key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	search_game._input(ev)
	LeagueBusy.run_to_end(_search_screen())


func search_wiki():
	return search_game.wiki_host

func test_the_hub_paints_the_field_and_typing_lists_the_manchester_clubs() -> void:
	search_hub()
	var s := _search_screen()
	assert_true(s.has_search(), "the hub has no search")
	assert_true(s.search.field_shown(), "a desktop hub did not open on the field")
	assert_false(s.search.field_rect() == Rect2(), "the field laid out no rect")
	s.search.focus()
	assert_true(s.search.list_open(), "focusing the field did not open its list")
	search_type("manchest")
	assert_gt(s.search.state.rows.size(), 0, "manchest listed nothing")
	var labels: Array = []
	var captions: Array = []
	for row in s.search.state.rows:
		labels.append(str(row["label"]))
		if str(row["label"]).begins_with("Manchester"):
			captions.append(str(row["caption"]))
	assert_true(labels.has("Manchester United"), "the Manchester clubs are missing: " + str(labels))
	assert_true(captions.has("PREMIER LEAGUE"), "a club row lost its competition")
	var doors: Array = []
	for item in s.buttons:
		if str(item["id"]).begins_with("search:row:"):
			doors.append(item)
	assert_gt(doors.size(), 0, "the list painted no pressable row")
	for item in doors:
		var rect: Rect2 = item["rect"]
		assert_lt(rect.end.y, s.design_vp().y, "a list row runs off the screen")
		assert_gte(rect.size.y, 16.0, "a list row is unreadable")

func test_enter_opens_the_highlighted_club_and_back_returns_to_the_search_hub() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("manchest")
	var want := str(s.search.state.rows[0]["id"])
	search_key(KEY_ENTER)
	assert_true(search_wiki().is_open(), "Enter did not open the encyclopedia")
	var top: Dictionary = search_wiki().screen.current()
	assert_eq(str(top["page"]), WikiModel.TEAM, "Enter opened another page")
	assert_eq(str(top["id"]), want, "Enter opened another club")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "the search pushed a season page")
	assert_eq(s.nav.depth(), 0, "the search leaked into the season's history")
	search_wiki().screen.click("back")
	assert_false(search_wiki().is_open(), "Back did not give the hub back")

func test_the_auto_open_history_grows_by_exactly_one_page() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	search_key(KEY_ENTER)
	assert_true(search_wiki().is_open(), "Enter did not open the encyclopedia")
	assert_eq(search_wiki().screen.stack.size(), 1, "a choice pushed more than one page")
	var chosen: Dictionary = search_wiki().screen.current()
	s.search.focus()
	search_type("chelsea")
	if s.search.state.rows.is_empty():
		return
	search_key(KEY_ENTER)
	assert_eq(search_wiki().screen.stack.size(), 2, "a second choice did not push one page")
	assert_ne(str(search_wiki().screen.current().get("id", "")), str(chosen.get("id", "")),
		"the second choice did not land on its own page")

func test_choosing_the_page_already_on_top_pushes_nothing() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	search_key(KEY_ENTER)
	var top: Dictionary = search_wiki().screen.current()
	var depth: int = search_wiki().screen.stack.size()
	s.search.focus()
	search_type(str(top.get("name", "")))
	search_key(KEY_ENTER)
	assert_eq(search_wiki().screen.stack.size(), depth, "choosing the top page pushed a duplicate")

func test_the_prefix_picks_a_type_and_the_chips_do_the_same() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("player:arn")
	assert_gt(s.search.state.rows.size(), 0, "the player prefix listed nothing")
	for row in s.search.state.rows:
		assert_eq(str(row["type"]), EntitySearch.PLAYER, "a typed query returned another type")
	SearchPress.chip(s.search, EntitySearch.CLUB)
	assert_gt(s.search.state.rows.size(), 0, "the CLUB chip listed nothing")
	for row in s.search.state.rows:
		assert_eq(str(row["type"]), EntitySearch.CLUB, "the CLUB chip did not filter")
	SearchPress.chip(s.search, "")
	assert_eq(str(s.search.state.type_filter), "", "the ALL chip did not clear the filter")

func test_the_esc_and_back_ladder_steps_one_rung_at_a_time() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	assert_true(s.search.list_open(), "the list did not open")
	search_key(KEY_ESCAPE)
	assert_false(s.search.list_open(), "Esc did not close the list")
	assert_eq(str(s.search.state.query), "ars", "closing the list threw the query away")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "closing the list walked the season back")
	search_key(KEY_ESCAPE)
	assert_false(s.search.focused, "Esc did not blur the field")
	assert_eq(str(s.search.state.query), "", "blurring kept the query")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "the second Esc walked the season back")

func test_arrow_cycling_wraps_and_enter_without_rows_does_nothing() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("zzzzzzzz")
	assert_eq(s.search.state.rows.size(), 0, "a miss listed a row")
	search_key(KEY_ENTER)
	assert_false(search_wiki().is_open(), "Enter on no rows opened a page")
	for i in range(8):
		search_key(KEY_BACKSPACE)
	assert_eq(str(s.search.state.query), "", "Backspace did not empty the field")
	search_type("a")
	var rows: int = s.search.state.rows.size()
	assert_gt(rows, 1, "the query listed fewer than two rows")
	search_key(KEY_UP)
	assert_eq(s.search.state.highlight, rows - 1, "the first Up did not wrap to the last row")
	search_key(KEY_DOWN)
	assert_eq(s.search.state.highlight, 0, "Down did not wrap to the first row")

func test_enter_never_answers_the_hubs_continue() -> void:
	search_hub()
	var s := _search_screen()
	var played := int(LeagueSeason.active.record.fixtures.played())
	s.search.focus()
	search_type("zzzzzzzz")
	search_key(KEY_ENTER)
	LeagueBusy.run_to_end(s)
	assert_eq(int(LeagueSeason.active.record.fixtures.played()), played,
		"Enter on an empty list advanced the clock")

func test_digits_and_w_s_type_instead_of_playing_or_scrolling() -> void:
	search_hub()
	var s := _search_screen()
	var scroll: float = s.body.scroll
	s.search.focus()
	search_type("w1")
	assert_eq(str(s.search.state.query), "w1", "W or a digit did not type")
	assert_almost_eq(s.body.scroll, scroll, 0.5, "W scrolled the body under the field")

func test_a_slash_and_cmd_k_take_the_field() -> void:
	search_hub()
	var s := _search_screen()
	var slash := InputEventKey.new()
	slash.keycode = KEY_SLASH
	slash.pressed = true
	search_game._input(slash)
	assert_true(s.search.focused, "a slash did not focus the search")
	search_key(KEY_ESCAPE)
	search_key(KEY_ESCAPE)
	assert_false(s.search.focused, "Esc did not let the field go")
	var combo := InputEventKey.new()
	combo.keycode = KEY_K
	combo.meta_pressed = true
	combo.pressed = true
	search_game._input(combo)
	assert_true(s.search.focused, "Cmd-K did not focus the search")
	search_key(KEY_ESCAPE)
	search_key(KEY_ESCAPE)

func test_the_search_hint_names_the_modifier_this_host_can_press() -> void:
	assert_eq(SearchOverlay.hint_text(true), "Search the world",
		"a touch hint named a keyboard key")
	var want := "Search the world   /   " + DisplayCaps.primary_shortcut("K")
	assert_eq(SearchOverlay.hint_text(false), want,
		"the desktop hint did not name the host shortcut")
	if OS.get_name() != "macOS":
		assert_false(SearchOverlay.hint_text(false).contains("⌘"),
			"a non-Mac host was told to press Command")
	search_hub()
	var s := _search_screen()
	assert_true(s.search.field_shown(), "the desktop hub hid its field")
	assert_eq(s.search.overlay._field.hint.text, want, "the painted field hint named another key")

func test_the_search_caret_tracks_the_painted_query_width() -> void:
	search_hub()
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var lifted: int = ChromeDensity.read_size(12)
	assert_gt(lifted, 12, "the retina fixture never lifted the query")
	var s := _search_screen()
	s.search.focus()
	search_type("manchester")
	s.refresh()
	var field: SearchOverlayField = s.search.overlay._field
	assert_true(field.caret.visible, "a focused query drew no caret")
	assert_eq(field.text.get_theme_font_size("font_size"), lifted,
		"the query painted at the design size on a dense display")
	var typed_w: float = UiTheme.medium().get_string_size(field.text.text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, lifted).x
	assert_almost_eq(field.caret.position.x, field.text.position.x + typed_w + 1.0, 0.5,
		"the caret left a gap after the painted query")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)

func test_the_clear_door_beats_the_field_and_empties_the_query() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("man")
	s.refresh()
	var field: SearchOverlayField = s.search.overlay._field
	assert_true(field.clear.visible, "a typed query hid its clear door")
	var clear := Rect2(field.clear.position, field.clear.size)
	assert_true(s.search.field_rect().has_point(clear.get_center()),
		"the clear door sits outside the field")
	assert_eq(s.button_at(clear.get_center()), "search:clear",
		"a press on the clear glyph focused the field instead")
	assert_true(SearchPress.press(s.search, "search:clear"), "the clear door was ignored")
	assert_eq(s.search.state.query, "", "clear left the typed query in place")
	assert_false(field.clear.visible, "clear stayed painted after emptying")

func test_a_phone_hides_the_field_behind_a_door_and_opens_it_on_tap() -> void:
	search_hub()
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	var s := _search_screen()
	s.touch = true
	s.search.load_prefs()
	assert_false(s.search.field_shown(), "a phone with no preference opened on the field")
	assert_true(s.search.door_shown(), "a phone has no magnifier door")
	s.refresh()
	var door: Rect2 = SearchBand.door_rect(s.design_vp())
	assert_false(door == Rect2(), "the phone door laid out no rect")
	assert_gte(door.size.x, 44.0, "the magnifier door is narrower than a finger")
	assert_gte(door.size.y, 44.0, "the magnifier door is shorter than a finger")
	var found := false
	for item in s.buttons:
		if str(item["id"]) == "search:door":
			found = true
	assert_true(found, "the phone door is not pressable")
	assert_eq(s.button_at(door.get_center()), "search:door",
		"a tap on the magnifier reaches no door")
	s.click("search:door")
	assert_true(s.search.field_shown(), "the door did not open the field")
	var field: Rect2 = s.search.field_rect()
	assert_gte(field.size.y, 44.0, "the phone field is shorter than a finger")
	s.touch = false
	s.search.collapse()

func test_a_phone_magnifier_is_reachable_on_every_season_sheet() -> void:
	search_hub()
	var s := _search_screen()
	s.touch = true
	s.search.load_prefs()
	for mode in [LeagueScreen.MODE_HUB, LeagueScreen.MODE_TABLE, LeagueScreen.MODE_STATS]:
		s.mode = mode
		s.search.collapse()
		s.refresh()
		var door: Rect2 = SearchBand.door_rect(s.design_vp())
		assert_false(door == Rect2(), "the %s sheet lost its magnifier" % mode)
		assert_eq(s.button_at(door.get_center()), "search:door",
			"the magnifier is dead on the %s sheet" % mode)
		s.click("search:door")
		assert_true(s.search.field_shown(), "the %s magnifier did not open the field" % mode)
	s.touch = false
	s.search.collapse()
	s.mode = LeagueScreen.MODE_HUB
	s.refresh()

func test_the_collapse_preference_is_stored_and_read_back() -> void:
	search_hub()
	var s := _search_screen()
	s.search.collapse()
	assert_false(Prefs.load_search(false, PREFS), "the collapse preference was not stored")
	s.search.expand()
	assert_true(Prefs.load_search(false, PREFS), "the expand preference was not stored")

func test_the_field_clears_every_header_door_on_every_sheet() -> void:
	search_hub()
	var s := _search_screen()
	s.search.load_prefs()
	s.refresh()
	var bold: Font = UiChrome.fonts()["bold"]
	var poses := [LeagueScreen.MODE_HUB, LeagueScreen.MODE_TABLE, LeagueScreen.MODE_STATS,
		LeagueScreen.MODE_INTEREST, LeagueScreen.MODE_TRANSFERS, LeagueScreen.MODE_JOBS]
	for mode in poses:
		s.mode = mode
		s.refresh()
		var lane: Array = s.search.lanes(s.design_vp(), s.touch, s.search_right())
		var field: Rect2 = lane[0]
		var door: Rect2 = lane[1]
		assert_false(field == Rect2(), "no field on the %s sheet" % mode)
		assert_true(door == Rect2(), "a desktop %s sheet painted the magnifier" % mode)
		var right: float = s.search_right()
		var band: Dictionary = LeagueExtra.search_lanes(s.design_vp(), bold, "PAGE NAME",
			"15/AUG/2026 · 0 OF 380 PLAYED", right, s.touch, true)
		var title: Rect2 = band["title_rect"]
		assert_lte(title.end.x, field.position.x - 12.0,
			"the %s title runs under the field" % mode)
		assert_gte(title.position.x, LeagueExtra.back_rect(s.touch).end.x,
			"the %s title starts on BACK" % mode)
		s.mode = LeagueScreen.MODE_HUB

func test_the_wizard_field_clears_create_season() -> void:
	search_hub()
	var s := _search_screen()
	s.search.load_prefs()
	s.mode = LeagueScreen.MODE_WIZARD
	s.refresh()
	var field: Rect2 = s.search.field_rect()
	assert_false(field == Rect2(), "the wizard laid out no search field")
	var door := Rect2()
	for item in s.buttons:
		if str(item.get("id", "")) == "create":
			door = item["rect"]
	assert_false(door == Rect2(), "the wizard laid out no CREATE SEASON")
	assert_false(field.intersects(door), "the search field covers CREATE SEASON")
	assert_almost_eq(s.search_right(),
		LeagueExtra.primary_right(s.design_vp(), LeagueStartSheet.CREATE_W, s.touch), 0.01,
		"the wizard's search lane does not reserve its header door")

func test_a_header_search_list_stops_at_the_fold() -> void:
	search_hub()
	var s := _search_screen()
	s.search.load_prefs()
	s.search.focus()
	search_type("a")
	var list: Rect2 = s.search_layer.list_rect()
	var field: Rect2 = s.search.field_rect()
	assert_gt(list.position.y, field.position.y, "the list sits above its own field")
	assert_gte(list.position.y, field.end.y, "the list covers the field it answers")
	assert_lte(list.end.y, s.design_vp().y, "the list runs off the bottom")
	var seen := 0
	for item in s.buttons:
		if not str(item["id"]).begins_with("search:row:"):
			continue
		seen += 1
		var rect: Rect2 = item["rect"]
		assert_true(list.has_point(rect.position) and list.has_point(rect.end - Vector2(0.5, 0.5)),
			"a row paints outside the list skin")
	assert_gt(seen, 0, "no row is pressable")

func test_a_press_outside_keeps_the_list_from_swallowing_the_body() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	var before: float = s.body.scroll
	s.scroll_by(400.0)
	assert_almost_eq(s.body.scroll, before, 0.5, "the body scrolled under an open list")
	s.click("search:outside")
	s.scroll_by(400.0)
	assert_true(s.body.scroll > before or s.body.max_scroll() == 0.0,
		"the body never scrolled once the list closed")

func test_a_dialog_takes_the_press_before_the_field() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	assert_true(s.search.list_open(), "the list did not open")
	var outside := Vector2(s.design_vp().x - 40.0, s.design_vp().y - 40.0)
	assert_eq(s.button_at(outside), "search:outside", "a press outside the list fell through")
	s.click("search:outside")
	assert_false(s.search.list_open(), "a press outside did not close the list")
	assert_eq(str(s.search.state.query), "ars", "a press outside threw the query away")

func test_wiki_search_opens_another_page_from_the_encyclopedia() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("ars")
	search_key(KEY_ENTER)
	assert_true(search_wiki().is_open(), "Enter did not open the encyclopedia")
	var ws = search_wiki().screen
	ws.search.prefs_path = PREFS
	ws.search.load_prefs()
	ws.search.focus()
	assert_true(ws.search.list_open(), "focusing the wiki field did not open its list")
	assert_true(SearchKeys.unicode(ws.search, "c".unicode_at(0)), "wiki search did not take a letter")
	assert_true(SearchKeys.unicode(ws.search, "h".unicode_at(0)), "wiki search did not take a second letter")
	assert_gt(ws.search.state.rows.size(), 0, "wiki search listed nothing")
	var want := str(ws.search.state.rows[0]["id"])
	assert_true(SearchKeys.accept(ws.search), "wiki search did not accept a row")
	assert_eq(str(ws.current().get("id", "")), want, "wiki search opened another page")
	assert_true(WikiSearch.pick(ws, {"type": EntitySearch.CLUB, "id": "ENG-MUN1"}),
		"WikiSearch could not push a club")
	assert_false(WikiSearch.pick(ws, {"type": "nope", "id": "x"}),
		"WikiSearch accepted a bad hit")
	assert_gte(WikiSearch.right(ws), 0.0, "wiki search right lane is negative")
	ws.touch = true
	assert_gt(WikiSearch.right(ws), 0.0, "a phone wiki has no search right lane")
	ws.touch = false
	ws.search.blur()

func test_search_keys_and_press_cover_the_peeled_edges() -> void:
	var bare := SearchFocus.new()
	assert_false(SearchKeys.wants_focus(KEY_SLASH, 0, true), "typing still wanted focus")
	assert_false(SearchKeys.code(bare, KEY_A), "an unbound focus typed a letter")
	assert_false(SearchKeys.unicode(bare, "a".unicode_at(0)), "an unbound focus took unicode")
	assert_false(SearchKeys.key(bare, KEY_DOWN), "an unbound focus moved the list")
	assert_false(SearchKeys.ladder(bare, KEY_ESCAPE), "an unbound focus laddered")
	assert_false(SearchKeys.accept(bare), "an unbound focus accepted")
	SearchPress.chip(bare, EntitySearch.CLUB)
	assert_false(SearchPress.press(bare, "search:clear"), "an unbound focus took a press")
	assert_false(SearchPress.press(bare, "nope"), "a non-search id was handled")
	assert_false(SearchPress.handles("x"), "a non-search id was claimed")
	search_hub()
	var s := _search_screen()
	s.search.focus()
	assert_false(SearchKeys.code(s.search, KEY_BACKSPACE), "empty backspace still cut")
	assert_true(SearchKeys.code(s.search, KEY_A), "a letter did not type through SearchKeys.code")
	assert_eq(str(s.search.state.query), "A", "SearchKeys.code did not keep the letter")
	assert_false(SearchKeys.code(s.search, KEY_F1), "a non-typeable code still typed")
	assert_false(SearchKeys.unicode(s.search, 1), "a control unicode was taken")
	s.search.state.expanded = false
	assert_true(SearchKeys.unicode(s.search, "b".unicode_at(0)), "unicode did not expand the field")
	assert_true(s.search.state.expanded, "unicode left the field collapsed")
	s.search.state.open = false
	assert_false(SearchKeys.key(s.search, KEY_DOWN), "a closed list still moved")
	assert_false(SearchKeys.key(s.search, KEY_F1), "an unknown list key was claimed")
	var prev_pick: Callable = s.search.on_pick
	s.search.on_pick = func(_hit: Dictionary) -> bool:
		return false
	s.search.state.query = "ars"
	s.search.state.changed()
	assert_gt(s.search.state.rows.size(), 0, "a refuse-pick query listed nothing")
	assert_false(SearchKeys.accept(s.search), "a refusing pick still accepted")
	s.search.on_pick = prev_pick
	s.search.blur()
	s.search.focus()
	for _i in range(8):
		SearchKeys.code(s.search, KEY_BACKSPACE)
	assert_true(SearchKeys.unicode(s.search, "a".unicode_at(0)), "unicode refused a")
	assert_true(SearchKeys.unicode(s.search, "r".unicode_at(0)), "unicode refused r")
	assert_true(SearchKeys.unicode(s.search, "s".unicode_at(0)), "unicode refused s")
	assert_gt(s.search.state.rows.size(), 0, "ars listed nothing before Enter")
	assert_true(SearchKeys.key(s.search, KEY_ENTER), "Enter via SearchKeys.key failed")
	assert_true(search_wiki().is_open(), "Enter via SearchKeys.key did not open the encyclopedia")
	var ws = search_wiki().screen
	ws.search.prefs_path = PREFS
	ws.search.load_prefs()
	ws.search.focus()
	assert_true(ws.input.text_key(0, "m".unicode_at(0)), "wiki text_key refused a letter")
	assert_true(ws.input.text_key(KEY_BACKSPACE, 0), "wiki text_key refused backspace")
	var miss := InputEventKey.new()
	miss.keycode = KEY_A
	miss.pressed = true
	assert_false(ws.input.shortcut(miss), "a plain letter still took the wiki shortcut")
	ws.search.focus()
	assert_true(SearchKeys.unicode(ws.search, "m".unicode_at(0)), "wiki unicode refused m")
	assert_true(SearchKeys.unicode(ws.search, "a".unicode_at(0)), "wiki unicode refused a")
	assert_true(SearchKeys.unicode(ws.search, "n".unicode_at(0)), "wiki unicode refused n")
	assert_true(ws.input.edge(KEY_DOWN), "wiki edge did not move the list")
	assert_true(ws.input.edge(KEY_LEFT), "wiki edge did not keep a field key")
	assert_true(ws.input.edge(KEY_ESCAPE), "wiki edge did not close the list")
	ws.click("search:field")
	assert_true(ws.search.focused, "wiki search:field did not focus")
	ws.search.state.expanded = false
	ws.touch = true
	SearchPress.chip(ws.search, EntitySearch.PLAYER)
	assert_true(ws.search.state.expanded, "chip left a phone field collapsed")
	assert_eq(str(ws.search.state.type_filter), EntitySearch.PLAYER, "chip did not set the type")
	assert_true(SearchPress.press(ws.search, "search:collapse"), "collapse was ignored")
	assert_false(ws.search.state.expanded, "collapse left the phone field open")
	ws.touch = false
	ws.search.load_prefs()
	ws.search.focus()
	assert_true(SearchKeys.unicode(ws.search, "a".unicode_at(0)), "wiki unicode refused a short query")
	assert_gt(ws.search.state.rows.size(), 0, "a short wiki query listed nothing")
	assert_true(SearchPress.press(ws.search, "search:row:0"), "a wiki row press was ignored")
	assert_false(SearchPress.press(ws.search, "search:mystery"), "a mystery search id was handled")
	ws.search.blur()

func test_search_hold_and_pick_edges_and_a_second_entity() -> void:
	search_hub()
	var s := _search_screen()
	assert_eq(SearchHold.club_at(null, Vector2.ZERO), "", "a null screen held a club")
	assert_eq(SearchHold.club_at(s, Vector2.ZERO), "", "a closed list held a club")
	s.search.focus()
	search_type("manchest")
	var club_row := -1
	var club_id := ""
	for i in range(s.search.state.rows.size()):
		var row: Dictionary = s.search.state.rows[i]
		if str(row.get("type", "")) == EntitySearch.CLUB:
			club_row = i
			club_id = str(row.get("id", ""))
			break
	assert_gte(club_row, 0, "manchest listed no club")
	s.search.state.mark(club_row)
	s.refresh()
	var point := Vector2.ZERO
	for item in s.buttons:
		if str(item["id"]) == "search:row:%d" % club_row:
			var rect: Rect2 = item["rect"]
			point = rect.position + rect.size * 0.5
			break
	assert_ne(point, Vector2.ZERO, "the club row painted no pressable centre")
	assert_eq(SearchHold.club_at(s, point), club_id, "SearchHold missed the club under the pointer")
	var player_point := Vector2(-50, -50)
	assert_eq(SearchHold.club_at(s, player_point), "", "a miss held a club")
	assert_eq(LeagueSearchPick.page_of({"type": EntitySearch.PLAYER}), WikiModel.PLAYER,
		"a player hit lost its page")
	assert_eq(LeagueSearchPick.page_of({"type": "nope"}), "", "a bad hit got a page")
	assert_false(LeagueSearchPick.open(s, {"type": EntitySearch.CLUB, "id": ""}),
		"an empty id opened a page")
	assert_true(SearchKeys.accept(s.search), "accept did not open the encyclopedia")
	assert_true(search_wiki().is_open(), "accept did not open the encyclopedia")
	s.entity_requested.emit(WikiModel.TEAM, "ENG-LIV1")
	assert_eq(str(search_wiki().screen.current().get("id", "")), "ENG-LIV1",
		"a second entity did not push over the open encyclopedia")
	var depth: int = search_wiki().screen.stack.size()
	s.entity_requested.emit(WikiModel.TEAM, "ENG-LIV1")
	assert_eq(search_wiki().screen.stack.size(), depth, "choosing the open page pushed a duplicate")

func test_a_corrupt_search_pref_falls_back() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "search_open", "maybe")
	cfg.save(PREFS)
	assert_true(Prefs.load_search(false, PREFS), "a corrupt desktop pref did not fall back")
	assert_false(Prefs.load_search(true, PREFS), "a corrupt phone pref did not fall back")
