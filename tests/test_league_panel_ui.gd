extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_panel_103")
var CACHE_DIR := TestScratch.dir("cache_test_panel_103")
var PREFS := TestScratch.file("test_league_panel_103.cfg")

const SEED := 103

var game = null
var open_ready := false

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	var built := LeagueSeasonReport.create("_panel_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the panel pristine was not created")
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
			game.menus.league.detach_season()
			game.menus.league.close()
		game.queue_free()
		await get_tree().process_frame
	if LeagueSeasonReport.active != null:
		LeagueSeasonReport.active.close()
	LeagueSaveBoot.close()
	open_ready = false
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func screen():
	return game.menus.league.screen

func panel() -> LeaguePanel:
	return screen().panel

func vp() -> Vector2:
	return screen().design_vp()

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
	assert_true(false, "no button %s on screen %s" % [id, screen().mode])


func open_panel() -> void:
	if panel().target < 0.5:
		panel().open()
	panel().settle()
	screen().refresh()

func press_nav(id: String) -> void:
	open_panel()
	var list: Array = panel().items()
	for i in range(list.size()):
		if str(list[i]["id"]) == id:
			press(panel().item_rect(vp(), i).get_center())
			panel().settle()
			return
	assert_true(false, "no panel row %s" % id)

func new_season() -> void:
	assert_true(open_ready, "the panel pristine was never minted")
	var previous: LeagueSeasonReport = LeagueSeasonReport.active
	var season := TestSeasonMint.restore(SAVE_DIR, "Panel Hub", TestSeasonMint.PRISTINE,
		previous)
	assert_not_null(season, "could not restore a panel hub: %s" % LeagueSaveErrors.last)
	game.menus.league.show_season(season)
	assert_eq(screen().mode, "hub", "could not open a season")

func _menu_door(id: String) -> Rect2:
	for b in MenuLayout.door_rects(game.menus.shell.design_vp(), bool(game.menus.shell.has_match),
			bool(game.menus.shell.has_season)):
		if str(b["id"]) == id:
			return b["rect"]
	return Rect2()


func test_the_hub_has_no_bottom_door_bar_and_keeps_back_and_continue() -> void:
	new_season()
	var ids: Array = []
	var back := Rect2()
	var cont := Rect2()
	for item in screen().buttons:
		ids.append(str(item["id"]))
		if str(item["id"]) == "back":
			back = item["rect"]
		if str(item["id"]) == "continue":
			cont = item["rect"]
	for gone in ["table", "calendar", "system"]:
		assert_false(ids.has(gone), "the hub still carries the %s door" % gone)
	assert_true(ids.has("continue"), "the hub lost CONTINUE")
	assert_true(ids.has("back"), "the hub lost BACK")
	assert_almost_eq(back.position.x, 24.0, 0.5, "BACK is not top-left")
	assert_almost_eq(cont.end.x, vp().x - 24.0, 0.5, "CONTINUE is not top-right")
	assert_lte(back.end.y, LeagueChrome.HEADER, "BACK left the header")
	assert_lte(cont.end.y, LeagueChrome.HEADER, "CONTINUE left the header")

	assert_almost_eq(screen().body.size.y,
		StatusBarLayout.content_bottom(vp(), 0.0, UiTheme.medium(), true) - LeagueBody.TOP,
		0.5, "the hub body does not end above its status bar")


	var back_item := {}
	for item in screen().buttons:
		if str(item["id"]) == "back":
			back_item = item
	assert_true(bool(back_item.get("disabled", false)), "the root BACK door is not disabled")
	press_id("back")
	assert_true(game.menus.league_active(), "BACK at the root left the league")
	assert_eq(screen().mode, LeagueModes.MODE_HUB, "BACK at the root moved the sheet")
	press_nav("nav:system")
	press_id("sys:menu")
	assert_false(game.menus.league_active(), "MAIN MENU did not leave the league")


