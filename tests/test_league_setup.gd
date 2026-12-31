extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_league_setup")
var CACHE_DIR := TestScratch.dir("cache_league_setup")
const SEED := 1637
const WIDE := ["PL", "CH", "L1", "LL", "LL2", "BL", "SA"]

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
	var screen := _wide_screen("browse")
	var season: LeagueSeason = screen.season
	var view: Dictionary = screen.current_view()
	var nations: Array = view.get("nations", [])
	assert_false(nations.is_empty(), "the browser drew no nations")
	var first: Dictionary = nations[0]
	assert_eq(str(first.get("nation", "")), "England", "the browser did not start with England")
	var england: Array = first.get("leagues", [])
	assert_false(england.is_empty(), "the England group drew no leagues")
	assert_eq(str((england[0] as Dictionary).get("label", "")), "Premier League",
		"the league name left title case")
	assert_eq(str((england[0] as Dictionary).get("id", "")), "PL", "the top tier moved")
	assert_true(first.get("flag") != null, "the nation group lost its flag")
	var leagues: Array = view.get("leagues", [])
	assert_true(leagues.size() > 1, "the browser lost its flat league list")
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
	var screen := _wide_screen("switching")
	var season: LeagueSeason = screen.season
	var view: Dictionary = screen.current_view()
	var leagues: Array = view.get("leagues", [])
	assert_true(leagues.size() > 1, "the setup browser listed no leagues")
	var chosen := str(view.get("league", ""))
	var other := ""
	for entry in leagues:
		if str((entry as Dictionary).get("id", "")) != chosen:
			other = str((entry as Dictionary)["id"])
			break
	assert_true(other != "", "the setup browser offered one league only")
	screen.click("setup:league:" + other)
	var switched: Dictionary = screen.current_view()
	assert_eq(str(switched.get("league", "")), other, "picking a league kept the old one")
	var picks: Array = switched.get("picks", [])
	assert_false(picks.is_empty(), "the picked league drew no clubs")
	var club := str((picks[0] as Dictionary)["id"])
	screen.click("setup:add:" + club)
	screen.click("setup:remove:" + club)
	assert_false(LeagueInterest.follows(season.save, club), "REMOVE kept the club followed")
	assert_true(screen.sheets.setup.query == "", "REMOVE invented a search query")
	var items: Array = screen.sheets.setup.layout(Vector2(1651, 900), switched)
	for item in items:
		assert_false(str((item as Dictionary).get("id", "")).begins_with("setup:nation:"),
			"the old nation chip returned")
	screen.queue_free()


func _wide_screen(name: String) -> LeagueScreen:
	var season := _fresh(name)
	PLDatabase.execute("DELETE FROM save_competition;")
	for i in range(WIDE.size()):
		PLDatabase.execute(
			"INSERT INTO save_competition (competition_id, active, position) VALUES (?, 1, ?);",
			[str(WIDE[i]), i])
	season.save.reload()
	return _screen(season)


func test_picker_groups_leagues_under_non_selectable_headings() -> void:
	var screen := _wide_screen("headings")
	screen.click("setup:picker")
	assert_true(screen.sheets.setup.picker_open, "the picker did not open")
	var list := screen.sheets.setup.strip.pick_list()
	assert_not_null(list, "the open picker drew no floor list")
	var rows := list.items()
	assert_true(rows.size() > 3, "the open picker drew too few rows")
	var first: Dictionary = rows[0]
	assert_true(bool(first.get("heading", false)), "the first row was not a nation heading")
	assert_eq(str(first.get("label", "")), "England", "the first heading named another nation")
	assert_false(list.is_selectable(int(first["index"])), "a nation heading was selectable")
	assert_false(list.pick(int(first["index"])), "the list picked a nation heading")
	var seat := list.get_node("Option0") as FloorOptionRow
	assert_false((seat.get_node("Mark") as ColorRect).visible,
		"a nation heading lit a selection bar")
	var heading := -1
	for raw in rows:
		var row: Dictionary = raw
		if bool(row.get("heading", false)) and int(row["index"]) > 0:
			heading = int(row["index"])
			break
	assert_true(heading > 0, "the picker drew no second nation heading")
	list.mark = heading - 1
	list.move_mark(1)
	assert_eq(list.mark, heading + 1, "Down selected a nation heading")
	list.move_mark(-1)
	assert_eq(list.mark, heading - 1, "Up selected a nation heading")
	list.mark_first()
	assert_true(list.is_selectable(list.mark), "Home landed on a nation heading")
	list.mark_last()
	assert_true(list.is_selectable(list.mark), "End landed on a nation heading")
	screen.queue_free()


