extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_surface")
var CACHE_DIR := TestScratch.dir("cache_test_league_surface")
const SEED := 411
var TEXT_SAVE_DIR := TestScratch.dir("saves_test_league_surface_fields")
var TEXT_CACHE_DIR := TestScratch.dir("cache_test_league_surface_fields")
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
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := TestWorldCache.open("Doors Season", "generated", "", SEED)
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
		if screen.input.watch_confirm != null:
			screen.input.watch_confirm.clear()
	if season != null:
		season.close()
		season = null
	SoftKeyboard.on_show = Callable()
	SoftKeyboard.on_hide = Callable()
	SoftKeyboard.on_shown = Callable()
	asked.clear()
	keyboard_up[0] = false
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.cache_dir = CACHE_DIR
	PLDatabase.close()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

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
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR, TEXT_SAVE_DIR, TEXT_CACHE_DIR]:
		TestScratch.clear(folder)

func _hub() -> void:
	if screen.input.watch_confirm != null:
		screen.input.watch_confirm.clear()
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


func _plan_pending() -> Dictionary:
	for fx in season.plan():
		if str(fx["status"]) == "pending":
			return fx
	return {}

func _fresh() -> LeagueSeason:
	var restored := TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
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
	var vp: Vector2 = screen.design_vp()
	var hidden: float = StatusBarLayout.content_bottom(vp, 0.0, UiTheme.medium(), false)
	var content: float = StatusBarLayout.content_bottom(vp, 0.0, UiTheme.medium(), true)
	var bar_only: float = hidden - content
	assert_almost_eq(screen.body.bottom_bar, bar_only, 0.01,
		"the calendar did not reserve its status bar")
	screen.click("podium")
	assert_eq(screen.mode, LeagueScreen.MODE_PODIUM, "the podium door did not open the podium")
	assert_almost_eq(screen.body.bottom_bar,
		bar_only + LeaguePodiumSheet.BAR_H - 14.0 + StatusBarLayout.CLEAR, 0.01,
		"the podium let its rows run under the footer buttons")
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
	var fx := _plan_pending()
	season.set_watch(str(fx["id"]), true)
	fx = season.record.fixtures.one(str(fx["id"]))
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

func test_a_followed_watch_asks_before_it_turns_off() -> void:
	_hub()
	var fx := _plan_pending()
	var fixture_id := str(fx["id"])
	var club := str(fx["home_club_id"])
	assert_true(season.set_interest(club, true), "the club was not followed")
	screen.refresh()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"the followed fixture is not on Watch")
	screen.click("toggle:" + fixture_id)
	assert_true(screen.input.watch_confirm.is_open(), "the followed chip skipped the confirm")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"the confirm cleared Watch before it was answered")
	screen.click("watch:cancel")
	assert_false(screen.input.watch_confirm.is_open(), "CANCEL left the confirm open")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1,
		"CANCEL cleared Watch")
	screen.click("toggle:" + fixture_id)
	screen.click("watch:match")
	screen.click("watch:confirm")
	assert_false(screen.input.watch_confirm.is_open(), "CONFIRM left the sheet open")
	var row := season.record.fixtures.one(fixture_id)
	assert_eq(int(row["watched"]), 0, "this-match-only left the tie on Watch")
	assert_eq(str(row["watch_choice"]), "auto", "this-match-only lost the marker")
	assert_true(LeagueInterest.watch_pref(season.save, club),
		"this-match-only changed the club preference")
	season.record.interest.force_watch()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"re-sync re-forced Watch over this-match-only")


func test_a_whole_club_choice_sets_the_preference_and_clears_the_ties() -> void:
	_hub()
	var fx := _plan_pending()
	var fixture_id := str(fx["id"])
	var club := str(fx["home_club_id"])
	assert_true(season.set_interest(club, true), "the club was not followed")
	screen.refresh()
	screen.click("toggle:" + fixture_id)
	screen.click("watch:club:" + club)
	screen.click("watch:confirm")
	assert_false(LeagueInterest.watch_pref(season.save, club),
		"the club preference stayed Watch")
	for open in _open_fixtures(club):
		var row := season.record.fixtures.one(str(open["id"]))
		assert_eq(int(row["watched"]), 0, "Auto for the club left a tie on Watch")
		assert_eq(str(row["watch_choice"]), "unset", "Auto for the club left a marker")
	assert_true(bool(InterestConstraints.scan("interest").get("ok", false)),
		"the club bulk left the oracle red")


func test_two_followed_sides_offer_both_club_choices_and_both_can_be_picked() -> void:
	_hub()
	var fx := _plan_pending()
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	assert_true(season.set_interest(home, true), "the home club was not followed")
	assert_true(season.set_interest(away, true), "the away club was not followed")
	screen.refresh()
	screen.click("toggle:" + fixture_id)
	assert_true(screen.input.watch_confirm.is_open(), "two followed sides skipped the confirm")
	assert_gt(screen.input.watch_confirm.rect_for("club:" + home).size.x, 0.0,
		"the home club has no whole-club choice")
	assert_gt(screen.input.watch_confirm.rect_for("club:" + away).size.x, 0.0,
		"the away club has no whole-club choice")
	screen.click("watch:club:" + home)
	screen.click("watch:club:" + away)
	screen.click("watch:confirm")
	assert_false(LeagueInterest.watch_pref(season.save, home),
		"the home preference stayed Watch")
	assert_false(LeagueInterest.watch_pref(season.save, away),
		"the away preference stayed Watch")
	var row := season.record.fixtures.one(fixture_id)
	assert_eq(int(row["watched"]), 0, "both Auto sides left the tie on Watch")
	assert_eq(str(row["watch_choice"]), "unset", "the bulk left a marker")