func test_the_drawer_never_sits_on_a_front_door_form() -> void:
	new_season()

	open_panel()
	assert_eq(screen().mode, "hub", "the panel did not open on the hub")
	game.menus.open_menu()
	press(_menu_door("new_league").get_center())
	if game.menus.shell.screen == AppShell.SCREEN_CONFIRM:
		press(game.menus.shell.confirm.rect_for("confirm").get_center())
	assert_eq(screen().mode, "wizard", "NEW LEAGUE did not open the form")
	assert_eq(str(screen().overlay.active_pose), "", "the front door kept a panel reading")
	assert_false(panel().is_open(), "the season's drawer was left out over the form")
	assert_eq(panel().slide, 0.0, "the drawer was still sliding over the form")
	var door: Rect2 = panel().tab_rect(vp())


	assert_eq(panel().hit(door.get_center(), vp()), "", "the form answers a press for a plate it does not paint")
	assert_eq(panel().hit(Vector2(door.end.x + 8.0, door.get_center().y), vp()), "",
		"the form answers a press beside its plate")
	for i in range(LeaguePanel.ITEMS.size()):
		var row: Rect2 = panel().item_rect(vp(), i)
		assert_eq(panel().hit(row.get_center(), vp()), "", "a nav row answers over the form")

	assert_ne(screen().button_at(door.get_center()), "panel", "the plate shadows the form's own control")

	new_season()
	var painted: Rect2 = panel().tab_rect(vp())
	assert_eq(panel().hit(painted.get_center(), vp()), "panel", "the painted plate answers nothing")
	assert_eq(panel().hit(Vector2(painted.end.x + 6.0, painted.get_center().y), vp()), "",
		"a press beside the painted plate opened the drawer")

func test_the_drawer_door_sits_in_the_header_band_over_no_row() -> void:
	var saved_touch: bool = bool(game.touch)
	game.touch = true
	new_season()
	for pair in [["nav:fixtures", "hub"], ["nav:table", "table"], ["nav:calendar", "calendar"]]:
		press_nav(str(pair[0]))
		assert_eq(screen().mode, str(pair[1]), "the drawer did not open %s" % pair[1])
		assert_true(bool(screen().touch), "the pose did not come up as a touch sheet for %s" % pair[1])
		var door: Rect2 = panel().tab_rect(vp())
		assert_eq(door, LeagueExtra.nav_rect(vp(), true),
			"the drawer door left the header at %s" % pair[1])
		assert_lte(door.end.y, LeagueChrome.HEADER, "the drawer door left the header band on %s" % pair[1])
		assert_gte(screen().body.position.y, LeagueChrome.HEADER,
			"the body climbed under the header on %s" % pair[1])
		assert_eq(screen().button_at(door.get_center()), "panel",
			"the drawer door's press went elsewhere on %s" % pair[1])
		for item in screen().buttons:
			if bool(item.get("pinned", false)):
				continue
			var row := Rect2((item["rect"] as Rect2).position + screen().body.position,
				(item["rect"] as Rect2).size)
			assert_false(row.intersects(door),
				"%s's row %s sits under the drawer door" % [pair[1], str(item.get("id", ""))])
	game.touch = saved_touch
	screen().refresh()