func test_picker_keyboard_moves_selects_and_closes() -> void:
	var screen := _wide_screen("picker_keys")
	screen.click("setup:picker")
	var list := screen.sheets.setup.strip.pick_list()
	assert_eq(list.option_at(list.mark), "PL", "the picker did not start on the default league")
	screen.key(KEY_DOWN)
	list = screen.sheets.setup.strip.pick_list()
	assert_eq(list.option_at(list.mark), "CH", "Down did not step to the next league")
	assert_eq(str(screen.current_view().get("league", "")), "PL",
		"moving the highlight changed the chosen league")
	screen.text_key(KEY_S, 115)
	list = screen.sheets.setup.strip.pick_list()
	assert_eq(list.option_at(list.mark), "L1", "S did not step down")
	assert_eq(screen.sheets.setup.query, "", "S typed into quick search")
	screen.text_key(KEY_W, 119)
	list = screen.sheets.setup.strip.pick_list()
	assert_eq(list.option_at(list.mark), "CH", "W did not step up")
	screen.key(KEY_HOME)
	list = screen.sheets.setup.strip.pick_list()
	assert_eq(list.option_at(list.mark), "PL", "Home did not jump to the first league")
	screen.key(KEY_END)
	list = screen.sheets.setup.strip.pick_list()
	var last_id := list.option_at(list.mark)
	assert_eq(last_id, "SA", "End did not jump to the last league")
	screen.key(KEY_SPACE)
	assert_false(screen.sheets.setup.picker_open, "Space kept the picker open")
	assert_eq(str(screen.current_view().get("league", "")), last_id,
		"Space did not select the highlighted league")
	screen.click("setup:picker")
	screen.key(KEY_HOME)
	screen.key(KEY_ENTER)
	assert_false(screen.sheets.setup.picker_open, "Enter kept the picker open")
	assert_eq(str(screen.current_view().get("league", "")), "PL",
		"Enter did not select the highlighted league")
	screen.queue_free()


func test_picker_dismisses_without_abandon_and_quick_search_hides_it() -> void:
	var screen := _wide_screen("dismiss")
	screen.click("setup:picker")
	screen.key(KEY_ESCAPE)
	assert_false(screen.sheets.setup.picker_open, "Esc kept the picker open")
	assert_false(screen.sheets.setup.confirm.is_open(), "Esc raised ABANDON NEW SAVE?")
	screen.click("setup:picker")
	screen.key(KEY_BACKSPACE)
	assert_false(screen.sheets.setup.picker_open, "Back kept the picker open")
	assert_false(screen.sheets.setup.confirm.is_open(), "Back raised ABANDON NEW SAVE?")
	screen.click("setup:picker")
	screen.refresh()
	var list := screen.sheets.setup.strip.pick_list()
	assert_not_null(list, "the reopened picker drew no list")
	var outside := Vector2(list.position.x - 20.0, list.position.y + 10.0)
	assert_eq(screen.button_at(outside), "setup:picker:close",
		"an outside press did not dismiss the picker")
	screen.click(screen.button_at(outside))
	assert_false(screen.sheets.setup.picker_open, "an outside press kept the picker open")
	assert_false(screen.sheets.setup.confirm.is_open(), "an outside press raised ABANDON NEW SAVE?")
	screen.click("setup:league:CH")
	assert_eq(str(screen.current_view().get("league", "")), "CH", "picking CH did not stick")
	screen.click("setup:picker")
	screen.text_key(KEY_A, 97)
	assert_eq(screen.sheets.setup.query, "a", "typing did not reach quick search")
	assert_false(screen.sheets.setup.picker_open, "typing kept the picker open")
	var items: Array = screen.sheets.setup.layout(Vector2(1651, 900), screen.current_view())
	assert_true(_item(items, "setup:picker").is_empty(), "quick search kept the picker row")
	screen.text_key(KEY_BACKSPACE, 0)
	var view: Dictionary = screen.current_view()
	assert_eq(str(view.get("league", "")), "CH", "clearing search lost the selected league")
	var restored: Array = screen.sheets.setup.layout(Vector2(1651, 900), view)
	assert_false(_item(restored, "setup:picker").is_empty(),
		"clearing search did not restore the picker")
	screen.queue_free()


