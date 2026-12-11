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

const PREFS := "user://test_league_search.cfg"

var search_game = null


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

func _note_club(id: String) -> void:
	asked.append("club:" + id)

func _note_match(_home: String, _away: String, fixture_id: String) -> void:
	asked.append(fixture_id)

func _legacy_named(name: String) -> String:
	var copied := season.save.write_copy("Legacy Copy")
	assert_true(copied != "", "the legacy copy was not written")
	var stale := LeagueSave.open(copied)
	assert_not_null(stale, "the legacy copy did not reopen")
	stale.put_meta("name", name)
	LeagueSave.close()
	assert_true(season.save.ensure_open(), "the open season did not rebind")
	return copied


func _fixture_against_neither(club_id: String, followed: String) -> Dictionary:
	for fx in _open_fixtures(club_id):
		var other := str(fx["away_club_id"]) if str(fx["home_club_id"]) == club_id else str(fx["home_club_id"])
		if other != followed:
			return fx
	return {}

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
	game = TestShellHost.new()
	add_child(game)
	game.menus.open_menu()

func _dir(path: String) -> void:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))

func _surface() -> LeagueScreen:
	_mind()
	return game.menus.league.screen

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

func test_digits_and_w_s_type_instead_of_playing_or_scrolling() -> void:
	search_hub()
	var s := _search_screen()
	var scroll: float = s.body.scroll
	s.search.focus()
	search_type("w1")
	assert_eq(str(s.search.state.query), "w1", "W or a digit did not type")
	assert_almost_eq(s.body.scroll, scroll, 0.5, "W scrolled the body under the field")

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

func test_continue_settles_a_day_and_opens_the_roundup() -> void:
	_hub()
	screen.click("continue")
	await _settle()
	assert_eq(screen.mode, LeagueScreen.MODE_REPORT, "the settled day did not show its roundup")
	assert_false((screen.state.roundup as Array).is_empty(), "the roundup is empty")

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

func test_the_shortlist_survives_a_reopen() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var slug := season.save.slug
	season.close()
	season = LeagueSeason.open(slug)
	assert_not_null(season, "the save did not reopen")
	assert_true(season.record.interest.interests().has(club_id), "the reopened save lost the shortlist")
	assert_eq(_watched(club_id), 38, "the reopened save left the followed club's games on Auto")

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

func test_the_wizard_and_the_report_take_their_own_keys() -> void:
	screen.mode = LeagueScreen.MODE_WIZARD
	screen.state.wizard = {"name": "", "calendar_mode": "generated", "error": ""}
	assert_true(screen.key(KEY_A), "the wizard did not take a letter")
	assert_eq(str(screen.state.wizard["name"]), "A", "the typed letter did not reach the name")
	screen.mode = LeagueScreen.MODE_REPORT
	screen.state.report = {"fixture": {"id": "gw01-HOM-AWY"}, "events": [], "highlights": []}
	assert_false(screen.key(KEY_5), "a goal key with no clip was taken")
	assert_false(screen.has_clip(0), "an empty report claims a clip")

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

func test_a_new_season_follows_nobody() -> void:
	assert_true(season.record.interest.interests().is_empty(), "a new season already follows a club")
	assert_eq((season.state()["interests"] as Array).size(), 0, "the view lists a followed club")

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


func test_a_club_the_save_does_not_know_is_refused() -> void:
	assert_false(season.set_interest("NOPE", true), "an unknown club was marked")
	assert_true(season.record.interest.interests().is_empty(), "an unknown club reached the shortlist")

func test_a_followed_club_s_game_cannot_be_switched_to_auto() -> void:
	var club_id := str(season.record.standings.table()[0]["club_id"])
	season.set_interest(club_id, true)
	var open := _open_fixtures(club_id)
	var fixture_id := str(open[0]["id"])
	assert_false(season.set_watch(fixture_id, false), "a followed fixture was switched to Auto")
	assert_eq(int(season.record.fixtures.one(fixture_id)["watched"]), 1, "the refusal still wrote the flag")