func test_the_desktop_drawer_door_sits_in_the_header_band_over_no_row() -> void:
	new_season()
	for pair in [["nav:fixtures", "hub"], ["nav:table", "table"], ["nav:calendar", "calendar"],
			["nav:interest", "interest"], ["nav:stats", "stats"], ["nav:system", "system"]]:
		press_nav(str(pair[0]))
		assert_eq(screen().mode, str(pair[1]), "the drawer did not open %s" % pair[1])
		assert_false(bool(screen().touch), "the pose came up as a touch sheet for %s" % pair[1])
		var door: Rect2 = panel().tab_rect(vp())
		assert_eq(door, LeagueExtra.nav_rect(vp()),
			"the desktop drawer door left the header at %s" % pair[1])
		assert_lte(door.end.y, LeagueChrome.HEADER,
			"the desktop drawer door left the header band on %s" % pair[1])
		assert_gte(screen().body.position.y, door.end.y,
			"the body climbed under the desktop drawer door on %s" % pair[1])
		assert_eq(screen().button_at(door.get_center()), "panel",
			"the desktop drawer door's press went elsewhere on %s" % pair[1])
		var bold: Font = UiTheme.bold()
		var band := LeagueExtra.header_band(vp(), bold, "TITLE", "", 152.0)
		assert_gte((band["title_rect"] as Rect2).position.x, door.end.x + LeagueExtra.NAV_LANE,
			"the desktop title lane sits on the drawer door on %s" % pair[1])
		if screen().has_search():
			var field: Rect2 = screen().search.field_rect()
			if field != Rect2():
				assert_false(field.intersects(door),
					"the desktop search field sits on the drawer door on %s" % pair[1])
				assert_gte(field.position.x, door.end.x,
					"the desktop search field left its lane on %s" % pair[1])
		for item in screen().buttons:
			if bool(item.get("pinned", false)):
				continue
			var row := Rect2((item["rect"] as Rect2).position + screen().body.position,
				(item["rect"] as Rect2).size)
			assert_false(row.intersects(door),
				"%s's row %s sits under the desktop drawer door" % [pair[1], str(item.get("id", ""))])


func test_the_panel_slides_open_navigates_and_closes() -> void:
	new_season()
	assert_false(panel().is_open(), "the panel opened by itself")
	press(panel().tab_rect(vp()).get_center())
	assert_true(panel().is_open(), "the panel did not open")
	panel().update(0.5)
	assert_almost_eq(panel().slide, 1.0, 0.01, "the panel did not settle open")
	assert_true(panel().item_rect(vp(), 0).position.x > 0.0, "the rows did not slide in")
	press_nav("nav:table")
	assert_eq(screen().mode, "table", "the panel did not open the table")
	assert_false(panel().is_open(), "the panel stayed open over the table")
	open_panel()
	press_nav("nav:calendar")
	assert_eq(screen().mode, "calendar", "the panel did not open the calendar")
	open_panel()
	press_nav("nav:fixtures")
	assert_eq(screen().mode, "hub", "Today's Fixtures did not come back")

	open_panel()
	press(Vector2(vp().x - 30.0, vp().y * 0.5))
	panel().settle()
	assert_false(panel().is_open(), "a press beside the panel did not close it")
	assert_eq(screen().mode, "hub", "closing the panel changed the sheet")

func test_every_panel_destination_opens() -> void:
	new_season()
	for pair in [["nav:table", "table"], ["nav:calendar", "calendar"], ["nav:interest", "interest"],
			["nav:player_interest", "player_interest"], ["nav:stats", "stats"],
			["nav:news", "news_hub"], ["nav:system", "system"], ["nav:fixtures", "hub"]]:
		press_nav(str(pair[0]))
		assert_eq(screen().mode, str(pair[1]), "the panel did not open %s" % pair[1])
		screen().queue_redraw()
		await get_tree().process_frame
	assert_eq(screen().mode, "hub", "the last destination did not land on the hub")

func test_the_news_badge_syncs_with_followed_alerts() -> void:
	new_season()
	var save = screen().season.save
	var club := str(PLDatabase.row("SELECT id FROM club ORDER BY id LIMIT 1;").get("id", ""))
	NewsStore.ingest({"category": "transfers", "kind": "signed", "date": str(save.current_date()),
		"dedupe": "panel_badge|1", "facts": {"club_id": club}, "saga_key": "", "ref_kind": "",
		"ref_id": "", "visual_kind": "transfer", "season_index": save.season_index()})
	assert_eq(panel().news_unread, 0, "a fresh drawer showed an unread badge")
	screen().click("interest:add:%s" % club)
	assert_eq(panel().news_unread, 1, "following unread news did not raise the badge")
	open_panel()
	press_nav("nav:news")
	assert_eq(screen().mode, "news_hub", "the drawer did not reach the news hub")