func test_desktop_hover_lights_the_watch_confirm_row_on_the_hub() -> void:
	_hub()
	var fx := _plan_pending()
	var fixture_id := str(fx["id"])
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	assert_true(season.set_interest(home, true), "the home club was not followed")
	assert_true(season.set_interest(away, true), "the away club was not followed")
	screen.refresh()
	screen.click("toggle:" + fixture_id)
	var confirm: LeagueWatchConfirm = screen.input.watch_confirm
	assert_true(confirm.is_open(), "two followed sides skipped the confirm")
	screen.touch = false
	screen.mouse = confirm.rect_for("club:" + away).get_center()
	screen._process(0.0)
	assert_true((confirm._options[2] as TickButton).hover,
		"hovering the away row on the hub did not light it")
	assert_eq(confirm.focus, 0, "hovering the away row moved keyboard focus")
	screen.click("watch:club:" + home)
	assert_eq(confirm._body_label.text,
		"%s v %s — %s still prefers Watch, so this match stays Watch." % [
			str(fx["home_abbr"]), str(fx["away_abbr"]), str(fx["away_abbr"])],
		"the real watch confirm gave no watch-wins warning")
	screen.click("watch:cancel")


func test_watch_on_for_a_followed_fixture_skips_the_confirm_and_keeps_auto_preference() -> void:
	_hub()
	var fx := _plan_pending()
	var fixture_id := str(fx["id"])
	var club := str(fx["home_club_id"])
	assert_true(season.set_interest(club, true), "the club was not followed")
	assert_true(LeagueInterest.set_club_watch(season.save, club, false),
		"Auto for the club was refused")
	screen.refresh()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"the single-match setup left the tie on Watch")
	screen.click("toggle:" + fixture_id)
	assert_false(screen.input.watch_confirm.is_open(), "turning Watch on asked a question")
	var row := season.record.fixtures.one(fixture_id)
	assert_eq(int(row["watched"]), 1, "the single-match Watch did not land")
	assert_eq(str(row["watch_choice"]), "watch", "the single-match Watch lost its marker")
	assert_false(LeagueInterest.watch_pref(season.save, club),
		"the single-match Watch reset the club preference")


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
	var stale := LeagueSaveBoot.open(copied)
	assert_not_null(stale, "the legacy copy did not reopen")
	stale.put_meta("name", name)
	LeagueSaveBoot.close()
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
	LeagueDoors.go(screen, LeagueScreen.MODE_TRANSFERS)
	screen.refresh()
	screen.body.scroll_to(screen.body.max_scroll())
	screen.click("transfer:news")
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS_HUB, "transfer news did not open")
	assert_eq(screen.body.scroll, 0.0, "the feed kept the transfer hub's scroll")
	for door in screen.body.doors():
		assert_false(str((door as Dictionary).get("id", "")).begins_with("transfer:"),
			"the feed kept a transfer hub door")
	assert_false(LeagueMarketDoors.press(screen, "nope"), "an unknown market id was claimed")
	LeagueMarketDoors.god(screen, "nocolon")
	assert_true(LeagueMarketDoors.rewrite_terms("missing").is_empty(),
		"a missing deal still yielded rewrite terms")
	var held := screen.season
	screen.season = null
	LeagueSaveDoors.start_season(screen)
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS_HUB, "a null season start moved the surface")
	screen.season = held
	screen.click("deal:")
	assert_eq(screen.mode, LeagueScreen.MODE_NEWS_HUB, "an empty deal id left the news sheet")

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
	PLDatabase.invalidate_caches()
	LeagueSeasonDoors.press_fixture(screen, str(fx["id"]))
	await _settle()
	assert_eq(asked, [], "a short fixture opened a live match")
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a short fixture did not open its report")
	for id in ids:
		PLDatabase.execute("UPDATE player SET club_id = ? WHERE id = ?;", [club, str(id)])
	PLDatabase.invalidate_caches()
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
	screen.state.stats_filter["tab"] = "matchdays"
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
	var league := int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_fixture WHERE competition_id = 'PL' "
		+ "AND status <> 'played' AND (home_club_id = ? OR away_club_id = ?);",
		[club_id, club_id]).get("n", 0))
	assert_eq(league, 38, "a generated season does not give the club 38 league games")
	var open := _open_fixtures(club_id).size()
	assert_gt(open, 38, "the pre-season friendlies are missing from the club's calendar")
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

func test_a_followed_club_s_game_can_be_switched_to_auto() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var open := _open_fixtures(club_id)
	var fixture_id := str(open[0]["id"])
	assert_true(season.set_watch(fixture_id, false), "a followed fixture refused Auto")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"the Auto did not write the flag")
	season.record.interest.force_watch()
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 0,
		"re-sync re-forced Watch over the player's Auto")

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
	assert_eq(_watched(club_id), _open_fixtures(club_id).size(),
		"the reopened save left the followed club's games on Auto")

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
	assert_false(chip.is_empty(), "the followed game lost its watch chip")
	assert_eq(str(chip["id"]), "toggle:" + str(view["plan"][0]["id"]),
		"the followed game lost its watch door")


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
	TestScratch.save_dir = TEXT_SAVE_DIR
	TestScratch.clear(TEXT_SAVE_DIR)
	TestScratch.clear(TEXT_CACHE_DIR)
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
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
	game = TestShellHost.new()
	add_child(game)
	game.menus.open_menu()

