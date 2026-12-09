extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_league_search")
var CACHE_DIR := TestScratch.dir("cache_test_league_search")
var PREFS := TestScratch.file("test_league_search.cfg")
const SEED := 1099

var game = null


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	LeagueSave.dir = SAVE_DIR
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SAVE_DIR)
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	var built := LeagueSeason.create("_search_pristine", "generated", "fixture_days", SEED)
	assert_not_null(built, "the search pristine was not created")
	TestSeasonMint.snapshot(built, SAVE_DIR)
	built.close()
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
	LeagueSave.dir = LeagueSave.DEFAULT_DIR
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLRepository.shared().invalidate()
	EntitySearch.invalidate()
	_clean()


func _clean() -> void:
	for folder in [SAVE_DIR, CACHE_DIR]:
		TestScratch.clear(folder)
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))


func screen() -> LeagueScreen:
	return game.menus.league.screen


func hub() -> void:
	if wiki() != null and wiki().is_open():
		wiki().close()
	game.menus.close()
	var previous: LeagueSeason = LeagueSeason.active
	var slug := LeagueSaveCatalog.slugify("Search Hub")
	var season := TestSeasonMint.restore(SAVE_DIR, slug, TestSeasonMint.PRISTINE, previous)
	assert_not_null(season, "could not restore the hub: %s" % LeagueSave.last_error)
	game.menus.league.show_season(season)
	assert_eq(screen().mode, LeagueScreen.MODE_HUB, "the hub did not open")
	screen().search.prefs_path = PREFS
	screen().search.load_prefs()
	screen().refresh()


func type_text(text: String) -> void:
	for i in range(text.length()):
		var ev := InputEventKey.new()
		ev.keycode = text.unicode_at(i)
		ev.unicode = text.unicode_at(i)
		ev.pressed = true
		game._input(ev)
	LeagueBusy.run_to_end(screen())


func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	game._input(ev)
	LeagueBusy.run_to_end(screen())


func wiki():
	return game.wiki_host


func test_the_hub_paints_the_field_and_typing_lists_the_manchester_clubs() -> void:
	hub()
	var s := screen()
	assert_true(s.has_search(), "the hub has no search")
	assert_true(s.search.field_shown(), "a desktop hub did not open on the field")
	assert_false(s.search.field_rect() == Rect2(), "the field laid out no rect")
	s.search.focus()
	assert_true(s.search.list_open(), "focusing the field did not open its list")
	type_text("manchest")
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


func test_enter_opens_the_highlighted_club_and_back_returns_to_the_hub() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("manchest")
	var want := str(s.search.state.rows[0]["id"])
	key(KEY_ENTER)
	assert_true(wiki().is_open(), "Enter did not open the encyclopedia")
	var top: Dictionary = wiki().screen.current()
	assert_eq(str(top["page"]), WikiModel.TEAM, "Enter opened another page")
	assert_eq(str(top["id"]), want, "Enter opened another club")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "the search pushed a season page")
	assert_eq(s.nav.depth(), 0, "the search leaked into the season's history")
	wiki().screen.click("back")
	assert_false(wiki().is_open(), "Back did not give the hub back")


func test_the_auto_open_history_grows_by_exactly_one_page() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	key(KEY_ENTER)
	assert_true(wiki().is_open(), "Enter did not open the encyclopedia")
	assert_eq(wiki().screen.stack.size(), 1, "a choice pushed more than one page")
	var chosen: Dictionary = wiki().screen.current()
	s.search.focus()
	type_text("chelsea")
	if s.search.state.rows.is_empty():
		return
	key(KEY_ENTER)
	assert_eq(wiki().screen.stack.size(), 2, "a second choice did not push one page")
	assert_ne(str(wiki().screen.current().get("id", "")), str(chosen.get("id", "")),
		"the second choice did not land on its own page")


func test_choosing_the_page_already_on_top_pushes_nothing() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	key(KEY_ENTER)
	var top: Dictionary = wiki().screen.current()
	var depth: int = wiki().screen.stack.size()
	s.search.focus()
	type_text(str(top.get("name", "")))
	key(KEY_ENTER)
	assert_eq(wiki().screen.stack.size(), depth, "choosing the top page pushed a duplicate")


func test_the_prefix_picks_a_type_and_the_chips_do_the_same() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("player:arn")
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
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	assert_true(s.search.list_open(), "the list did not open")
	key(KEY_ESCAPE)
	assert_false(s.search.list_open(), "Esc did not close the list")
	assert_eq(str(s.search.state.query), "ars", "closing the list threw the query away")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "closing the list walked the season back")
	key(KEY_ESCAPE)
	assert_false(s.search.focused, "Esc did not blur the field")
	assert_eq(str(s.search.state.query), "", "blurring kept the query")
	assert_eq(str(s.mode), LeagueScreen.MODE_HUB, "the second Esc walked the season back")


func test_arrow_cycling_wraps_and_enter_without_rows_does_nothing() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("zzzzzzzz")
	assert_eq(s.search.state.rows.size(), 0, "a miss listed a row")
	key(KEY_ENTER)
	assert_false(wiki().is_open(), "Enter on no rows opened a page")
	for i in range(8):
		key(KEY_BACKSPACE)
	assert_eq(str(s.search.state.query), "", "Backspace did not empty the field")
	type_text("a")
	var rows: int = s.search.state.rows.size()
	assert_gt(rows, 1, "the query listed fewer than two rows")
	key(KEY_UP)
	assert_eq(s.search.state.highlight, rows - 1, "the first Up did not wrap to the last row")
	key(KEY_DOWN)
	assert_eq(s.search.state.highlight, 0, "Down did not wrap to the first row")