func test_the_panel_icons_are_distinct_assets() -> void:
	var seen := {}
	for item in LeaguePanel.ITEMS:
		var name := str(item["icon"])
		var path := "res://assets/ui/league/%s.png" % name
		if not ResourceLoader.exists(path):
			path = "res://assets/icons/league/%s.png" % name
		assert_true(ResourceLoader.exists(path), "no icon for %s" % name)
		assert_false(seen.has(path), "two panel rows share an icon")
		seen[path] = true
	for name in ["fixtures", "news", "table", "calendar", "interest", "player_interest", "stats",
			"system"]:
		var image := Image.new()
		assert_eq(image.load("res://assets/ui/league/%s.png" % name), OK, "%s icon did not load" % name)
		assert_eq(image.get_format(), Image.FORMAT_RGBA8, "%s icon is not RGBA" % name)
		assert_true(image.get_pixel(0, 0).a < 0.5, "%s icon has an opaque corner" % name)


func test_the_interest_list_searches_adds_and_removes() -> void:
	new_season()
	press_nav("nav:interest")
	assert_eq(screen().mode, "interest", "the panel did not open Teams of Interest")
	var note := false
	for item in screen().buttons:
		if str(item["kind"]) == "note":
			note = true
	assert_true(note, "an empty shortlist has no empty state")
	for code in [KEY_A, KEY_R, KEY_S]:
		assert_true(screen().key(code), "the search field ignored a letter")
	var results: Array = screen().current_view()["results"]
	assert_false(results.is_empty(), "the search found no club")
	press_id("interest:add:ENG-ARS1")
	assert_true((LeagueSeasonReport.active.state()["interests"] as Array).has("ENG-ARS1"),
		"the search did not mark the club")
	assert_eq(str(screen().state.interest_query), "", "adding a club kept the query")
	press_id("interest:remove:ENG-ARS1")
	assert_false((LeagueSeasonReport.active.state()["interests"] as Array).has("ENG-ARS1"),
		"the remove chip did not unmark")
	press_id("back")
	assert_eq(screen().mode, "hub", "Back did not leave the list")

func test_a_followed_club_reads_watch_on_the_planner() -> void:
	new_season()
	var plan: Array = screen().current_view()["plan"]
	var fixture: Dictionary = plan[0]
	var club := str(fixture["home_club_id"])
	LeagueSeasonReport.active.set_interest(club, true)
	screen().refresh()
	for item in screen().current_view()["plan"]:
		if str(item["home_club_id"]) == club or str(item["away_club_id"]) == club:
			assert_true(bool(item["watch"]), "a followed club's fixture reads Auto")
	LeagueSeasonReport.active.set_interest(club, false)
	screen().refresh()


func test_stats_lists_reports_and_the_podium_when_available() -> void:
	new_season()
	press_nav("nav:stats")
	assert_eq(screen().mode, "stats", "the panel did not open Stats")
	press_id("statstab:matchdays")
	var note := false
	for item in screen().buttons:
		if str(item["kind"]) == "note":
			note = true
	assert_true(note, "Stats with no played day has no empty state")
	LeagueSeasonReport.active.advance()
	screen().refresh()
	var day := ""
	for item in screen().buttons:
		if str(item["kind"]) == "day":
			day = str(item["id"])
	assert_true(day != "", "Stats did not list the played matchday")
	press_id(day)
	assert_eq(screen().mode, "report", "a Stats matchday did not open its roundup")
	assert_false(screen().state.roundup.is_empty(), "the roundup is empty")
	assert_eq(str(screen().state.report_back), "stats", "the report forgot it came from Stats")
	press_id("back")
	assert_eq(screen().mode, "stats", "Back did not return to Stats")


	press_id(day)
	var clock := str(LeagueSeasonReport.active.state()["date"])
	press_id("continue")
	assert_eq(screen().mode, "stats", "CONTINUE on the Stats roundup left Stats")
	assert_eq(str(LeagueSeasonReport.active.state()["date"]), clock,
		"CONTINUE on the Stats roundup moved the clock")
	PLDatabase.execute("UPDATE league_fixture SET home_goals = 1, away_goals = 0, status = 'played';")
	LeagueSeasonReport.active.record.standings.recompute()
	LeagueSeasonReport.active.save.set_status("complete")
	LeagueSeasonReport.active.save.reload()
	press_nav("nav:stats")
	var podium_door := false
	for item in screen().buttons:
		if str(item["id"]) == "stats:podium":
			podium_door = true
	assert_true(podium_door, "a complete season's Stats has no Podium door")
	press_id("stats:podium")
	assert_eq(screen().mode, "podium", "the Stats Podium door did not open")