func _dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func test_every_screen_mode_rides_one_pose_registry() -> void:
	var screen := LeagueScreen.new()
	var consts: Dictionary = screen.get_script().get_script_constant_map()
	var modes := 0
	for name in consts:
		if not str(name).begins_with("MODE_"):
			continue
		modes += 1
		var mode := str(consts[name])
		var pose: LeaguePose = screen.poses.of(mode)
		assert_not_null(pose, "%s has no pose" % name)
		if pose == null:
			continue
		assert_not_null(pose.sheet, "%s resolves no sheet" % name)
		assert_true(pose.layout.is_valid(), "%s names a missing layout" % name)
		assert_true(pose.chrome.is_valid(), "%s names a missing chrome" % name)
		if pose.layer.is_valid():
			assert_true(pose.sheet.has_method(pose.layer.get_method()),
				"%s names a missing layer" % name)
		var build := LeaguePose.build_of(mode)
		assert_true(LeagueViewBuilders.BUILDERS.has(build),
			"%s names no view builder" % name)
		assert_true(LeagueViewBuilders.BUILDERS[build] is Callable,
			"%s builder is not callable" % name)
		var reading := LeagueView.panel_reading(mode)
		assert_eq(pose.reading(), reading, "%s reading drifted out of the pose" % name)
		assert_true(LeaguePose.METADATA.has(mode), "%s left the metadata table" % name)
	assert_eq(modes + 1, screen.poses.size(), "a screen mode left the pose registry")
	var setup: LeaguePose = screen.poses.of("setup")
	assert_not_null(setup, "setup has no pose")
	assert_eq(LeaguePose.build_of("setup"), "setup", "setup names another builder")
	assert_true(setup.sheet is LeagueSetupSheet, "setup resolves another sheet")
	assert_null(screen.poses.of(""), "an unknown mode minted a pose")
	assert_eq(LeagueView.panel_reading(""), "", "an unknown mode named a drawer row")
	assert_true(LeagueView.header_primary(LeagueScreen.MODE_HUB), "the hub lost its primary door")
	assert_false(LeagueView.header_primary(LeagueScreen.MODE_STATS),
		"a stats page claimed a primary door")
	screen.free()


func test_the_load_screen_runs_its_own_sheet_not_the_wizard() -> void:
	var screen := LeagueScreen.new()
	var pose: LeaguePose = screen.poses.of(LeagueScreen.MODE_LOAD)
	assert_not_null(pose, "the load screen left the pose registry")
	if pose == null:
		screen.free()
		return
	assert_is(pose.sheet, screen.sheets.load_sheet,
		"the load pose went back to borrowing the wizard sheet")
	assert_false(screen.sheets.load_sheet == screen.sheets.start,
		"load and wizard share one sheet again")
	screen.free()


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
	var dest := TEXT_SAVE_DIR.path_join("keyboard.sqlite")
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
	search_game = TestShellHost.new()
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
	assert_not_null(restored, "could not restore the hub: %s" % LeagueSaveErrors.last)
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

func test_the_collapse_preference_is_stored_and_read_back() -> void:
	search_hub()
	var s := _search_screen()
	s.search.collapse()
	assert_false(Prefs.load_search(false, PREFS), "the collapse preference was not stored")
	s.search.expand()
	assert_true(Prefs.load_search(false, PREFS), "the expand preference was not stored")

func test_the_table_search_lane_clears_its_header_actions_and_caption() -> void:
	search_hub()
	var s := _search_screen()
	s.search.load_prefs()
	s.mode = LeagueScreen.MODE_TABLE
	s.refresh()
	var has_finals := LeagueTableViewBuilder.has_finals(s)
	assert_almost_eq(s.search_right(),
		LeagueTableChrome.header_right(s.design_vp(), s.touch, has_finals), 0.01,
		"the table search lane ignores its header actions")
	var bold: Font = UiChrome.fonts()["bold"]
	for finals in [false, true]:
		for touch in [false, true]:
			for width in [700.0, 800.0, 900.0, 960.0, 1000.0, 1100.0, 1280.0, 1600.0]:
				var vp := Vector2(width, 900.0)
				var right := LeagueTableChrome.header_right(vp, touch, finals)
				var field := SearchBand.field_rect(vp, touch, right, true, 0.0, true)
				var actions: Dictionary = LeagueTableChrome.header_actions(vp, touch, finals)
				var buttons: Array = [actions["detail"], actions["rules"]]
				if finals:
					buttons.append(actions["finals"])
				for button in buttons:
					assert_false(field.intersects(button as Rect2),
						"the table search field covers a header action at %s finals=%s touch=%s: %s and %s" % [
							str(vp), str(finals), str(touch), str(field), str(button)])
				LeagueExtra.band_field = field if not touch else Rect2()
				LeagueExtra.band_door = SearchBand.door_rect(vp, false) if touch else Rect2()
				var band: Dictionary = LeagueExtra.search_lanes(vp, bold, "LEAGUE TABLE",
					"Premier League · 15/AUG/2026", right, touch, true)
				var title: Rect2 = band["title_rect"]
				var caption: Rect2 = band["caption_rect"]
				for button in buttons:
					assert_lte(title.end.x, (button as Rect2).position.x,
						"the table title runs under a header action at %s finals=%s touch=%s" % [
							str(vp), str(finals), str(touch)])
					if caption != Rect2():
						assert_lte(caption.end.x, (button as Rect2).position.x,
							"the table caption runs under a header action at %s finals=%s touch=%s" % [
								str(vp), str(finals), str(touch)])
				if caption != Rect2() and field != Rect2():
					assert_false(caption.intersects(field),
						"the table caption sits under the search field at %s" % str(vp))
					assert_false(title.intersects(field),
						"the table title sits under the search field at %s" % str(vp))
	LeagueExtra.release()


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