func test_picker_picks_a_league_and_refreshes_clubs() -> void:
	var screen := _wide_screen("pick_league")
	screen.click("setup:picker")
	var list := screen.sheets.setup.strip.pick_list()
	var target_id := "LL"
	var target_label := ""
	var target_index := -1
	for raw in list.items():
		var row: Dictionary = raw
		if str(list.option_at(int(row["index"]))) == target_id:
			target_label = str(row["label"])
			target_index = int(row["index"])
			break
	assert_true(target_index >= 0, "the picker did not draw La Liga")
	var center: Vector2 = Vector2.ZERO
	var row_rect: Rect2 = Rect2()
	for raw in list.items():
		if int((raw as Dictionary)["index"]) == target_index:
			row_rect = (raw as Dictionary)["rect"]
			break
	center = row_rect.get_center()
	var hit := screen.button_at(center)
	assert_eq(hit, "setup:league:" + target_id, "the open row did not hit its league")
	screen.click(hit)
	assert_false(screen.sheets.setup.picker_open, "picking a league kept the picker open")
	var view: Dictionary = screen.current_view()
	assert_eq(str(view.get("league", "")), target_id, "picking a league did not select it")
	var picks: Array = view.get("picks", [])
	assert_false(picks.is_empty(), "picking a league drew no clubs")
	assert_true(str((picks[0] as Dictionary).get("name", "")).length() > 0,
		"the refreshed club lost its name")
	screen.queue_free()


func test_picker_dims_for_a_single_league_save() -> void:
	var season := _fresh("single_league")
	var screen := _screen(season)
	var view: Dictionary = screen.current_view()
	var items: Array = screen.sheets.setup.layout(Vector2(1651, 900), view)
	var picker := _item(items, "setup:picker")
	assert_false(picker.is_empty(), "the solo save lost its picker row")
	assert_true(bool(picker.get("disabled", false)), "the solo picker was not disabled")
	assert_eq(str(picker.get("label", "")), "England · Premier League",
		"the solo picker named another league")
	assert_eq((picker["rect"] as Rect2).size.y, FloorSelect.HEIGHT,
		"the closed picker row grew on desktop")
	assert_true(_item(items, "setup:list").is_empty(), "the solo picker opened a list")
	screen.click("setup:picker")
	assert_false(screen.sheets.setup.picker_open, "the solo picker opened")
	var touch_view: Dictionary = view.duplicate()
	touch_view["touch"] = true
	var touch_items: Array = screen.sheets.setup.layout(Vector2(913, 411), touch_view)
	var touch_picker := _item(touch_items, "setup:picker")
	assert_eq((touch_picker["rect"] as Rect2).size.y, 44.0,
		"the closed picker row fell under a finger")
	screen.queue_free()


func test_picker_caps_visible_rows_for_desktop_and_touch() -> void:
	var screen := _wide_screen("picker_caps")
	var view: Dictionary = screen.current_view()
	view["picker_open"] = true
	var sheet := screen.sheets.setup
	var desktop: Array = sheet.layout(Vector2(1651, 900), view)
	var desk_list := _item(desktop, "setup:list")
	assert_false(desk_list.is_empty(), "the open picker drew no list")
	assert_eq(int(desk_list.get("visible_cap", 0)), 10, "the desktop picker lost its cap")
	var touch_view: Dictionary = view.duplicate()
	touch_view["touch"] = true
	var tall: Array = sheet.layout(Vector2(1000, 1200), touch_view)
	assert_eq(int(_item(tall, "setup:list").get("visible_cap", 0)), 7,
		"the touch picker lost its cap")
	var short: Array = sheet.layout(Vector2(913, 411), touch_view)
	var short_cap := int(_item(short, "setup:list").get("visible_cap", 0))
	assert_true(short_cap >= 1 and short_cap <= 7,
		"the short touch picker ignored the space below its anchor")
	screen.queue_free()


func test_picker_scrolls_its_list_and_shows_an_indicator() -> void:
	var screen := _wide_screen("picker_scroll")
	screen.click("setup:picker")
	var list := screen.sheets.setup.strip.pick_list()
	assert_true(list.max_scroll() > 0.0, "a long picker list did not overflow")
	var bar := list.get_node("ScrollBar") as ColorRect
	assert_true(bar.visible, "an overflowing picker hid its scroll indicator")
	var before := list.scroll
	screen.scroll_by(80.0)
	assert_gt(list.scroll, before, "scrolling the open picker did not move its list")
	screen.click("setup:league:SA")
	screen.click("setup:picker")
	list = screen.sheets.setup.strip.pick_list()
	var labels: Array = []
	for raw in list.items():
		labels.append(str((raw as Dictionary)["label"]))
	assert_true(labels.has("Italy"),
		"opening the picker did not scroll the selected nation heading into view")
	assert_true(labels.has("Serie A"),
		"opening the picker did not scroll the selected league into view")
	screen.queue_free()