func test_results_continue_returns_to_todays_fixtures_without_settling() -> void:
	new_season()
	press_id("continue")
	assert_eq(screen().mode, "report", "CONTINUE did not land on the day's results")
	assert_false(screen().state.roundup.is_empty(), "the results sheet has nothing to read")
	var cont := Rect2()
	var back := Rect2()
	for item in screen().buttons:
		if str(item["id"]) == "continue":
			cont = item["rect"]
		elif str(item["id"]) == "back":
			back = item["rect"]
	assert_true(cont.size.x > 0.0, "RESULTS lost the hub's CONTINUE")
	assert_almost_eq(cont.end.x, vp().x - 24.0, 0.5, "RESULTS CONTINUE is not top-right")
	assert_eq(back, LeagueExtra.back_rect(), "RESULTS BACK left the header lane")
	assert_gt(cont.position.x, back.end.x, "the two header doors sit on each other")
	var read := _roundup_day()
	var clock := str(screen().season.state()["date"])
	var settled := int(LeagueSeasonReport.active.record.fixtures.played())
	assert_true(clock > read, "the clock did not stand on the day after the settled one")
	press_id("continue")
	assert_eq(screen().mode, "hub", "CONTINUE on RESULTS did not return to Today's Fixtures")
	assert_eq(str(screen().season.state()["date"]), clock, "CONTINUE on RESULTS moved the clock")
	assert_eq(int(LeagueSeasonReport.active.record.fixtures.played()), settled,
		"CONTINUE on RESULTS settled another day")
	assert_eq(str(screen().current_view()["date"]), clock, "the hub named another day")
	var plan: Array = screen().current_view()["plan"]
	assert_eq(plan.size(), screen().season.record.fixtures.on(clock).size(),
		"the hub did not list the clock day's fixtures")
	if plan.is_empty():
		var move_on := false
		for item in screen().buttons:
			if str(item.get("kind", "")) == "empty" \
					and str(item.get("label", "")).begins_with("No fixtures on this day"):
				move_on = true
		assert_true(move_on, "an empty clock day offered no move-on note")


	var root_back := {}
	for item in screen().buttons:
		if str(item["id"]) == "back":
			root_back = item
	assert_true(bool(root_back.get("disabled", false)), "the Results page stayed behind BACK")

func _roundup_day() -> String:
	if screen().state.roundup.is_empty():
		return ""
	return str((screen().state.roundup[0].get("fixture", {}) as Dictionary).get("kickoff", ""))


func test_the_pinned_doors_paint_on_a_layer_above_the_clipped_body() -> void:
	new_season()
	var body: LeagueBody = screen().body
	var layer: LeaguePinned = screen().pinned
	assert_not_null(layer, "the screen never built the pinned-door layer")
	if layer == null:
		return
	assert_is(layer.body, body, "the pinned layer paints another body's doors")
	assert_false(layer.clip_contents, "the pinned layer clips the doors it paints")
	assert_gt(layer.get_index(), body.get_index(), "the pinned layer paints under the rows")
	assert_false(layer.fonts.is_empty(), "the pinned layer was handed no font set")
	assert_almost_eq(layer.size.x, vp().x, 0.5, "the pinned layer is not the sheet's width")
	assert_almost_eq(layer.size.y, vp().y, 0.5, "the pinned layer is not the sheet's height")


	var band := Rect2(body.position, body.size)
	var doors := 0
	for item in screen().buttons:
		if not bool(item.get("pinned", false)) or bool(item.get("in_band", false)):
			continue
		if str(item.get("id", "")) == "":
			continue
		doors += 1
		var rect: Rect2 = item["rect"]
		assert_false(band.encloses(rect), "%s sits inside the clipped band" % str(item["id"]))
	assert_gte(doors, 2, "the hub pinned fewer doors than BACK and CONTINUE")

	press_nav("nav:table")
	var tband := Rect2(screen().body.position, screen().body.size)
	var readings := 0
	for item in screen().buttons:
		var id := str(item["id"])
		if not id.begins_with("tbl:mode:"):
			continue
		readings += 1
		assert_true(bool(item.get("pinned", false)), "%s scrolls away" % id)
		assert_false(tband.encloses(item["rect"]), "%s sits inside the clipped band" % id)
	assert_eq(readings, 3, "the table lost a reading door")
	press_id("back")