func test_a_corrupt_search_pref_falls_back() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "search_open", "maybe")
	cfg.save(PREFS)
	assert_true(Prefs.load_search(false, PREFS), "a corrupt desktop pref did not fall back")
	assert_false(Prefs.load_search(true, PREFS), "a corrupt phone pref did not fall back")

func _friendlies_hub_state(plan: Array, touch: bool = false) -> Dictionary:
	var doors := {"FRE": "comp:FRE", "PL": "comp:PL"}
	for raw in plan:
		var fx: Dictionary = raw
		fx["comp_door"] = str(doors.get(str(fx.get("competition_id", "")), ""))
	return {"date": "2026-07-28", "played": 0, "total": plan.size(), "plan": plan,
		"touch": touch, "filters": {}, "interests": []}

func _friendly_row(comp: String, id: String, status: String = "pending",
		stage: String = "") -> Dictionary:
	return {
		"id": id, "competition_id": comp, "matchday": 1, "kickoff": "2026-07-28",
		"kickoff_time": "15:00", "home_club_id": "ENG-ARS1", "away_club_id": "ENG-CHE1",
		"home_name": "Arsenal", "away_name": "Chelsea", "status": status,
		"home_goals": 2, "away_goals": 1, "watched": 0, "suggested": 0, "events": [],
		"stage": stage,
	}

func _force_friendlies(competition_id: String) -> void:
	var guard := 0
	while guard < 12:
		guard += 1
		var pending: Array = PLDatabase.rows(
			"SELECT * FROM league_fixture WHERE competition_id = ? "
			+ "AND status <> 'played' ORDER BY kickoff, id;", [competition_id])
		if pending.is_empty():
			break
		for raw in pending:
			TestFriendliesFixture.force_friendly(season, raw)

func _click_and_tick(id: String) -> void:
	screen.click(id)
	LeagueBusy.tick(screen)

func test_the_competition_router_marks_only_active_competitions_clickable() -> void:
	assert_eq(LeagueCompDoors.door_of(Friendlies.ONE_OFF_ID, season.save), "",
		"a one-off friendly offered a competition door")
	assert_eq(LeagueCompDoors.door_of(Friendlies.TOUR_AUDI, season.save),
		"comp:" + Friendlies.TOUR_AUDI, "the Audi Cup offered no door")
	assert_eq(LeagueCompDoors.door_of("PL", season.save), "comp:PL",
		"the active league offered no door")
	assert_eq(LeagueCompDoors.door_of("UCL", season.save), "",
		"an inactive continental cup offered a door")
	assert_eq(LeagueCompDoors.door_of("UNKNOWN", season.save), "",
		"an unknown competition offered a door")
	var doors := LeagueCompDoors.doors(screen)
	assert_true(doors.has("PL"), "the league is missing from the door map")
	assert_true(doors.has(Friendlies.TOUR_EMIRATES), "the Emirates Cup is missing from the door map")
	assert_false(doors.has(Friendlies.ONE_OFF_ID), "a one-off friendly was in the door map")
	assert_true(doors.has(Friendlies.HOSTED_PREFIX + "PL"),
		"the hosted nation cup is missing from the door map")

func test_the_hub_headers_offer_doors_chevrons_and_hover() -> void:
	var plan := [
		_friendly_row(Friendlies.TOUR_EMIRATES, "fre-1"),
		_friendly_row("PL", "pl-1"),
		_friendly_row(Friendlies.ONE_OFF_ID, "fr-1"),
	]
	var sheet := LeagueSheet.new()
	var items := sheet.hub_layout(Vector2(1600, 900), _friendlies_hub_state(plan))
	var heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			heads.append(item)
	assert_eq(heads.size(), 3, "the hub lost a competition head")
	assert_eq(str(heads[0]["id"]), "comp:FRE", "the friendly head lost its door")
	assert_true(bool(heads[0]["clickable"]), "the friendly head is not clickable")
	assert_eq(str(heads[1]["id"]), "comp:PL", "the league head lost its door")
	assert_eq(str(heads[2]["id"]), "", "a one-off friendly head grew a door")
	assert_false(bool(heads[2]["clickable"]), "a one-off friendly head is clickable")
	var content: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
	sheet.strip.settle(content)
	assert_true((sheet.strip._heads[0] as Label).text.ends_with("›"),
		"the clickable head lost its chevron")
	assert_false((sheet.strip._heads[2] as Label).text.contains("›"),
		"a one-off friendly head drew a chevron")
	var rect: Rect2 = heads[0]["rect"]
	sheet.strip.set_mouse(rect.get_center())
	assert_true((sheet.strip._head_hovers[0] as Control).visible,
		"hovering a clickable head drew no highlight")
	sheet.strip.set_mouse(Vector2(-10, -10))
	assert_false((sheet.strip._head_hovers[0] as Control).visible,
		"leaving a clickable head kept its highlight")
	var phone := sheet.hub_layout(Vector2(913, 411), _friendlies_hub_state(plan, true))
	for item in phone:
		if str(item.get("kind", "")) == "league_head" and bool(item.get("clickable", false)):
			assert_gte((item["rect"] as Rect2).size.y, UiChrome.TAP_H,
				"a phone competition head is under a thumb")