func test_picker_closes_when_the_narrow_tab_changes() -> void:
	var screen := _wide_screen("picker_tabs")
	screen.touch = true
	screen.refresh()
	screen.click("setup:picker")
	assert_true(screen.sheets.setup.picker_open, "the phone picker did not open")
	screen.click("setup:tab:selected")
	assert_false(screen.sheets.setup.picker_open, "switching tabs kept the picker open")
	assert_eq(screen.sheets.setup.tab, "selected", "the tab did not switch")
	screen.click("setup:tab:pick")
	screen.click("setup:picker")
	screen.click("setup:tab:pick")
	assert_false(screen.sheets.setup.picker_open, "re-tapping PICK CLUBS kept the picker open")
	screen.touch = false
	screen.queue_free()


func test_ungrouped_active_league_lands_under_other_heading() -> void:
	var season := _fresh("ungrouped")
	var screen := _screen(season)
	PLDatabase.execute(
		"INSERT INTO save_competition (competition_id, active, position) VALUES (?, 1, ?) "
		+ "ON CONFLICT(competition_id) DO UPDATE SET active = 1, position = excluded.position;",
		["FAC", 99])
	season.save.reload()
	screen.refresh()
	var view: Dictionary = screen.current_view()
	var nations: Array = view.get("nations", [])
	assert_true(nations.size() > 1, "the ungrouped league drew no nations")
	assert_eq(str((nations[0] as Dictionary).get("nation", "")), "England",
		"the known nation left its authored place")
	var other: Dictionary = nations[nations.size() - 1]
	assert_eq(str(other.get("nation", "")), "Other", "the loose league did not trail as Other")
	assert_true(other.get("flag", null) == null, "the Other heading carried a flag")
	var ids: Array = []
	for raw in other.get("leagues", []):
		ids.append(str((raw as Dictionary).get("id", "")))
	assert_true(ids.has("FAC"), "the ungrouped league was silently dropped")
	screen.click("setup:picker")
	var list := screen.sheets.setup.strip.pick_list()
	assert_not_null(list, "the Other group opened no list")
	list.scroll_by(list.max_scroll())
	var tail: Array = []
	for raw in list.items():
		tail.append(str((raw as Dictionary)["label"]))
	assert_true(tail.has("Other"), "the open list did not paint the Other heading")
	assert_true(tail.has("FA Cup"), "the Other group lost its trailing league")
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


func _labels_of(leagues: Array) -> Array:
	var out: Array = []
	for raw in leagues:
		out.append(str((raw as Dictionary).get("label", "")))
	return out


func test_setup_picker_delegates_to_the_shared_picker_and_toggles_closed() -> void:
	var screen := _wide_screen("shared_picker")
	var season: LeagueSeason = screen.season
	var view: Dictionary = screen.current_view()
	var expected := LeaguePicker.flat(LeaguePicker.nations(
		LeagueSetupView.active_leagues(season.save), LeagueWizardCustom.docs()))
	assert_eq(_labels_of(view["leagues"] as Array), _labels_of(expected),
		"the setup view drifted from the shared league picker")
	var england: Dictionary = (view["nations"] as Array)[0]
	assert_eq(str(england["nation"]), "England", "the shared grouping lost England first")
	assert_true(england.get("flag") != null, "the shared grouping lost England's flag")
	screen.click("setup:picker")
	assert_true(screen.sheets.setup.picker_open, "the shared toggle did not open the picker")
	screen.click("setup:picker")
	assert_false(screen.sheets.setup.picker_open, "clicking the picker row again kept it open")
	assert_eq(screen.sheets.setup.picker_mark, "", "closing the picker kept its mark")
	assert_eq(str(screen.current_view()["league"]), "PL",
		"toggling the picker changed the selected league")
	screen.click("setup:picker")
	screen.key(KEY_ESCAPE)
	assert_false(screen.sheets.setup.picker_open, "the shared key handler kept the picker open")
	assert_eq(screen.sheets.setup.picker_mark, "", "Esc kept the keyboard mark")
	screen.queue_free()


func test_setup_shows_the_save_bar_without_a_follow_tip() -> void:
	var season := _fresh("setup_bar")
	var screen := _screen(season)
	assert_true(screen.status_bar != null and screen.status_bar.shown(),
		"setup has no status bar")
	var expected: String = StatusBarLayout.context(true, str(season.save.name()),
		str(season.published_season_label), str(season.save.current_date()))
	assert_eq(str(screen.status_bar._context.text), expected,
		"the setup bar named another save, season or date")
	screen.sheets.setup.names.add(Rect2(Vector2.ZERO, Vector2(120.0, 24.0)), "ENG-ARS1")
	screen.refresh()
	assert_eq(str(screen.status_bar._tip.text), "", "setup showed a follow tip")
	screen.queue_free()