func test_the_stat_hub_deep_link_returns_to_the_wiki_and_the_table() -> void:
	new_season()
	press_nav("nav:table")
	assert_eq(screen().mode, "table", "the table did not open before the club page")
	var wiki = game.wiki_host
	wiki.open_page_over_league("team", "ENG-ARS1")
	await get_tree().process_frame
	assert_true(wiki.is_open(), "the club page did not open over the league")
	assert_false(game.menus.league_active(), "the league stayed painted under the page")
	var page_before: Dictionary = wiki.screen.current().duplicate(true)
	wiki.screen.emit_signal("stat_hub_requested", "club.cash", "country", "")
	await get_tree().process_frame
	assert_eq(screen().mode, "stats", "VIEW LEADERBOARD did not open the Stat Hub")
	assert_true(game.menus.league_active(), "the league layer did not come back")
	assert_false(wiki.layer.visible, "the wiki layer stayed over the hub")
	assert_true(wiki.is_open(), "the deep link closed the encyclopedia")
	var filters: Dictionary = screen().state.stats_filter
	assert_eq(str(filters["tab"]), "clubs", "the jump did not open the clubs tab")
	assert_eq(str(filters["club_family"]), "finances", "the jump lost the metric family")
	assert_eq(str(filters["club_metric"]), "club.cash", "the jump lost the metric")
	assert_eq(str(filters["scope"]), "country", "the jump lost the country scope")
	assert_eq(str(filters["scope_id"]), "ENG", "the jump lost the club's country")
	assert_eq(str((filters["focus"] as Dictionary).get("page", "")), "team",
		"the jump lost its focus page")
	assert_eq(str((filters["focus"] as Dictionary).get("id", "")), "ENG-ARS1",
		"the jump lost its focused club")
	assert_eq(str(wiki.screen.current().get("page", "")), str(page_before["page"]),
		"the jump moved the wiki page")
	assert_eq(str(wiki.screen.current().get("id", "")), str(page_before["id"]),
		"the jump moved the wiki id")
	var hub_row: Dictionary = {}
	for item in screen().buttons:
		if str(item["id"]) == "club:ENG-ARS1":
			hub_row = item
	assert_false(hub_row.is_empty(), "the focused club row is missing from the hub")
	assert_true(bool((hub_row["row"] as Dictionary).get("focus", false)),
		"the focused row lost its highlight")
	assert_false(bool(filters.get("focus_scroll", true)), "the hub did not scroll once")
	press_id("back")
	await get_tree().process_frame
	assert_eq(screen().mode, "table", "the stashed league sheet was not restored")
	assert_true(wiki.layer.visible, "the wiki layer did not come back")
	assert_eq(str(wiki.screen.current().get("page", "")), str(page_before["page"]),
		"BACK did not restore the exact wiki page")
	assert_eq(str(wiki.screen.current().get("id", "")), str(page_before["id"]),
		"BACK did not restore the exact wiki id")
	assert_false(game.menus.league_active(), "the league stayed painted over the returned page")
	assert_true(screen().state.stats_return.is_empty(), "the return stash was kept after BACK")
	wiki.screen.close()
	await get_tree().process_frame
	assert_eq(screen().mode, "table", "closing the page did not return to the table")
	assert_true(game.menus.league_active(), "closing the page did not give the league back")
	press_id("back")