func test_the_calendar_and_results_headers_are_clickable_too() -> void:
	var cal_view := {"month": "2026-07", "day": "2026-07-28", "filters": [],
		"days": {}, "day_fixtures": [
			_friendly_row(Friendlies.TOUR_EMIRATES, "fre-1"),
			_friendly_row(Friendlies.ONE_OFF_ID, "fr-1")],
		"comp_doors": {"FRE": "comp:FRE"}, "touch": false}
	var calendar := LeagueCalendarView.new()
	var items := calendar.layout(Vector2(1600, 900), cal_view)
	var c_heads: Array = []
	for item in items:
		if str(item["kind"]) == "league_head":
			c_heads.append(item)
	assert_eq(c_heads.size(), 2, "the calendar lost a competition head")
	assert_eq(str(c_heads[0]["id"]), "comp:FRE", "the calendar head lost its door")
	assert_eq(str(c_heads[1]["id"]), "", "a one-off friendly calendar head grew a door")
	calendar.settle(items)
	assert_true((calendar.board._heads[0] as Label).text.ends_with("›"),
		"the calendar clickable head lost its chevron")
	assert_false((calendar.board._heads[1] as Label).text.contains("›"),
		"a one-off friendly calendar head drew a chevron")
	calendar.board.set_mouse((c_heads[0]["rect"] as Rect2).get_center())
	assert_true((calendar.board._head_hovers[0] as Control).visible,
		"the calendar head hover drew no highlight")
	var roundup: Array = []
	for fx in [_friendly_row(Friendlies.TOUR_EMIRATES, "fre-1", "played"),
			_friendly_row(Friendlies.ONE_OFF_ID, "fr-1", "played")]:
		fx["comp_door"] = "comp:FRE" if str(fx["competition_id"]) == Friendlies.TOUR_EMIRATES else ""
		roundup.append({"fixture": fx, "events": []})
	var report_sheet := LeagueReportSheet.new()
	var report_view := {"roundup": roundup, "day": "2026-07-28", "touch": false,
		"filters": {}, "interests": [], "storylines": {}}
	var report_items := report_sheet.layout(Vector2(1600, 900), report_view)
	var r_heads: Array = []
	for item in report_items:
		if str(item["kind"]) == "league_head":
			r_heads.append(item)
	assert_eq(r_heads.size(), 2, "the results roundup lost a competition head")
	assert_eq(str(r_heads[0]["id"]), "comp:FRE", "the results head lost its door")
	assert_eq(str(r_heads[1]["id"]), "", "a one-off friendly results head grew a door")
	report_sheet.board.settle(report_items, Vector2(1600, 900))
	var labels: Array = report_sheet.board._pool("head_label")
	assert_true((labels[0] as Label).text.ends_with("›"),
		"the results clickable head lost its chevron")
	assert_false((labels[1] as Label).text.contains("›"),
		"a one-off friendly results head drew a chevron")

func test_the_friendly_hub_views_knockout_and_table_tournaments() -> void:
	var audi := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI)
	assert_eq(str(audi["shape"]), LeagueFriendlyView.KNOCKOUT, "the Audi Cup is not a knockout")
	assert_true(str(audi["host_line"]).begins_with("HOST"), "the Audi Cup lost its host line")
	assert_true(str(audi["caption"]).contains("KNOCKOUT"), "the Audi Cup lost its format caption")
	assert_eq((audi["rounds"] as Array).size(), 3, "the Audi Cup lost a round")
	var emirates := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES)
	assert_eq(str(emirates["shape"]), LeagueFriendlyView.TABLE, "the Emirates Cup is not a table")
	assert_eq((emirates["table"] as Array).size(), 4, "the Emirates Cup table lost clubs")
	assert_true(str(emirates["scoring_note"]).contains("+1 POINT PER GOAL"),
		"the Emirates Cup lost its scoring note")
	var icc := LeagueFriendlyView.build(season, Friendlies.TOUR_ICC)
	assert_eq((icc["table"] as Array).size(), 8, "the ICC table lost clubs")
	assert_true(str(icc["scoring_note"]).contains("SHOOTOUT WIN 2"),
		"the ICC lost its shootout scoring note")
	var hosted := LeagueFriendlyView.build(season, Friendlies.HOSTED_PREFIX + "PL")
	assert_false(bool(hosted["inactive"]), "the hosted nation cup is inactive")
	assert_true(str(hosted["host_line"]).begins_with("HOST"),
		"the hosted nation cup lost its host line")
	var cards := LeagueFriendlyView.preseason(season)
	var ids: Array = []
	for raw in cards:
		var card: Dictionary = raw
		ids.append(str(card["id"]))
		assert_true(str(card.get("hint", "")) in ["BRACKET ›", "STANDINGS ›"],
			"a pre-season card lost its cue")
	assert_true(ids.has(Friendlies.TOUR_AUDI), "pre-season lost the Audi Cup")
	assert_true(ids.has(Friendlies.TOUR_EMIRATES), "pre-season lost the Emirates Cup")
	assert_true(ids.has(Friendlies.TOUR_ICC), "pre-season lost the ICC")
	assert_false(ids.has(Friendlies.ONE_OFF_ID), "pre-season listed one-off friendlies")

