extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_setup")
var CACHE_DIR := TestScratch.dir("cache_league_setup")
const SEED := 1637

var pristine := ""
var opened: Array = []


func before_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = false
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeason.create("Setup", "generated", "", SEED)
	assert_not_null(built, "the setup pristine was not created")
	LeagueInterest.set_setup_done(built.save, false)
	pristine = "pristine.sqlite"
	TestSeasonMint.snapshot(built, SAVE_DIR, pristine)
	built.close()


func after_all() -> void:
	SeasonAdvanceConstraints.assert_on_breach = true
	for season in opened:
		(season as LeagueSeason).close()
	opened.clear()
	pristine = ""
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)


func _fresh(name: String) -> LeagueSeason:
	var season := TestSeasonMint.restore(SAVE_DIR, name, pristine)
	assert_not_null(season, "%s was not restored" % name)
	opened.append(season)
	return season


func _screen(season: LeagueSeason) -> LeagueScreen:
	var screen := LeagueScreen.new()
	add_child(screen)
	var poses: LeaguePoses = screen.poses
	assert_not_null(poses)
	screen.pages.open_season(season)
	if not LeagueInterest.setup_done(season.save):
		screen.sheets.setup.reset()
		screen.mode = "setup"
		screen.refresh()
	return screen


func test_opening_a_half_created_save_reopens_setup() -> void:
	var season := _fresh("reopen")
	var slug := str(season.save.slug)
	season.close()
	var screen := LeagueScreen.new()
	add_child(screen)
	LeagueSaveDoors.open_save(screen, slug)
	opened.append(screen.season)
	assert_eq(screen.mode, "setup", "a half-created save skipped setup")
	screen.queue_free()


func _item(items: Array, id: String) -> Dictionary:
	for item in items:
		if str(item.get("id", "")) == id:
			return item
	return {}


func test_a_new_save_opens_setup_and_start_marks_it_done() -> void:
	var season := _fresh("entry")
	assert_false(LeagueInterest.setup_done(season.save), "the pristine skipped setup")
	var screen := _screen(season)
	assert_eq(screen.mode, "setup", "a new save did not open setup")
	assert_false(_item(screen.buttons, "setup:back").is_empty(), "setup lost its BACK")
	var skip := _item(screen.buttons, "setup:skip")
	assert_false(skip.is_empty(), "an empty shortlist did not offer SKIP")
	assert_eq(str(skip.get("label", "")), "SKIP", "the empty primary door named another action")
	var picks: Array = screen.current_view().get("picks", [])
	assert_false(picks.is_empty(), "the setup browser drew no clubs")
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	assert_true(_item(screen.buttons, "setup:start").get("label", "") == "START SEASON",
		"followed clubs did not offer START SEASON")
	assert_true(LeagueInterest.follows(season.save, club), "the pick was not followed")
	assert_false(_item(screen.buttons, "setup:auto").is_empty(),
		"the Auto advance toggle stayed hidden with a club followed")
	screen.click("setup:auto")
	assert_eq(LeagueInterest.auto_advance(season.save), "off",
		"the Auto advance toggle did not persist")
	screen.click("setup:start")
	assert_true(LeagueInterest.setup_done(season.save), "START did not close setup")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "START did not land on the hub")
	screen.queue_free()


func test_setup_browser_filters_by_nation_league_and_search() -> void:
	var season := _fresh("browse")
	var screen := _screen(season)
	var view: Dictionary = screen.current_view()
	var nations: Array = view.get("nations", [])
	assert_false(nations.is_empty(), "the browser drew no nations")
	var leagues: Array = view.get("leagues", [])
	assert_false(leagues.is_empty(), "the browser drew no leagues")
	var league := str((leagues[0] as Dictionary)["id"])
	assert_eq(str(view.get("league", "")), league, "the browser chose another league")
	var picks: Array = view.get("picks", [])
	assert_false(picks.is_empty(), "the chosen league drew no clubs")
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	assert_true(LeagueInterest.follows(season.save, club), "the browser pick did not follow")
	var again: Dictionary = screen.current_view()
	var followed := false
	for row in again.get("picks", []):
		if str((row as Dictionary)["id"]) == club and bool((row as Dictionary)["followed"]):
			followed = true
	assert_true(followed, "the browser did not mark the followed club")
	screen.queue_free()