func test_enter_never_answers_the_hubs_continue() -> void:
	hub()
	var s := screen()
	var played := int(LeagueSeason.active.record.fixtures.played())
	s.search.focus()
	type_text("zzzzzzzz")
	key(KEY_ENTER)
	LeagueBusy.run_to_end(s)
	assert_eq(int(LeagueSeason.active.record.fixtures.played()), played,
		"Enter on an empty list advanced the clock")


func test_digits_and_w_s_type_instead_of_playing_or_scrolling() -> void:
	hub()
	var s := screen()
	var scroll: float = s.body.scroll
	s.search.focus()
	type_text("w1")
	assert_eq(str(s.search.state.query), "w1", "W or a digit did not type")
	assert_almost_eq(s.body.scroll, scroll, 0.5, "W scrolled the body under the field")


func test_a_slash_and_cmd_k_take_the_field() -> void:
	hub()
	var s := screen()
	var slash := InputEventKey.new()
	slash.keycode = KEY_SLASH
	slash.pressed = true
	game._input(slash)
	assert_true(s.search.focused, "a slash did not focus the search")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	assert_false(s.search.focused, "Esc did not let the field go")
	var combo := InputEventKey.new()
	combo.keycode = KEY_K
	combo.meta_pressed = true
	combo.pressed = true
	game._input(combo)
	assert_true(s.search.focused, "Cmd-K did not focus the search")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)


func test_the_search_hint_names_the_modifier_this_host_can_press() -> void:
	assert_eq(SearchOverlay.hint_text(true), "Search the world",
		"a touch hint named a keyboard key")
	var want := "Search the world   /   " + DisplayCaps.primary_shortcut("K")
	assert_eq(SearchOverlay.hint_text(false), want,
		"the desktop hint did not name the host shortcut")
	if OS.get_name() != "macOS":
		assert_false(SearchOverlay.hint_text(false).contains("⌘"),
			"a non-Mac host was told to press Command")
	hub()
	var s := screen()
	assert_true(s.search.field_shown(), "the desktop hub hid its field")
	assert_eq(s.search.overlay._field.hint.text, want, "the painted field hint named another key")


func test_the_search_caret_tracks_the_painted_query_width() -> void:
	hub()
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var lifted: int = ChromeDensity.read_size(12)
	assert_gt(lifted, 12, "the retina fixture never lifted the query")
	var s := screen()
	s.search.focus()
	type_text("manchester")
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
	hub()
	var s := screen()
	s.search.focus()
	type_text("man")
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
	hub()
	if FileAccess.file_exists(PREFS):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(PREFS))
	var s := screen()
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
	hub()
	var s := screen()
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
	hub()
	var s := screen()
	s.search.collapse()
	assert_false(Prefs.load_search(false, PREFS), "the collapse preference was not stored")
	s.search.expand()
	assert_true(Prefs.load_search(false, PREFS), "the expand preference was not stored")


func test_the_field_clears_every_header_door_on_every_sheet() -> void:
	hub()
	var s := screen()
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
	hub()
	var s := screen()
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
	hub()
	var s := screen()
	s.search.load_prefs()
	s.search.focus()
	type_text("a")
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
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	var before: float = s.body.scroll
	s.scroll_by(400.0)
	assert_almost_eq(s.body.scroll, before, 0.5, "the body scrolled under an open list")
	s.click("search:outside")
	s.scroll_by(400.0)
	assert_true(s.body.scroll > before or s.body.max_scroll() == 0.0,
		"the body never scrolled once the list closed")


func test_a_dialog_takes_the_press_before_the_field() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	assert_true(s.search.list_open(), "the list did not open")
	var outside := Vector2(s.design_vp().x - 40.0, s.design_vp().y - 40.0)
	assert_eq(s.button_at(outside), "search:outside", "a press outside the list fell through")
	s.click("search:outside")
	assert_false(s.search.list_open(), "a press outside did not close the list")
	assert_eq(str(s.search.state.query), "ars", "a press outside threw the query away")


func test_wiki_search_opens_another_page_from_the_encyclopedia() -> void:
	hub()
	var s := screen()
	s.search.focus()
	type_text("ars")
	key(KEY_ENTER)
	assert_true(wiki().is_open(), "Enter did not open the encyclopedia")
	var ws = wiki().screen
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
	hub()
	var s := screen()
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
	assert_true(wiki().is_open(), "Enter via SearchKeys.key did not open the encyclopedia")
	var ws = wiki().screen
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
	hub()
	var s := screen()
	assert_eq(SearchHold.club_at(null, Vector2.ZERO), "", "a null screen held a club")
	assert_eq(SearchHold.club_at(s, Vector2.ZERO), "", "a closed list held a club")
	s.search.focus()
	type_text("manchest")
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
	assert_true(wiki().is_open(), "accept did not open the encyclopedia")
	s.entity_requested.emit(WikiModel.TEAM, "ENG-LIV1")
	assert_eq(str(wiki().screen.current().get("id", "")), "ENG-LIV1",
		"a second entity did not push over the open encyclopedia")
	var depth: int = wiki().screen.stack.size()
	s.entity_requested.emit(WikiModel.TEAM, "ENG-LIV1")
	assert_eq(wiki().screen.stack.size(), depth, "choosing the open page pushed a duplicate")


func test_a_corrupt_search_pref_falls_back() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("ui", "search_open", "maybe")
	cfg.save(PREFS)
	assert_true(Prefs.load_search(false, PREFS), "a corrupt desktop pref did not fall back")
	assert_false(Prefs.load_search(true, PREFS), "a corrupt phone pref did not fall back")