func test_the_cups_screen_adds_a_separate_preseason_section() -> void:
	var sheet := LeagueCupsSheet.new()
	var domestic := [{"id": "FAC", "name": "FA CUP", "full": "FA Cup",
		"stage_name": "FIRST ROUND", "next_date": "2026-11-07", "clubs": 80,
		"winner": "", "winner_id": "", "complete": false, "pending_draw": false}]
	var items := sheet.cups_layout(Vector2(1600, 900), {"cups": domestic,
		"preseason": LeagueFriendlyView.preseason(season), "touch": false})
	var content: Array = []
	var ids: Array = []
	for item in items:
		if not bool(item.get("pinned", false)):
			content.append(item)
		ids.append(str(item.get("id", "")))
	sheet.strip.settle(content)
	assert_true(ids.has("cup:FAC"), "the domestic cup card left the cups screen")
	assert_true(ids.has("comp:" + Friendlies.TOUR_AUDI), "the pre-season card lost its door")
	assert_gte(sheet.strip._captions.size(), 1, "the Pre-season caption was not created")
	assert_eq((sheet.strip._captions[0] as Label).text, "PRE-SEASON",
		"the pre-season section has another caption")
	var plain := sheet.cups_layout(Vector2(1600, 900), {"cups": domestic, "touch": false})
	sheet.strip.settle(plain)
	assert_false((sheet.strip._captions[0] as Label).visible,
		"a save with no friendly tournaments drew a Pre-season caption")
	var bare := sheet.cups_layout(Vector2(1600, 900), {"cups": [],
		"preseason": LeagueFriendlyView.preseason(season), "touch": false})
	var note_rect := Rect2()
	var caption_rect := Rect2()
	for item in bare:
		if str(item.get("kind", "")) == "note":
			note_rect = item["rect"]
		if str(item.get("kind", "")) == "caption":
			caption_rect = item["rect"]
	assert_gt(note_rect.size.y, 0.0, "a cups-off save lost its no-cups note")
	assert_gt(caption_rect.size.y, 0.0, "a cups-off save lost its Pre-season caption")
	assert_gte(caption_rect.position.y, note_rect.end.y,
		"the Pre-season caption overlaps the no-domestic-cups note")

func test_a_knockout_hub_shows_ties_and_a_winner_when_complete() -> void:
	_force_friendlies(Friendlies.TOUR_AUDI)
	var view := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI, true)
	assert_true(bool(view["complete"]), "the settled Audi Cup is not complete")
	assert_true(str(view["winner"]) != "", "the settled Audi Cup has no winner")
	var ties := 0
	for raw in view["rounds"]:
		var row: Dictionary = raw
		for raw_tie in row.get("ties", []):
			var tie: Dictionary = raw_tie
			ties += 1
			assert_true(bool(tie["played"]), "a settled Audi Cup tie is unplayed")
			assert_true(str(tie["played_fixture"]) != "", "a played tie lost its fixture id")
	assert_eq(ties, 4, "the Audi Cup did not lay out two semis, a final and a third place")
	var final_winner := ""
	var final_winner_name := ""
	var third_winner := ""
	for raw_round in view["rounds"]:
		var round: Dictionary = raw_round
		var rid := str(round.get("id", ""))
		if rid != "F" and rid != "TP":
			continue
		var decided: Dictionary = (round["ties"] as Array)[0]
		var winner := str(decided.get("winner", ""))
		if rid == "F":
			final_winner = winner
			final_winner_name = str(decided.get("home_name", "")) \
				if winner == str(decided.get("home", "")) \
				else str(decided.get("away_name", ""))
		else:
			third_winner = winner
	assert_true(final_winner != "", "the settled Audi Cup final has no winner")
	assert_eq(str(view["winner_id"]), final_winner,
		"the Audi Cup winner did not come from the final")
	assert_eq(str(view["winner"]), final_winner_name,
		"the Audi Cup winner named another club")
	assert_ne(final_winner, third_winner,
		"the Audi Cup final and third place shared a winner")
	var sheet := LeagueFriendlySheet.new()
	var layout := sheet.layout(Vector2(913, 411), view)
	var content: Array = []
	var match_doors := 0
	for item in layout:
		if not bool(item.get("pinned", false)):
			content.append(item)
		if str(item.get("kind", "")) == "tie":
			var rect: Rect2 = item["rect"]
			assert_gte(rect.size.y, UiChrome.TAP_H, "a phone tie row is under a thumb")
			if str(item.get("id", "")).begins_with("match:"):
				match_doors += 1
	assert_eq(match_doors, 4, "a played tie lost its match report door")
	sheet.settle(content, Vector2(913, 411))
	assert_gte(sheet.board.name_zones().size(), 8, "the knockout hub lost club name zones")
	assert_true(LeagueFriendlySheet.caption(view).begins_with("WINNER"),
		"the settled header does not name the winner")
	assert_eq(LeagueFriendlySheet.caption(view), "WINNER  " + str(view["winner"]),
		"the settled header named another club")