func test_per_club_alerts_expand_and_persist() -> void:
	var season := _fresh("alerts")
	var screen := _screen(season)
	var picks: Array = screen.current_view().get("picks", [])
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	screen.click("setup:alerts:" + club)
	var open: Dictionary = screen.current_view()
	assert_eq(str(open.get("alerts", "")), club, "the alerts pane did not open")
	assert_false(_item(screen.buttons, "setup:alert:" + club + ":rumour").is_empty(),
		"the rumour row went missing")
	assert_false(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"rumours started on")
	screen.click("setup:alert:" + club + ":rumour")
	assert_true(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"the rumour toggle did not persist")
	screen.click("setup:alertreset:" + club)
	assert_false(LeagueInterestAlerts.allows_kind(
		LeagueInterestAlerts.mask_for(season.save, club), "rumour"),
		"reset kept rumours on")
	screen.queue_free()


func test_back_asks_before_abandoning_the_new_save() -> void:
	var season := _fresh("abandon")
	var slug := str(season.save.slug)
	var screen := _screen(season)
	screen.click("setup:back")
	LeagueBusy.run_to_end(screen)
	assert_true(screen.sheets.setup.confirm.is_open(), "BACK did not raise the abandon confirm")
	assert_eq(screen.mode, "setup", "BACK left setup before confirming")
	screen.click("setup_no")
	assert_false(screen.sheets.setup.confirm.is_open(), "CANCEL left the confirm open")
	assert_eq(screen.mode, "setup", "CANCEL walked off setup")
	screen.click("setup:back")
	LeagueBusy.run_to_end(screen)
	screen.click("setup_yes")
	assert_null(screen.season, "ABANDON kept the new save loaded")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "ABANDON did not return to New League")
	var slugs: Array = []
	for entry in LeagueSaveCatalog.list():
		slugs.append(str(entry.get("slug", "")))
	assert_false(slugs.has(slug), "ABANDON left the save on disk")
	screen.queue_free()


func test_phone_setup_uses_two_tabs() -> void:
	var season := _fresh("phone")
	var screen := _screen(season)
	screen.touch = true
	screen.refresh()
	var vp := Vector2(913, 411)
	var view: Dictionary = screen.current_view()
	var sheet := LeagueSetupSheet.new()
	var items: Array = sheet.layout(vp, view)
	assert_false(_item(items, "setup:tab:pick").is_empty(), "the phone lost its PICK tab")
	assert_false(_item(items, "setup:tab:selected").is_empty(),
		"the phone lost its SELECTED tab")
	screen.click("setup:tab:selected")
	assert_eq(screen.sheets.setup.tab, "selected", "the SELECTED tab did not switch")
	screen.touch = false
	screen.queue_free()


func test_the_mid_save_interest_sheet_gains_the_toggle_and_alerts() -> void:
	var season := _fresh("interest_sheet")
	var screen := _screen(season)
	var picks: Array = screen.current_view().get("picks", [])
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	screen.click("setup:auto")
	screen.click("setup:start")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "START did not land on the hub")
	assert_false(screen.busy, "START sought interest with Auto advance off")
	screen.mode = LeagueScreen.MODE_INTEREST
	screen.refresh()
	assert_false(_item(screen.buttons, "interest:auto").is_empty(),
		"the mid-save Interest sheet lost Auto advance")
	assert_false(_item(screen.buttons, "interest:alerts:" + club).is_empty(),
		"the mid-save Interest sheet lost the per-club alerts toggle")
	screen.click("interest:alerts:" + club)
	assert_false(_item(screen.buttons, "interest:alert:" + club + ":signed").is_empty(),
		"the mid-save alerts pane did not open")
	screen.click("interest:auto")
	assert_eq(LeagueInterest.auto_advance(season.save), "on",
		"the mid-save Auto advance toggle did not persist")
	screen.click("interest:alert:" + club + ":signed")
	assert_false(LeagueInterestAlerts.has(
		LeagueInterestAlerts.mask_for(season.save, club),
		LeagueInterestAlerts.BIT_SIGNED), "the mid-save signed toggle did not persist")
	screen.click("interest:alertreset:" + club)
	assert_true(LeagueInterestAlerts.has(
		LeagueInterestAlerts.mask_for(season.save, club),
		LeagueInterestAlerts.BIT_SIGNED), "the mid-save alert reset did not restore defaults")
	screen.queue_free()