func test_the_wiki_news_door_opens_the_club_filtered_hub_and_returns() -> void:
	new_season()
	press_nav("nav:table")
	var wiki = game.wiki_host
	wiki.open_page_over_league("team", "ENG-ARS1")
	await get_tree().process_frame
	assert_true(wiki.is_open(), "the club page did not open over the league")
	assert_true(bool(wiki.screen.get("news_available")), "the club page hid its NEWS door")
	assert_true(WikiDoors.press(wiki.screen, "news"), "the club NEWS door refused")
	await get_tree().process_frame
	assert_eq(screen().mode, "news_hub", "the NEWS door opened another mode")
	assert_eq(str(screen().state.news_filter["club_id"]), "ENG-ARS1",
		"the NEWS door lost the club filter")
	assert_true(game.menus.league_active(), "the league layer did not come back")
	assert_false(wiki.layer.visible, "the wiki layer stayed over the news hub")
	assert_true(wiki.is_open(), "the NEWS door closed the encyclopedia")
	assert_false(screen().state.news_return.is_empty(), "the return stash was not kept")
	TestLeagueNewsRig.back(screen())
	await get_tree().process_frame
	assert_eq(screen().mode, "table", "BACK did not restore the stashed league sheet")
	assert_true(wiki.layer.visible, "the wiki layer did not come back")
	assert_eq(str(wiki.screen.current().get("page", "")), "team", "BACK lost the wiki page")
	assert_eq(str(wiki.screen.current().get("id", "")), "ENG-ARS1", "BACK lost the wiki id")
	assert_true(screen().state.news_return.is_empty(), "BACK kept the return stash")
	assert_false(game.menus.league_active(), "the league stayed painted over the returned page")
	wiki.screen.close()
	await get_tree().process_frame
	assert_eq(screen().mode, "table", "closing the page did not return to the table")
	assert_true(game.menus.league_active(), "closing the page did not give the league back")
	press_id("back")

func test_stat_hub_pager_turns_bounded_player_pages() -> void:
	new_season()
	press_nav("nav:stats")
	assert_eq(screen().mode, "stats", "Stats did not open")
	press_id("statstab:players")
	assert_eq(str(screen().state.stats_filter["tab"]), "players", "the players tab refused")
	var filters: Dictionary = screen().state.stats_filter
	assert_eq(str(filters["player_metric"]), "player.overall", "players did not default to overall rating")
	assert_eq(str(filters["scope"]), "league", "players did not default to league scope")
	var rows := 0
	var next_rect := Rect2()
	for item in screen().buttons:
		var id := str(item["id"])
		if id.begins_with("player:"):
			rows += 1
		elif id == "statspage:1":
			next_rect = item["rect"]
	assert_lte(rows, 50, "the hub drew more than 50 player rows")
	assert_eq(rows, 50, "the fixture league did not fill a page of players")
	assert_false(next_rect.size == Vector2.ZERO, "a full page drew no NEXT control")
	assert_lte((screen().sheets.stats.strip._hubrows as Array).size(), 50,
		"the drawn hub row widgets were not bounded to 50")
	var body: LeagueBody = screen().body
	body.scroll_to(body.max_scroll())
	screen().refresh()
	press_id("statspage:1")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 1, "NEXT did not turn to page 2")
	assert_almost_eq(body.scroll, 0.0, 0.5, "turning a page did not scroll back to the top")
	var now_rows := 0
	for item in screen().buttons:
		if str(item["id"]).begins_with("player:"):
			now_rows += 1
	assert_lte(now_rows, 50, "the second page drew more than 50 rows")
	assert_lte((screen().sheets.stats.strip._hubrows as Array).size(), 50,
		"the hub row pool was not bounded on page 2")
	press_id("back")