func test_reused_friendly_round_labels_reappear_after_a_shorter_hub() -> void:
	_force_friendlies(Friendlies.TOUR_AUDI)
	_force_friendlies(Friendlies.TOUR_EMIRATES)
	var sheet := LeagueFriendlySheet.new()
	var wide := Vector2(1600, 900)
	var audi := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI, false)
	var audi_items := sheet.layout(wide, audi)
	var audi_content: Array = []
	for item in audi_items:
		if not bool(item.get("pinned", false)):
			audi_content.append(item)
	sheet.settle(audi_content, wide)
	var table := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES, false)
	var table_items := sheet.layout(wide, table)
	var table_content: Array = []
	for item in table_items:
		if not bool(item.get("pinned", false)):
			table_content.append(item)
	sheet.settle(table_content, wide)
	var phone := Vector2(913, 411)
	var knockout := LeagueFriendlyView.build(season, Friendlies.TOUR_AUDI, true)
	var phone_items := sheet.layout(phone, knockout)
	var phone_content: Array = []
	for item in phone_items:
		if not bool(item.get("pinned", false)):
			phone_content.append(item)
	sheet.settle(phone_content, phone)
	assert_gte((sheet.board.strip._bands as Array).size(), 4,
		"the phone knockout hub lost a round heading")
	var third := sheet.board.strip._bands[3] as Label
	assert_true(third.visible, "the reused Third place heading stayed hidden")
	assert_true(third.text.begins_with("THIRD PLACE"),
		"the reused Third place heading went missing")

func test_a_table_hub_shows_standings_fixtures_and_a_winner() -> void:
	var live := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES, false)
	var items := LeagueFriendlySheet.new().layout(Vector2(1600, 900), live)
	var rows := 0
	var ties := 0
	var scoring := false
	for item in items:
		match str(item.get("kind", "")):
			"eu_row":
				rows += 1
			"tie":
				ties += 1
			"note":
				if str(item.get("label", "")).contains("SCORING"):
					scoring = true
	assert_eq(rows, 4, "the Emirates hub lost its standings rows")
	assert_eq(ties, 4, "the Emirates hub lost its fixtures")
	assert_true(scoring, "the Emirates hub lost its scoring note")
	_force_friendlies(Friendlies.TOUR_EMIRATES)
	var done := LeagueFriendlyView.build(season, Friendlies.TOUR_EMIRATES, true)
	assert_true(bool(done["complete"]), "the settled Emirates Cup is not complete")
	assert_true(str(done["winner"]) != "", "the settled Emirates Cup has no winner")
	var sheet := LeagueFriendlySheet.new()
	var layout := sheet.layout(Vector2(913, 411), done)
	var content: Array = []
	var played_doors := 0
	for item in layout:
		if not bool(item.get("pinned", false)):
			content.append(item)
		if str(item.get("kind", "")) == "tie" and str(item.get("id", "")).begins_with("match:"):
			played_doors += 1
	assert_eq(played_doors, 4, "a played table fixture lost its match report door")
	sheet.settle(content, Vector2(913, 411))
	assert_eq((sheet.board.standings._table as Array).size(), 4,
		"the table board lost its standings rows")
	var body_view := LeagueFriendlyView.build(season, Friendlies.TOUR_ICC, false)
	var body_sheet := LeagueFriendlySheet.new()
	var body_items := body_sheet.layout(Vector2(1600, 900), body_view)
	var body := LeagueBody.new()
	body.size = Vector2(1600, 900)
	var body_content := body.set_sheet(body_items, Vector2(1600, 900), true)
	body_sheet.settle(body_content, Vector2(1600, 900))
	assert_eq(body_sheet.board.standings.sticky.rects().size(), 1,
		"the live table hub dropped its standings header row")
	var head_label := body_sheet.board.standings.sticky._nodes[0].get_node("Club") as Label
	assert_eq(head_label.text, "CLUB", "the live table hub header lost its column labels")