func _sheet_view(clubs: Array, picks: Array, tab: String = "pick",
		alerts: String = "") -> Dictionary:
	return {"touch": false, "query": "", "clubs": clubs, "picks": picks,
		"results": [], "nations": [], "leagues": [], "league": "", "count": clubs.size(),
		"tab": tab, "picker_open": false, "picker_mark": "", "alerts": alerts,
		"bar_shown": true, "auto": false, "mask": 0,
		"categories": LeagueInterestAlerts.CATEGORIES}


func test_setup_uses_the_responsive_split_and_pane_grids() -> void:
	var sheet := LeagueSetupSheet.new()
	var club := {"id": "ENG-C0", "name": "Club Zero", "abbr": "C0"}
	var picks: Array = []
	for i in range(6):
		picks.append({"id": "ENG-C%d" % i, "name": "Club %d" % i, "abbr": "C%d" % i,
			"followed": i == 0})
	var view := _sheet_view([club], picks)
	var seen: Array = []
	for density in [1.0, 2.0]:
		TestUiGridProbe.sync(density)
		var row: Array = []
		for pair in [[Vector2(1600, 900), 2], [Vector2(1280, 720), 1],
				[Vector2(1024, 600), 1]]:
			var vp: Vector2 = pair[0]
			var want_cols: int = int(pair[1])
			var items: Array = sheet.layout(vp, view)
			assert_true(_item(items, "setup:tab:pick").is_empty(),
				"the wide setup kept its tabs at %s" % vp)
			assert_false(_item(items, "setup:search").is_empty(),
				"the wide setup lost its search at %s" % vp)
			var usable := TestUiGridProbe.usable_width(vp)
			var left_w := clampf(usable * 0.4, 360.0, 540.0)
			var right_x := TestUiGridProbe.MARGIN + left_w + TestUiGridProbe.GUTTER
			var right_w := maxf(usable - left_w - TestUiGridProbe.GUTTER, 1.0)
			var cols := TestUiGridProbe.columns(right_w)
			var cell_w := TestUiGridProbe.cell_width(right_w, cols)
			assert_eq(cols, want_cols, "the setup pick grid chose the wrong columns at %s" % vp)
			var cells: Array = []
			var following := Rect2()
			for raw in items:
				var item: Dictionary = raw
				if str(item.get("kind", "")) == "result":
					cells.append(item["rect"] as Rect2)
				elif str(item.get("label", "")) == "FOLLOWING":
					following = item["rect"] as Rect2
			assert_eq(cells.size(), 6, "the setup pick grid lost a club at %s" % vp)
			for i in range(cells.size()):
				assert_almost_eq(cells[i].size.x, cell_w, 0.01,
					"a setup pick width drifted at %s" % vp)
				assert_almost_eq(cells[i].position.x,
					TestUiGridProbe.cell_x(i % cols, cols, cell_w, TestUiGridProbe.GUTTER, right_x),
					0.01, "a setup pick left its column at %s" % vp)
				assert_lte(cells[i].end.x, vp.x - TestUiGridProbe.MARGIN + 0.01,
					"a setup pick ran off the sheet at %s" % vp)
			assert_true(cells[0].encloses(following),
				"the FOLLOWING badge left its setup cell at %s" % vp)
			row.append([cols, cell_w, cells[0].position.x])
		seen.append(row)
	TestUiGridProbe.sync(1.0)
	assert_eq(seen[0], seen[1], "the setup pick columns moved with display density")
	var below := sheet.layout(Vector2(979, 600), view)
	assert_false(_item(below, "setup:tab:pick").is_empty(),
		"the 979-wide setup skipped its tabs")
	assert_true(_item(below, "setup:auto").is_empty(),
		"the 979-wide setup drew the second pane")
	var edge := sheet.layout(Vector2(980, 600), view)
	assert_true(_item(edge, "setup:tab:pick").is_empty(),
		"the 980-wide setup kept its tabs")
	assert_false(_item(edge, "setup:search").is_empty(),
		"the 980-wide setup lost its two-pane split")
	assert_false(_item(edge, "setup:auto").is_empty(),
		"the 980-wide setup lost its first pane")