func test_stat_hub_player_jump_lands_on_the_focused_page() -> void:
	new_season()
	press_nav("nav:table")
	var index := StatCohortIndex.shared()
	var leagues: Array = index.scope_ids("league")
	assert_gt(leagues.size(), 0, "the panel season has no active league")
	var league_id := str(leagues[0])
	var full := index.leaderboard("player.overall", "league", league_id)
	assert_gt(full.size(), 75, "the panel player cohort is too small for a page jump")
	var target := str((full[73] as Dictionary).get("id", ""))
	var wiki = game.wiki_host
	wiki.open_page_over_league("player", target)
	await get_tree().process_frame
	wiki.screen.emit_signal("stat_hub_requested", "player.overall", "league", "")
	await get_tree().process_frame
	assert_eq(screen().mode, "stats", "the player deep link did not open the hub")
	var filters: Dictionary = screen().state.stats_filter
	assert_eq(str(filters["tab"]), "players", "the player jump opened the wrong tab")
	assert_eq(str(filters["player_metric"]), "player.overall", "the player jump opened another metric")
	assert_eq(str(filters["scope"]), "league", "the player jump opened another scope")
	assert_eq(str(filters["scope_id"]), league_id, "the player jump opened another league")
	assert_eq(int((filters["players"] as Dictionary)["page"]), 1,
		"the player jump did not open the page holding the entity")
	assert_false(bool(filters["focus_scroll"]), "the focused row was not scrolled into view once")
	var found := false
	for item in screen().buttons:
		if str(item["id"]) == "player:" + target:
			found = true
	assert_true(found, "the focused player is missing from the landed page")
	wiki.screen.close()
	await get_tree().process_frame
	press_id("back")


func test_a_stat_hub_row_returns_to_the_hub_before_the_league_sheet() -> void:
	new_season()
	press_nav("nav:table")
	var wiki = game.wiki_host
	wiki.open_page_over_league("team", "ENG-ARS1")
	await get_tree().process_frame
	wiki.screen.emit_signal("stat_hub_requested", "club.cash", "country", "")
	await get_tree().process_frame
	assert_eq(screen().mode, "stats", "the deep link did not open the hub")
	press_id("club:ENG-MUN1")
	await get_tree().process_frame
	assert_true(wiki.is_open(), "a hub row did not open the club page")
	assert_eq(str(wiki.screen.current().get("id", "")), "ENG-MUN1",
		"the hub row opened another club")
	wiki.screen.close()
	await get_tree().process_frame
	assert_true(game.menus.league_active(), "closing the page did not return to the hub")
	assert_eq(screen().mode, "stats", "closing the page left the Stat Hub")
	assert_eq(str(screen().state.stats_filter["club_metric"]), "club.cash",
		"closing the page lost the hub filters")
	press_id("statstab:players")
	var player_id := ""
	for item in screen().buttons:
		if str(item["id"]).begins_with("player:"):
			player_id = str(item["id"])
			break
	assert_true(player_id != "", "the Stat Hub listed no player rows")
	press_id(player_id)
	await get_tree().process_frame
	assert_true(wiki.is_open(), "a player hub row did not open the player page")
	assert_eq(str(wiki.screen.current().get("page", "")), "player",
		"a player hub row opened another page")
	wiki.screen.close()
	await get_tree().process_frame
	assert_eq(screen().mode, "stats", "closing the player page left the Stat Hub")
	press_id("back")
	await get_tree().process_frame
	assert_eq(screen().mode, "table", "BACK at the hub root lost the stashed sheet")
	assert_true(screen().state.stats_return.is_empty(), "the stashed sheet was not cleared")
	press_id("back")

func test_a_new_season_clears_a_stale_stat_hub_return() -> void:
	new_season()
	screen().state.stats_return = {"mode": "table", "nav": []}
	new_season()
	assert_true(screen().state.stats_return.is_empty(),
		"a new season kept a stale Stat Hub return")

func _clean() -> void:
	TestScratch.clear(SAVE_DIR)
	TestScratch.clear(CACHE_DIR)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
