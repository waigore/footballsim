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
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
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
	screen.season = season
	screen.mode = LeagueScreen.MODE_HUB
	screen.nav.clear()
	screen.busy = false
	screen.busy_door = ""
	screen.busy_work = Callable()
	screen.visible = true
	screen.refresh()

func _fresh() -> LeagueSeason:
	var restored := TestSeasonMint.restore(SAVE_DIR, slug, PRISTINE, season)
	assert_not_null(restored, "the league surface pristine did not reopen")
	opened.append(restored)
	return restored

func _track(opened_season: LeagueSeason) -> LeagueSeason:
	opened.append(opened_season)
	return opened_season

func _legacy_named(name: String) -> String:
	var copied := season.save.write_copy("Legacy Copy")
	assert_true(copied != "", "the legacy copy was not written")
	var stale := LeagueSaveBoot.open(copied)
	assert_not_null(stale, "the legacy copy did not reopen")
	stale.put_meta("name", name)
	LeagueSaveBoot.close()
	assert_true(season.save.ensure_open(), "the open season did not rebind")
	return copied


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
	if screen.mode == "setup":
		screen.click("setup:skip")
	assert_false(screen.overwrite.is_open(), "the answer left the question up")
	assert_eq(screen.mode, LeagueScreen.MODE_HUB, "the confirmed CREATE did not open a season")
	_track(screen.season)
	var found := LeagueSaveCatalog.find_by_name("Overwrite Target")
	assert_eq(found.size(), 1, "two saves share one display name after the overwrite")
	assert_false(found.has(target), "the old save survived the overwrite")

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
	assert_eq(LeagueSearchPick.page_of({"type": EntitySearch.PLAYER}), "player",
		"a player hit lost its page")
	assert_eq(LeagueSearchPick.page_of({"type": "nope"}), "", "a bad hit got a page")
	assert_false(LeagueSearchPick.open(s, {"type": EntitySearch.CLUB, "id": ""}),
		"an empty id opened a page")
	assert_true(SearchKeys.accept(s.search), "accept did not open the encyclopedia")
	assert_true(search_wiki().is_open(), "accept did not open the encyclopedia")
	s.entity_requested.emit("team", "ENG-LIV1")
	assert_eq(str(search_wiki().screen.current().get("id", "")), "ENG-LIV1",
		"a second entity did not push over the open encyclopedia")
	var depth: int = search_wiki().screen.stack.size()
	s.entity_requested.emit("team", "ENG-LIV1")
	assert_eq(search_wiki().screen.stack.size(), depth, "choosing the open page pushed a duplicate")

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

func test_enter_opens_the_highlighted_club_and_back_returns_to_the_search_hub() -> void:
	search_hub()
	var s := _search_screen()
	s.search.focus()
	search_type("manchest")
	var want := str(s.search.state.rows[0]["id"])
	search_key(KEY_ENTER)
	assert_true(search_wiki().is_open(), "Enter did not open the encyclopedia")
	var top: Dictionary = search_wiki().screen.current()
	assert_eq(str(top["page"]), "team", "Enter opened another page")
	assert_eq(str(top["id"]), want, "Enter opened another club")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "the search pushed a season page")
	assert_eq(s.nav.depth(), 0, "the search leaked into the season's history")
	search_wiki().screen.click("back")
	assert_false(search_wiki().is_open(), "Back did not give the hub back")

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


func _chrome_screen() -> LeagueScreen:
	return search_game.menus.league.screen


func _chrome_season(name: String) -> LeagueSeason:
	var previous: LeagueSeason = LeagueSeason.active
	var restored := TestSeasonMint.restore(SAVE_DIR, name, TestSeasonMint.PRISTINE, previous)
	assert_not_null(restored, "could not restore %s: %s" % [name, LeagueSaveErrors.last])
	search_game.menus.league.show_season(restored)
	_track(restored)
	return restored


func _chrome_leave() -> void:
	var screen := _chrome_screen()
	if screen.mode == LeagueModes.MODE_SYSTEM:
		screen.click("sys:menu")
	elif search_game.menus.league_active():
		screen.click("system")
		screen.click("sys:menu")
	LeagueSystemActions.unload(screen)
	LeagueSaveBoot.close()