func test_setup_open_alerts_flush_below_the_grid_row() -> void:
	var sheet := LeagueSetupSheet.new()
	var clubs := [{"id": "ENG-C0", "name": "Club Zero", "abbr": "C0"},
		{"id": "ENG-C1", "name": "Club One", "abbr": "C1"}]
	var view := _sheet_view(clubs, [], "selected", "ENG-C0")
	var vp := Vector2(1600, 900)
	var items: Array = sheet.layout(vp, view)
	var first: Rect2 = _item(items, "club:ENG-C0")["rect"]
	var second: Rect2 = _item(items, "club:ENG-C1")["rect"]
	var usable := TestUiGridProbe.usable_width(vp)
	var left_w := clampf(usable * 0.4, 360.0, 540.0)
	var ticks := 0
	for raw in items:
		var item: Dictionary = raw
		var id := str(item.get("id", ""))
		if id.begins_with("setup:alert:ENG-C0:"):
			var tick: Rect2 = item["rect"]
			assert_eq(tick.position.x, TestUiGridProbe.MARGIN,
				"a setup alert tick left the left pane margin")
			assert_almost_eq(tick.size.x, left_w, 0.01,
				"a setup alert tick is not pane width")
			assert_gte(tick.position.y, first.end.y - 0.01,
				"a setup alert tick rose into its club row")
			assert_lte(tick.end.y, second.position.y + 0.01,
				"the next setup club row rose into the alert panel")
			ticks += 1
		elif id == "setup:alertreset:ENG-C0":
			var reset: Rect2 = item["rect"]
			assert_lte(reset.position.x + reset.size.x, TestUiGridProbe.MARGIN + left_w + 0.01,
				"RESET DEFAULTS escaped its setup pane")
			assert_lte(reset.end.y, second.position.y + 0.01,
				"the next setup club row rose into RESET DEFAULTS")
	assert_eq(ticks, LeagueInterestAlerts.CATEGORIES.size(),
		"the setup alert panel dropped a category")
	assert_gt(second.position.y, first.end.y, "the setup grid rows overlap")


func test_the_empty_setup_note_is_short_and_side_neutral() -> void:
	var sheet := LeagueSetupSheet.new()
	for raw in [Vector2(1280.0, 720.0), Vector2(411.0, 914.0)]:
		var vp: Vector2 = raw
		for touch in [false, true]:
			var view := {"touch": touch, "query": "", "clubs": [], "picks": [],
				"results": [], "nations": [], "leagues": [], "league": "", "count": 0,
				"tab": "selected", "picker_open": false, "picker_mark": "", "alerts": "",
				"bar_shown": true}
			var label := ""
			for raw_item in sheet.layout(vp, view):
				var item: Dictionary = raw_item
				if str(item.get("kind", "")) == "note":
					label = str(item.get("label", ""))
			assert_eq(label, "No teams selected yet.",
				"the setup empty note drifted at %s touch=%s" % [vp, touch])


func test_setup_columns_and_picker_clear_the_bar_at_every_viewport() -> void:
	var screen := _wide_screen("setup_viewports")
	for raw in [Vector2(1280.0, 720.0), Vector2(1920.0, 1080.0), Vector2(844.0, 390.0),
			Vector2(1097.0, 507.0), Vector2(411.0, 914.0)]:
		var vp: Vector2 = raw
		for touch in [false, true]:
			screen.size = vp
			screen.ui_scale = 1.0
			screen.touch = touch
			screen.sheets.setup.query = ""
			screen.sheets.setup.picker_open = false
			screen.sheets.setup.tab = "pick"
			screen.refresh()
			assert_true(screen.status_bar.shown(),
				"the setup bar hid at %s touch=%s" % [vp, touch])
			var design: Vector2 = screen.design_vp()
			var content_bottom: float = StatusBarLayout.content_bottom(design, 0.0,
				UiTheme.medium(), true)
			assert_lte(screen.body.position.y + screen.body.size.y, content_bottom + 0.01,
				"a setup column entered the gap above the bar at %s touch=%s" % [vp, touch])
			screen.body.scroll_to(screen.body.max_scroll())
			var last := {}
			for raw_entry in screen.buttons:
				var entry: Dictionary = raw_entry
				if str(entry.get("id", "")).begins_with("setup:add:"):
					last = entry
			assert_false(last.is_empty(), "setup drew no club row at %s touch=%s" % [vp, touch])
			assert_lte((last["rect"] as Rect2).end.y, content_bottom + 0.01,
				"the last setup club reached the bar at %s touch=%s" % [vp, touch])
			screen.body.scroll_to(0.0)
			screen.click("setup:picker")
			assert_true(screen.sheets.setup.picker_open,
				"the setup picker did not open at %s touch=%s" % [vp, touch])
			var list := screen.sheets.setup.strip.pick_list()
			assert_not_null(list, "the setup picker drew no list at %s touch=%s" % [vp, touch])
			assert_lte(list.position.y + list.size.y, content_bottom + 0.01,
				"the open setup league list entered the bar at %s touch=%s" % [vp, touch])
			screen.click("setup:picker")
	screen.queue_free()


func _tap_h(base: float, touch: bool) -> float:
	return maxf(base, 44.0) if touch else base