func test_the_mid_save_interest_sheet_watch_all_restores_watch() -> void:
	var season := _fresh("interest_watch_all")
	var screen := _screen(season)
	var picks: Array = screen.current_view().get("picks", [])
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	screen.click("setup:auto")
	screen.click("setup:start")
	assert_false(screen.busy, "START sought interest with Auto advance off")
	assert_true(LeagueInterest.set_club_watch(season.save, club, false),
		"Auto for the club was refused")
	screen.mode = LeagueScreen.MODE_INTEREST
	screen.refresh()
	assert_false(_item(screen.buttons, "interest:watchall:" + club).is_empty(),
		"the mid-save Interest sheet lost Watch all")
	screen.click("interest:watchall:" + club)
	assert_true(LeagueInterest.watch_pref(season.save, club),
		"Watch all did not restore the club preference")
	for fx in PLDatabase.rows(
			"SELECT watched, watch_choice FROM league_fixture WHERE status <> 'played' "
			+ "AND (home_club_id = ? OR away_club_id = ?);", [club, club]):
		assert_eq(int(fx["watched"]), 1, "Watch all left a followed tie on Auto")
		assert_eq(str(fx["watch_choice"]), "unset", "Watch all left a fixture marker")
	screen.queue_free()


func test_typing_escape_and_enter_walk_the_setup_sheet() -> void:
	var season := _fresh("typing")
	var screen := _screen(season)
	assert_eq(LeagueSetupSheet.caption({}), "OPTIONAL · SKIP FOR ALL CLUBS",
		"the empty setup caption changed")
	assert_eq(LeagueSetupSheet.caption({"count": 2}), "2 SELECTED",
		"the selected setup caption changed")
	screen.text_key(KEY_A, 97)
	assert_eq(screen.sheets.setup.query, "a", "typing did not reach the setup search")
	screen.text_key(KEY_BACKSPACE, 0)
	assert_eq(screen.sheets.setup.query, "", "backspace did not clear the setup search")
	screen.key(KEY_ESCAPE)
	assert_true(screen.sheets.setup.confirm.is_open(), "Esc did not raise the abandon confirm")
	screen.key(KEY_ESCAPE)
	assert_false(screen.sheets.setup.confirm.is_open(), "Esc did not cancel the confirm")
	screen.key(KEY_ESCAPE)
	screen.key(KEY_ENTER)
	assert_null(screen.season, "Enter did not abandon the new save")
	assert_eq(screen.mode, LeagueScreen.MODE_WIZARD, "Enter did not return to New League")
	screen.queue_free()


func test_setup_browser_switches_nation_and_league_and_removes() -> void:
	var season := _fresh("switching")
	var screen := _screen(season)
	var view: Dictionary = screen.current_view()
	var nations: Array = view.get("nations", [])
	assert_false(nations.is_empty(), "the setup browser listed no nations")
	screen.click("setup:nation:" + str((nations[0] as Dictionary)["id"]))
	var leagues: Array = screen.current_view().get("leagues", [])
	assert_false(leagues.is_empty(), "the setup browser listed no leagues")
	screen.click("setup:league:" + str((leagues[0] as Dictionary)["id"]))
	var picks: Array = screen.current_view().get("picks", [])
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	screen.click("setup:remove:" + club)
	assert_false(LeagueInterest.follows(season.save, club), "REMOVE kept the club followed")
	assert_true(screen.sheets.setup.query == "", "REMOVE invented a search query")
	screen.queue_free()


func test_setup_confirm_hit_zones_answer_and_cancel() -> void:
	var season := _fresh("confirm_hits")
	var screen := _screen(season)
	screen.click("setup:back")
	var confirm := screen.sheets.setup.confirm
	assert_eq(confirm.hit(confirm.rect_for("yes").get_center()), "setup_yes",
		"the ABANDON hit zone did not map")
	assert_eq(confirm.hit(confirm.rect_for("no").get_center()), "setup_no",
		"the CANCEL hit zone did not map")
	assert_eq(confirm.hit(Vector2(-10.0, -10.0)), "", "an empty hit zone answered")
	confirm.sync()
	assert_true(confirm.is_open(), "sync closed the confirm")
	screen.click("setup_no")
	assert_eq(screen.mode, "setup", "CANCEL walked off setup")
	screen.queue_free()