func test_competition_headers_route_and_back_restores_the_previous_screen() -> void:
	_force_friendlies(Friendlies.TOUR_AUDI)
	assert_true(LeagueCompDoors.press(screen, "comp:PL"), "the league door was not taken")
	assert_eq(screen.mode, LeagueScreen.MODE_TABLE, "the league door did not open the table")
	assert_eq(screen.sheets.book.table.league_tab, "PL", "the table did not select the league tab")
	_click_and_tick("back")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Back did not return from the table")
	season.save.put_meta("cups", "on")
	assert_true(LeagueCompDoors.press(screen, "comp:FAC"), "the cup door was not taken")
	assert_eq(screen.mode, LeagueScreen.MODE_CUP, "the cup door did not open the cup hub")
	assert_eq(screen.state.cup_focus, "FAC", "the cup hub opened another cup")
	_click_and_tick("back")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "Back did not return from the cup hub")
	screen.click("calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "the calendar did not open")
	var chosen_day := screen.state.day
	assert_true(LeagueCompDoors.press(screen, "comp:" + Friendlies.TOUR_AUDI),
		"the friendly door was not taken from the calendar")
	assert_eq(screen.mode, LeagueScreen.MODE_FRIENDLY, "the friendly door opened another screen")
	assert_eq(str(screen.current_view()["id"]), Friendlies.TOUR_AUDI,
		"the friendly hub opened another tournament")
	var match_door := ""
	for item in screen.buttons:
		var id := str(item.get("id", ""))
		if id.begins_with("match:"):
			match_door = id
			break
	assert_true(match_door != "", "the settled friendly hub offered no played fixture")
	screen.click(match_door)
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "a played friendly did not open its report")
	_click_and_tick("back")
	assert_eq(screen.mode, LeagueScreen.MODE_FRIENDLY, "Back did not return to the friendly hub")
	assert_eq(screen.state.cup_focus, Friendlies.TOUR_AUDI,
		"Back lost the friendly tournament focus")
	_click_and_tick("back")
	assert_eq(screen.mode, LeagueScreen.MODE_CALENDAR, "Back did not return to the calendar")
	assert_eq(screen.state.day, chosen_day, "Back changed the selected calendar day")

class RouteStub extends RefCounted:
	var season = null
	var state = {"europe": {}}
	var mode := "hub"
	var pages = null

	func _init() -> void:
		pages = self

	func refresh() -> void:
		pass

	func push_page() -> void:
		pass

	func close() -> void:
		pass

func test_the_router_dispatches_continental_hubs_to_their_confederations() -> void:
	var stub := RouteStub.new()
	assert_true(LeagueCompDoors._open_continental(stub, "UCL"),
		"the UEFA destination was not claimed")
	assert_true(LeagueCompDoors._open_continental(stub, "LIB"),
		"the CONMEBOL destination was not claimed")
	assert_eq(stub.mode, "conmebol_stage",
		"the CONMEBOL destination opened another screen")
	assert_eq(str((stub.state["europe"] as Dictionary).get("comp", "")), "LIB",
		"the CONMEBOL destination lost the competition")
	assert_true(LeagueCompDoors._open_continental(stub, "ACLE"),
		"the AFC destination was not claimed")
	assert_eq(stub.mode, "afc_stage",
		"the AFC destination opened another screen")
	assert_eq(str((stub.state["europe"] as Dictionary).get("comp", "")), "ACLE",
		"the AFC destination lost the competition")


func test_the_status_bar_shows_on_open_season_screens_and_never_on_creation_screens() -> void:
	_hub()
	assert_true(screen.status_bar != null and screen.status_bar.shown(),
		"the hub has no status bar")
	var context: String = str(screen.status_bar._context.text)
	assert_true(context.contains("Doors Season"), "the hub bar lost the save name: %s" % context)
	assert_false(context.begins_with("SAVE"), "the hub bar went back to SAVE")
	assert_false(context.contains("SNAPSHOT"), "the hub bar showed snapshot copy")
	var vp: Vector2 = screen.design_vp()
	var usable: float = StatusBarLayout.content_bottom(vp, 0.0, UiTheme.medium(), false)
	for mode in [LeagueScreen.MODE_HUB, LeagueScreen.MODE_TABLE, LeagueScreen.MODE_CALENDAR,
			LeagueScreen.MODE_REPORT, LeagueScreen.MODE_PODIUM, LeagueScreen.MODE_SYSTEM,
			LeagueScreen.MODE_STATS, LeagueScreen.MODE_INTEREST, LeagueScreen.MODE_PULSE,
			LeagueScreen.MODE_TRANSFERS, LeagueScreen.MODE_NEWS, LeagueScreen.MODE_CUPS,
			LeagueScreen.MODE_CUP, LeagueScreen.MODE_BRACKET, LeagueScreen.MODE_RULES, "setup"]:
		screen.season = season
		screen.mode = mode
		screen.visible = true
		screen.refresh()
		assert_true(screen.status_bar.shown(), "the %s screen has no status bar" % mode)
		assert_eq(str(screen.status_bar._context.text), context,
			"the %s bar named another save or date" % mode)
		assert_lte(screen.status_bar.position.y + screen.status_bar.size.y, usable + 0.01,
			"the %s bar entered the reserved band" % mode)
	for mode in [LeagueScreen.MODE_WIZARD, LeagueScreen.MODE_LOAD, LeagueScreen.MODE_PLACE]:
		screen.season = season if mode != LeagueScreen.MODE_LOAD else null
		screen.mode = mode
		screen.visible = true
		screen.refresh()
		assert_false(screen.status_bar.shown(), "the %s screen kept a status bar" % mode)
	screen.season = season
	_hub()


func test_a_hub_refresh_reads_followed_clubs_once_for_the_search_frame() -> void:
	_hub()
	PLDatabase.trace_log.clear()
	PLDatabase.trace_enabled = true
	screen.refresh()
	PLDatabase.trace_enabled = false
	var reads := 0
	for sql in PLDatabase.trace_log:
		if str(sql).contains("JOIN club c ON c.id = i.club_id"):
			reads += 1
	PLDatabase.trace_log.clear()
	assert_eq(reads, 2, "a hub refresh read followed clubs %d times" % reads)