func _next_below(items: Array, rect: Rect2) -> Rect2:
	var best := Rect2()
	for raw in items:
		var other: Rect2 = (raw as Dictionary)["rect"]
		if is_equal_approx(other.position.x, rect.position.x) \
				and is_equal_approx(other.position.y, rect.position.y) \
				and is_equal_approx(other.size.x, rect.size.x) \
				and is_equal_approx(other.size.y, rect.size.y):
			continue
		if other.position.x >= rect.end.x - 0.01 or other.end.x <= rect.position.x + 0.01:
			continue
		if other.position.y < rect.end.y - 0.01:
			continue
		if best == Rect2() or other.position.y < best.position.y:
			best = other
	return best


func _assert_bands(items: Array, tag: String) -> Vector2i:
	var counts := Vector2i.ZERO
	for raw in items:
		var item: Dictionary = raw
		var kind := str(item.get("kind", ""))
		if kind != "caption" and kind != "note":
			continue
		var rect: Rect2 = item["rect"]
		var caption := kind == "caption"
		var design := InterestBoard.CAPTION_H if caption else InterestBoard.NOTE_H
		var role := InterestBoard.CAPTION_SIZE if caption else InterestBoard.NOTE_SIZE
		var font: Font = UiTypography.font(role)
		var size: int = UiTypography.size(role)
		assert_almost_eq(rect.size.y, InterestBoard.band_h(design, font, size), 0.01,
			"a %s band did not use its helper at %s" % [kind, tag])
		var asc: float = font.get_ascent(size)
		var desc: float = font.get_descent(size)
		var glyph_top: float = rect.position.y + (rect.size.y - asc - desc) * 0.5
		var glyph_bottom: float = glyph_top + asc + desc
		assert_gte(glyph_top - rect.position.y, 4.0 - 0.01,
			"a %s band clipped its top at %s" % [kind, tag])
		assert_lte(glyph_bottom, rect.end.y - 4.0 + 0.01,
			"a %s band clipped its bottom at %s" % [kind, tag])
		var next := _next_below(items, rect)
		if next != Rect2():
			assert_gte(next.position.y - glyph_bottom, 8.0 - 0.01,
				"a %s band crowded the next control at %s" % [kind, tag])
		if caption:
			counts.x += 1
		else:
			counts.y += 1
	return counts


func test_setup_caption_and_note_bands_clear_their_neighbours() -> void:
	var club := {"id": "ENG-MUN1", "name": "Manchester United", "abbr": "MUN"}
	var sheet := LeagueSetupSheet.new()
	for raw in [Vector2(1280.0, 720.0), Vector2(913.0, 411.0)]:
		var vp: Vector2 = raw
		for touch in [false, true]:
			var filled := {"touch": touch, "query": "man", "clubs": [club], "picks": [club],
				"results": [club], "nations": [], "leagues": [], "league": "", "count": 1,
				"tab": "selected", "picker_open": false, "picker_mark": "", "alerts": "",
				"bar_shown": true, "auto": false}
			var items: Array = sheet.layout(vp, filled)
			var counts := _assert_bands(items, "setup %s touch=%s" % [vp, touch])
			assert_gte(counts.x, 1, "setup lost a caption at %s touch=%s" % [vp, touch])
			for raw_item in items:
				var item: Dictionary = raw_item
				if str(item.get("kind", "")) == "caption":
					assert_almost_eq((item["rect"] as Rect2).size.y,
						InterestBoard.caption_h(), 0.01,
						"a setup caption left its band at %s touch=%s" % [vp, touch])
			var empty := filled.duplicate(true)
			empty["clubs"] = []
			empty["picks"] = []
			empty["results"] = []
			empty["count"] = 0
			var empty_items: Array = sheet.layout(vp, empty)
			var empty_counts := _assert_bands(empty_items,
				"setup empty %s touch=%s" % [vp, touch])
			assert_gte(empty_counts.y, 1, "setup lost its empty note at %s touch=%s" % [vp, touch])
			for raw_item in empty_items:
				var item: Dictionary = raw_item
				if str(item.get("kind", "")) == "note":
					assert_almost_eq((item["rect"] as Rect2).size.y, InterestBoard.note_h(),
						0.01, "the setup empty note left its band at %s touch=%s" % [vp, touch])