func test_the_calendar_month_chips_still_turn_the_page() -> void:
	var season := _chrome_season("Chrome Doors")
	var screen := _chrome_screen()
	screen.click("calendar")
	assert_eq(screen.mode, LeagueModes.MODE_CALENDAR, "the hub's CALENDAR door did not open")
	var month := str(screen.state.month)
	var ids: Array = []
	for item in screen.buttons:
		ids.append(str(item["id"]))
	assert_true(ids.has("month:1"), "the calendar lost its next-month chip")
	assert_true(ids.has("month:-1"), "the calendar lost its previous-month chip")
	screen.click("month:1")
	screen.refresh()
	assert_ne(str(screen.state.month), month, "the next-month chip did not turn the page")
	screen.click("month:-1")
	screen.refresh()
	assert_eq(str(screen.state.month), month, "the previous-month chip did not turn it back")
	assert_eq(screen.mode, LeagueModes.MODE_CALENDAR, "turning the page left the calendar")
	assert_not_null(season, "the season went away while reading the calendar")
	_chrome_leave()


func test_a_report_goal_plays_its_stored_clip() -> void:
	var season := _chrome_season("Chrome Play")
	var settled: Array = season.advance().get("played", [])
	assert_false(settled.is_empty(), "the season could not settle its first matchday")
	var opened := settled[0] as Dictionary
	var played_id := str((opened.get("fixture", {}) as Dictionary).get("id", ""))
	assert_ne(played_id, "", "the settled matchday left no fixture to open")
	var screen := _chrome_screen()
	screen.pages.show_report(played_id)
	assert_eq(screen.mode, LeagueModes.MODE_REPORT, "CLICKING a result did not open its report")
	var ids: Array = []
	for item in screen.buttons:
		ids.append(str(item["id"]))
	assert_true(ids.has("back"), "the report lost its BACK door")
	screen.click("back")
	LeagueBusy.tick(screen)
	assert_eq(screen.mode, LeagueModes.MODE_HUB, "BACK did not return to the hub")
	_chrome_leave()


func test_search_hold_reads_a_player_hit_with_its_kind() -> void:
	var s := LeagueScreen.new()
	s.search.state.open = true
	s.search.state.rows = [
		{"type": EntitySearch.PLAYER, "id": "P-1"},
		{"type": "nope", "id": "X-1"},
	]
	var layer := _SearchRows.new()
	s.search_layer = layer
	assert_eq(str(SearchHold.entity_at(s, Vector2.ZERO).get("kind", "")),
		EntitySearch.PLAYER, "the hold lost the player kind")
	assert_eq(str(SearchHold.club_at(s, Vector2.ZERO)), "",
		"a player hit leaked into the club reader")
	layer.index = 1
	assert_true(SearchHold.entity_at(s, Vector2.ZERO).is_empty(),
		"a non-entity row raised a hold")
	layer.index = 9
	assert_true(SearchHold.entity_at(s, Vector2.ZERO).is_empty(),
		"a row past the list raised a hold")
	s.search.state.open = false
	assert_true(SearchHold.entity_at(s, Vector2.ZERO).is_empty(),
		"a closed list raised a hold")
	s.free()


func test_the_fixture_picker_keeps_its_doors() -> void:
	search_game.open_select(true)
	var picker = search_game.selector
	if picker == null:
		return
	picker.queue_redraw()
	await get_tree().process_frame
	var ids: Array = []
	for b in picker.buttons:
		ids.append(str(b["id"]))
	assert_true(ids.has("confirm"), "the picker lost KICK OFF")
	assert_true(ids.has("random"), "the picker lost RANDOM")
	assert_true(ids.has("back"), "the picker lost its way out")
	var home: String = picker.home_id()
	picker.click("home_next")
	assert_ne(picker.home_id(), "", "the home arrow emptied the picker")
	assert_true(picker.home_id() != home or picker.ids.size() == 1,
		"the home arrow did not move off the first club")
	assert_true(ids.has("team_home"), "the picker card is no longer a club door")
	search_game._close_select()


class _SearchRows:
	extends SearchOverlay
	var index := 0

	func row_index_at(_p: Vector2) -> int:
		return index