func test_setup_club_rows_use_the_stack_pitch_and_reserve_controls() -> void:
	var club := {"id": "ENG-MUN1", "name": "Manchester United", "abbr": "MUN"}
	var sheet := LeagueSetupSheet.new()
	for vp in [Vector2(1280.0, 720.0), Vector2(913.0, 411.0)]:
		for touch in [false, true]:
			var view := {"touch": touch, "query": "man", "clubs": [club], "picks": [],
				"results": [], "nations": [], "leagues": [], "league": "", "count": 1,
				"tab": "selected", "picker_open": false, "picker_mark": "", "alerts": "",
				"bar_shown": true, "auto": false}
			var items: Array = sheet.layout(vp, view)
			var row := _item(items, "club:ENG-MUN1")
			assert_false(row.is_empty(),
				"setup drew no club row at %s touch=%s" % [vp, touch])
			var min_h: float = 48.0 if touch else LeagueExtra.ROW_H + 6.0
			assert_almost_eq((row["rect"] as Rect2).size.y,
				_tap_h(InterestRows.club_height(min_h), touch), 0.01,
				"a setup club row left its two-line stack at %s touch=%s" % [vp, touch])
			assert_eq(float(row.get("right_reserve", 0.0)), LeagueSetupSheet.ROW_RESERVE,
				"a setup club row dropped its right-hand reserve at %s touch=%s" % [vp, touch])
			var remove := _item(items, "setup:remove:ENG-MUN1")
			assert_true((row["rect"] as Rect2).encloses(remove["rect"] as Rect2),
				"REMOVE left its taller setup row at %s touch=%s" % [vp, touch])
			var alerts := _item(items, "setup:alerts:ENG-MUN1")
			assert_almost_eq((alerts["rect"] as Rect2).get_center().y,
				(row["rect"] as Rect2).get_center().y, 0.01,
				"ALERTS left the setup row's centre at %s touch=%s" % [vp, touch])


func test_the_catch_up_setup_predicate_reads_a_clean_case_and_catches_a_dirty_one() -> void:
	var clean := {
		"opening_date": "2026-07-01",
		"fixtures": [
			{"id": "a", "status": "played", "kickoff": "2026-02-01", "midseason": true,
				"summary_only": true, "events": 0, "clips": 0},
			{"id": "b", "status": "pending", "kickoff": "2026-07-08", "midseason": true,
				"summary_only": false, "events": 0, "clips": 0},
		],
		"tables": [{"club_id": "X", "competition_id": "PL", "played": 10,
			"expected_played": 10, "points": 20, "expected_points": 20}],
		"ties": [{"competition_id": "FAC", "round_id": "R1", "round_date": "2026-05-01",
			"winner_club_id": "X", "drawn": true, "ties": 2}],
		"stats": [{"player_id": "P", "goals": 3, "summary_goals": 3,
			"expected_goals": 3, "expected_summary": 3}],
		"forms_max": 5, "deterministic": true,
	}
	var clean_report := LeagueSetupConstraints.scan("catchup",
		{"catchup_cases": [clean]})
	assert_true(bool(clean_report.get("ok", false)),
		"a clean catch-up case raised %s" % JSON.stringify(clean_report.get("breaches")))
	var dirty: Dictionary = clean.duplicate(true)
	(dirty["fixtures"] as Array)[0] = {
		"id": "a", "status": "played", "kickoff": "2026-02-01", "midseason": true,
		"summary_only": true, "events": 1, "clips": 0,
	}
	var dirty_report := LeagueSetupConstraints.scan("catchup",
		{"catchup_cases": [dirty]})
	var ids: Array = []
	for item in (dirty_report.get("breaches", []) as Array):
		var id := str((item as Dictionary).get("id", ""))
		if not ids.has(id):
			ids.append(id)
	assert_eq(ids, ["C-SETUP-18"], "a dirty catch-up case did not trip C-SETUP-18")


func test_a_long_setup_club_list_still_scrolls_clear_of_the_bottom_band() -> void:
	var clubs: Array = []
	for i in range(30):
		clubs.append({"id": "ENG-C%d" % i, "name": "Club %d" % i, "abbr": "C%d" % i})
	var vp := Vector2(913.0, 411.0)
	var view := {"touch": true, "query": "club", "clubs": clubs, "picks": [], "results": [],
		"nations": [], "leagues": [], "league": "", "count": clubs.size(),
		"tab": "selected", "picker_open": false, "picker_mark": "", "alerts": "",
		"bar_shown": true, "auto": false}
	var items: Array = LeagueSetupSheet.new().layout(vp, view)
	var body := LeagueBody.new()
	body.set_sheet(items, vp, true, 0.0)
	assert_gt(body.max_scroll(), 0.0, "a full setup club list did not overflow a phone sheet")
	body.scroll_to(body.max_scroll())
	var bottom := 0.0
	for raw in body.content:
		bottom = maxf(bottom, ((raw as Dictionary)["rect"] as Rect2).end.y)
	var usable: float = vp.y - 56.0
	assert_lte(bottom - body.scroll, usable - 24.0 + 0.01,
		"the last setup club scrolled into the reserved bottom band")
	assert_gte(bottom - body.scroll, usable - 24.0 - 0.01,
		"the setup list kept less than the scroll end pad")
	body.free()
