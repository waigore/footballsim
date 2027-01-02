extends GdToolsTest


const WIKI_SCRIPT := preload("res://scripts/ui/wiki_screen.gd")

const REF := Vector2(1600, 900)
const DESKTOP := Vector2(1600, 900)
const PHONE := Vector2(913, 411)
const LEAGUE := "league"
const TEAM := "team"
const TALL := Vector2(2560, 1440)
const VIEWPORTS := [DESKTOP, PHONE, TALL]
const CHROME_SCRIPTS := [
	"res://scripts/ui/report_board.gd",
	"res://scripts/ui/report_rows.gd",
	"res://scripts/ui/report_header.gd",
	"res://scripts/ui/report_chrome.gd",
	"res://scripts/ui/table_board.gd",
	"res://scripts/ui/system_board.gd",
	"res://scripts/ui/sheet_row.gd",
	"res://scripts/ui/league_busy.gd",
	"res://scripts/ui/pinned_strip.gd",
]


var game = null
var season: LeagueSeasonClock = null

func before_all() -> void:
	PLDatabase.cache_dir = TestScratch.dir("cache_test_ui_state")
	TestScratch.save_dir = TestScratch.dir("saves_test_ui_state")
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	game = Node2D.new()
	game.set_script(load("res://scripts/main.gd"))
	add_child(game)
	await get_tree().process_frame
	season = TestWorldCache.open("UI State Evidence", "generated", "fixture_days", 2026)

func after_all() -> void:
	if is_instance_valid(game):
		game.queue_free()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func test_the_bus_forwards_a_season_change() -> void:
	var bus := UiBus.make()
	var seen: Array = []
	bus.data_changed.connect(func(scope: String) -> void: seen.append(scope))
	bus.bind_season(season)
	season.state_changed.emit()
	assert_in("season", seen, "a season change did not reach the bus")
	assert_eq(bus.season, season, "the bus did not keep the season it bound")


func test_an_unbound_season_cannot_reach_the_bus() -> void:
	var bus := UiBus.make()
	var seen: Array = []
	bus.data_changed.connect(func(scope: String) -> void: seen.append(scope))
	bus.bind_season(season)
	bus.unbind_season()
	seen.clear()
	season.state_changed.emit()
	assert_true(seen.is_empty(), "an unbound season still reached the bus")
	assert_null(bus.season, "the bus kept a season it released")


func test_a_recorded_match_wakes_the_session() -> void:
	var bus := UiBus.make()
	var data: Array = []
	var sessions: Array = []
	bus.data_changed.connect(func(scope: String) -> void: data.append(scope))
	bus.session_changed.connect(func() -> void: sessions.append(1))
	bus.bind_season(season)
	sessions.clear()
	season.match_recorded.emit({})
	assert_in("match", data, "a recorded match did not reach the bus")
	assert_eq(sessions.size(), 1, "the session signal did not fire once")


func test_a_screen_change_is_announced_once() -> void:
	var bus := UiBus.make()
	var screen := LeagueScreen.new()
	screen.bus = bus
	var names: Array = []
	bus.screen_changed.connect(func(name: String) -> void: names.append(name))
	screen.mode = LeagueScreen.MODE_HUB
	screen.mode = LeagueScreen.MODE_HUB
	assert_eq(names, ["league"], "a repeated screen change was announced twice")
	screen.mode = ""
	assert_eq(names, ["league", ""], "leaving the screen was not announced")
	screen.queue_free()


func test_the_league_hub_state_lives_off_the_screen() -> void:
	var screen := LeagueScreen.new()
	add_child(screen)
	screen.mode = LeagueScreen.MODE_TABLE
	assert_eq(screen.state.mode, LeagueScreen.MODE_TABLE, "the mode stayed on the screen")
	screen.state.stats_filter["team"] = "MUN"
	assert_eq(screen.state.stats_filter["team"], "MUN", "a filter edit missed the state bag")
	screen.state.wizard["name"] = "Held"
	assert_eq(screen.state.wizard["name"], "Held", "a wizard edit missed the state bag")
	assert_eq(screen.state.day, "", "the day bag did not start empty")
	screen.queue_free()


func test_the_state_bag_announces_its_own_changes() -> void:
	var state := LeagueUiState.new()
	var scopes: Array = []
	state.changed.connect(func(scope: String) -> void: scopes.append(scope))
	state.set_mode(LeagueScreen.MODE_CALENDAR)
	state.set_mode(LeagueScreen.MODE_CALENDAR)
	state.set_filter("stats", "stat", "assists")
	assert_eq(scopes, ["mode", "stats"], "the state bag announced the wrong scopes")


func test_an_open_hub_follows_the_season() -> void:
	game.menus.league.show_season(season)
	var body: LeagueBody = game.menus.league.screen.body
	var before: Array = body.content
	season.state_changed.emit()
	assert_false(is_same(before, body.content),
		"the open hub did not rebuild when the season moved")
	assert_eq(game.menus.league.bus.season, season, "the hub is not bound to its season")


func test_the_hub_binds_and_releases_its_season() -> void:
	game.menus.league.show_season(season)
	assert_eq(game.menus.league.bus.season, season, "the hub opened without binding the season")
	game.menus.league.detach_season()
	assert_null(game.menus.league.bus.season, "the hub kept a season it detached")


func test_every_hub_field_lives_on_the_state_bag() -> void:
	var screen := LeagueScreen.new()
	var fields := {
		"wizard": {"name": "Held"},
		"saves": [{"slug": "one"}],
		"report": {"fixture": {"id": "a"}},
		"roundup": [{"fixture": {"id": "b"}}],
		"report_filter": {"league": "PL"},
		"month": "2026-08",
		"day": "2026-08-15",
		"day_fixtures": [{"id": "c"}],
		"days_cache": {"2026-08-15": [{"id": "d"}]},
		"europe": {"comp": "UCL"},
		"europe_draw": {"round": "r1"},
		"calendar_filter": "PL",
		"cups_round": "r2",
		"cup_focus": "FA",
		"draw_state": {"shown": 2},
		"interest_query": "ars",
		"stats_filter": {"stat": "assists"},
		"report_back": "hub",
		"sys": {"status": "ok"},
		"load_from": "menu",
	}
	for name in fields.keys():
		screen.state.set(name, fields[name])
		assert_eq(screen.state.get(name), fields[name], "the %s bag field lost its value" % name)
	assert_eq(screen.state.month, "2026-08", "the bag did not take the month")
	screen.queue_free()


func test_the_state_bag_defaults_the_stats_filters_from_the_tab_defaults() -> void:
	var first := LeagueUiState.new()
	var second := LeagueUiState.new()
	assert_eq(str(first.stats_filter["tab"]), "overview", "stats did not start on overview")
	assert_eq(str((first.stats_filter["overview"] as Dictionary)["scope"]), StatMetrics.LEAGUE,
		"the overview default did not come from the tab default")
	assert_eq(str((first.stats_filter["clubs"] as Dictionary)["category"]), "",
		"the clubs tab started on a forced category")
	assert_eq(str((first.stats_filter["players"] as Dictionary)["category"]), "",
		"the players tab started on a forced category")
	assert_eq(str((first.stats_filter["clubs"] as Dictionary)["scope"]), StatMetrics.LEAGUE,
		"the clubs default scope did not come from the tab default")
	assert_eq(str((first.stats_filter["explorer"] as Dictionary)["explore_kind"]), "clubs",
		"the explorer default did not come from the tab default")
	assert_eq(str(first.stats_filter["club_family"]), "coefficients",
		"the top-level club family default did not mirror the explorer tab")
	first.stats_filter["clubs"]["category"] = "streaks"
	assert_eq(str((second.stats_filter["clubs"] as Dictionary)["category"]), "",
		"two state bags shared one stats filter dictionary")


func test_the_state_bag_opens_a_wizard_and_sets_both_filters() -> void:
	var state := LeagueUiState.new()
	var scopes: Array = []
	state.changed.connect(func(scope: String) -> void: scopes.append(scope))
	state.open_wizard(true)
	assert_eq(state.mode, "wizard", "the wizard did not open")
	assert_true(bool(state.wizard["uefa"]), "the wizard forgot the available Europe pot")
	assert_false(bool(state.wizard["conmebol"]), "a Europe-only default turned CONMEBOL on")
	state.set_filter("report", "interest", true)
	assert_true(bool(state.report_filter["interest"]), "the report filter did not take")
	state.set_filter("elsewhere", "interest", true)
	assert_eq(scopes, ["wizard", "report"], "a stray scope announced a change")


func test_a_session_change_binds_the_season_once() -> void:
	var screen := LeagueScreen.new()
	screen.bus = UiBus.make()
	screen.season = season
	screen.on_session_changed()
	assert_eq(screen.bus.season, season, "the session change did not bind the season")
	screen.on_session_changed()
	assert_eq(screen.bus.season, season, "a second session change rebound the season")
	screen.bus.unbind_season()
	assert_null(screen.bus.season, "the bus kept the season")
	screen.queue_free()


func test_the_bus_announces_a_selection() -> void:
	var bus := UiBus.make()
	var seen: Array = []
	bus.selection_changed.connect(func(kind: String, id: String) -> void: seen.append([kind, id]))
	bus.announce_selection("club", "ENG-MUN1")
	bus.announce("ledger")
	assert_eq(seen, [["club", "ENG-MUN1"]], "the selection did not reach the bus")


func test_the_shell_screen_lives_off_the_node_and_announces_once() -> void:
	var shell := AppShell.new()
	var bus := UiBus.make()
	shell.bus = bus
	add_child(shell)
	var names: Array = []
	bus.screen_changed.connect(func(name: String) -> void: names.append(name))
	shell.screen = AppShell.SCREEN_MENU
	shell.screen = AppShell.SCREEN_MENU
	assert_eq(names, ["menu"], "a repeated shell screen was announced twice")
	assert_eq(shell.state.screen, AppShell.SCREEN_MENU, "the shell screen stayed on the node")
	shell.screen = AppShell.SCREEN_SETTINGS
	assert_eq(names, ["menu", "settings"], "a settings change missed the bus")
	shell.queue_free()


func test_the_shell_state_bag_announces_its_own_changes() -> void:
	var state := ShellUiState.new()
	var scopes: Array = []
	state.changed.connect(func(scope: String) -> void: scopes.append(scope))
	state.open("menu")
	state.open("menu")
	state.set_has_match(true)
	state.set_hud(false)
	state.set_mode(Prefs.next_mode(Prefs.DEFAULT_MODE))
	assert_eq(scopes, ["screen", "session", "hud", "mode"], "the shell bag announced the wrong scopes")


func test_the_shell_forwarders_read_and_write_the_bag() -> void:
	var shell := AppShell.new()
	add_child(shell)
	shell.has_match = true
	shell.hud_visible = false
	shell.prefs_path = "user://held.cfg"
	assert_eq(shell.state.has_match, true, "has_match missed the bag")
	assert_eq(shell.state.hud_visible, false, "hud_visible missed the bag")
	assert_eq(shell.state.prefs_path, "user://held.cfg", "prefs_path missed the bag")
	shell.queue_free()


func test_the_encyclopedia_state_lives_off_the_screen() -> void:
	var screen := Control.new()
	screen.set_script(WIKI_SCRIPT)
	add_child(screen)
	var scopes: Array = []
	screen.state.changed.connect(func(scope: String) -> void: scopes.append(scope))
	screen.open(LEAGUE, "")
	assert_true(screen.state.is_open(), "the encyclopedia did not open through its bag")
	assert_eq(screen.stack.size(), screen.state.stack().size(), "the stack forked from the bag")
	screen.push(TEAM, "ENG-MUN1")
	assert_eq(screen.state.stack().size(), 2, "a pushed page missed the bag")
	screen.close()
	assert_false(screen.state.is_open(), "the bag stayed open after a close")
	assert_eq(scopes, ["page", "page", "page"], "the bag announced the wrong page scopes")
	screen.queue_free()


func test_an_open_encyclopedia_follows_the_season() -> void:
	var screen := Control.new()
	screen.set_script(WIKI_SCRIPT)
	add_child(screen)
	screen.open(LEAGUE, "")
	var before: Dictionary = screen.page_data
	screen.state.changed.emit("season")
	assert_false(is_same(before, screen.page_data),
		"the open encyclopedia did not rebuild when the season moved")
	screen.queue_free()


func test_the_match_overlay_keeps_its_own_scale() -> void:

	assert_almost_eq(game.hud.ui_scale, game.hud_scale, 0.001,
		"the match HUD took the chrome scale")
	assert_almost_eq(game.hud_layer.transform.get_scale().y, game.hud_scale, 0.01,
		"the match HUD layer was rescaled by the chrome path")
	if not game.touch:
		assert_lt(game.hud_scale, game.chrome_scale,
			"a desktop window should keep the HUD flat and the chrome readable")

func test_the_league_and_encyclopedia_layers_read_at_the_chrome_scale() -> void:
	game.menus.league.open_wizard()
	var league = game.menus.league
	assert_almost_eq(league.screen.ui_scale, game.chrome_scale, 0.001,
		"the league sheet did not take the chrome scale")
	assert_almost_eq(league.layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the league layer is not scaled by the chrome scale")
	game.menus.league.close()
	game.wiki_host.open_page(LEAGUE, "")
	assert_almost_eq(game.wiki_host.screen.ui_scale, game.chrome_scale, 0.001,
		"the encyclopedia did not take the chrome scale")
	assert_almost_eq(game.wiki_host.layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the encyclopedia layer is not scaled by the chrome scale")
	game.wiki_host.close()

func test_the_fixture_sheet_reads_at_the_chrome_scale() -> void:
	game.open_select(true)
	assert_almost_eq(game.selector.ui_scale, game.chrome_scale, 0.001,
		"the fixture picker did not take the chrome scale")
	assert_almost_eq(game.sel_layer.transform.get_scale().y, game.chrome_scale, 0.01,
		"the fixture picker layer is not scaled by the chrome scale")
	game._close_select()

func test_a_sub_floor_caption_is_painted_at_the_floor() -> void:
	for size in [1, 6, 7, 8, 9]:
		assert_eq(ChromeDensity.read_size(size), ChromeDensity.MIN_READ,
			"a %d-unit caption would still paint at %d units" % [size, size])
	for size in [10, 11, 13, 22, 54]:
		assert_eq(ChromeDensity.read_size(size), size, "a %d-unit caption was shrunk" % size)

func test_every_paint_primitive_lifts_a_sub_floor_caption() -> void:


	var bold: Font = UiChrome.fonts()["bold"]
	assert_almost_eq(UiChrome.text_width(bold, "10/10", 7), UiChrome.text_width(bold, "10/10", 10),
		0.01, "UiChrome measured a lifted caption at its hairline size")
	assert_gt(UiChrome.text_width(bold, "10/10", 13), UiChrome.text_width(bold, "10/10", 10),
		"a comfortable caption was shrunk to the floor")

func test_the_wordmark_measures_at_the_size_it_paints() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	var stock: Dictionary = HudPrimitives.wordmark_span(13, bold)
	assert_eq(int(stock["px"]), 13, "a stock desktop lifted the fixture card's wordmark")
	assert_almost_eq(float(stock["total"]), UiChrome.wordmark_width(13, bold), 0.01,
		"the wordmark's measure and paint disagree at the design size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 2.0)
	var lifted: Dictionary = HudPrimitives.wordmark_span(13, bold)
	var px: int = ChromeDensity.read_size(13)
	assert_gt(px, 13, "a retina desktop still paints the wordmark at its design size")
	assert_eq(int(lifted["px"]), px, "the wordmark measured at a size it does not paint")
	assert_almost_eq(float(lifted["head"]),
		bold.get_string_size(UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x, 0.01,
		"the head was measured at the design size but painted at the lifted one")
	assert_almost_eq(float(lifted["total"]), UiChrome.wordmark_width(13, bold), 0.01,
		"UiChrome measured the lifted wordmark at a different size than the paint")
	var old_head: float = bold.get_string_size(UiChrome.PRODUCT, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
	assert_lt(old_head + 13.0 * 0.22, float(lifted["head"]),
		"the raw-size measure never put SIM over FOOTBALL at this density")
	assert_gte(float(lifted["gap"]), 1.0, "the lifted wordmark has no gap between its words")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_almost_eq(UiChrome.wordmark_width(13, bold), float(stock["total"]), 0.01,
		"the stock measure did not come back")


func test_a_date_strip_still_covers_the_lifted_caption() -> void:
	var bold: Font = UiChrome.fonts()["bold"]
	var strip := DateHints.strip(bold, "SAT", Vector2(10.0, 40.0), 9)
	assert_gte(strip.size.y, float(ChromeDensity.MIN_READ),
		"a hover strip is shorter than the caption it explains")
	assert_almost_eq(strip.size.x, DateHints.width(bold, "SAT", 10), 0.01,
		"a hover strip is narrower than the caption it explains")


func test_a_menu_door_is_tappable_in_window_space() -> void:

	game.menus.open_menu()
	var shell = game.menus.shell
	var door: Rect2 = shell.menu.rect_for("settings")
	assert_gt(door.size.x, 0.0, "the settings door is missing")
	var at: Vector2 = door.get_center() * shell.ui_scale
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = at
	game._input(down)
	assert_eq(shell.screen, AppShell.SCREEN_SETTINGS, "a window-space click missed the settings door")


func _bold() -> Font:
	return UiTheme.bold()


func _fixture() -> Dictionary:
	return {
		"id": "gw01-ARS-CFC", "matchday": 1, "kickoff": "2026-08-15",
		"kickoff_time": "15:00", "home_club_id": "ARS", "away_club_id": "CFC",
		"home_name": "Arsenal", "away_name": "Chelsea", "home_goals": 2,
		"away_goals": 0, "status": "played",
		"events": [
			{"minute": 12, "kind": "goal", "club_id": "ARS", "player_name": "A. Striker"},
			{"minute": 30, "kind": "yellow", "club_id": "CFC", "player_name": "C. Pivot"},
		],
	}


func _report_view(clip: bool) -> Dictionary:
	var fx := _fixture()
	var view := {"fixture": fx, "events": fx["events"], "roundup": [],
		"interests": [], "day": "2026-08-15", "touch": false}
	if clip:
		view["highlights"] = [{"goal_index": 0,
			"commentary": "A. Striker finishes a move he started on the halfway line"}]
	return view


func _style(text: String, font: Font, size: Variant) -> float:
	return ChromeRhythm.width(font, text, size)


func test_the_numeric_floors_are_the_ones_the_rule_names() -> void:
	assert_gte(ChromeRhythm.CLEAR, 8.0, "the clear floor fell under 8 units")
	assert_gte(ChromeRhythm.INSET_X, 8.0, "the control's left inset fell under 8 units")
	assert_gte(ChromeRhythm.INSET_Y, 4.0, "the control's top inset fell under 4 units")
	assert_gte(ChromeRhythm.ROW_PAD, 4.0, "a row may be shorter than its label plus 4 units")


func test_the_report_header_bands_never_collide() -> void:
	var bold := _bold()
	for vp in VIEWPORTS:
		var head := ReportChrome.head_y()
		var date := ReportChrome.date_y()
		var caption := ReportChrome.caption_y()
		var events := ReportChrome.events_top()
		var air := ChromeRhythm.CLEAR
		assert_gte(ChromeRhythm.top(bold, ReportChrome.DATE_SIZE, date)
			- ChromeRhythm.bottom(bold, ReportChrome.HEAD_SIZE, head), air,
			"the match date sits on the scoreline's glyph box at %s" % vp)
		assert_gte(ChromeRhythm.top(bold, ReportChrome.CAPTION_SIZE, caption)
			- ChromeRhythm.bottom(bold, ReportChrome.DATE_SIZE, date), air,
			"the club captions sit on the match date at %s" % vp)
		assert_gte(events - ChromeRhythm.bottom(bold, ReportChrome.CAPTION_SIZE, caption), air,
			"the event column starts on the club caption at %s" % vp)
		assert_gte(ChromeRhythm.top(bold, ReportChrome.CAPTION_SIZE, caption),
			ChromeRhythm.bottom(bold, ReportChrome.HEAD_SIZE, head) + air,
			"the caption band still collides at %s" % vp)


func _columns(items: Array) -> Dictionary:
	var out := {"home": [], "away": []}
	for item in items:
		if str(item.get("kind", "")) != "event":
			continue
		(out[str(item.get("side", ""))] as Array).append(item["rect"])
	return out


func test_the_report_event_pitch_leaves_the_label_its_own_air() -> void:
	var sheet := LeagueReportSheet.new()
	var bold := _bold()
	for vp in VIEWPORTS:
		var cols := _columns(sheet.layout(vp, _report_view(false)))
		assert_eq((cols["home"] as Array).size(), 1, "the home column lost its row at %s" % vp)
		assert_eq((cols["away"] as Array).size(), 1, "the away column lost its row at %s" % vp)
		var label_box := ChromeRhythm.box_h(bold, ReportChrome.RESULT_SIZE)
		var pitch: float = LeagueReportSheet.row_h()
		assert_gte(pitch, label_box + ChromeRhythm.ROW_PAD,
			"the event pitch is shorter than its label plus air at %s" % vp)
		assert_gte(LeagueReportSheet.clip_h(), pitch,
			"a clip row is shorter than a plain row at %s" % vp)
		var home: Rect2 = (cols["home"] as Array)[0]
		var away: Rect2 = (cols["away"] as Array)[0]
		assert_almost_eq(home.position.y, away.position.y, 0.01,
			"the two columns' first rows do not share a line at %s" % vp)


func test_a_tall_column_keeps_its_rows_apart() -> void:
	var sheet := LeagueReportSheet.new()
	var bold := _bold()
	var fx := _fixture()
	fx["events"] = [
		{"minute": 6, "kind": "goal", "club_id": "ARS", "player_name": "A. Striker"},
		{"minute": 18, "kind": "yellow", "club_id": "ARS", "player_name": "B. Anchor"},
		{"minute": 52, "kind": "injury", "club_id": "ARS", "player_name": "D. Back"},
	]
	var view := {"fixture": fx, "events": fx["events"], "roundup": [], "interests": [],
		"day": "2026-08-15", "touch": false}
	for vp in VIEWPORTS:
		var rows: Array = _columns(sheet.layout(vp, view))["home"]
		assert_eq(rows.size(), 3, "a stacked column lost a row at %s" % vp)
		var label_box := ChromeRhythm.box_h(bold, ReportChrome.RESULT_SIZE)
		for i in range(1, rows.size()):
			var gap: float = (rows[i] as Rect2).position.y - (rows[i - 1] as Rect2).end.y
			assert_gte(gap, 0.0, "event rows %d and %d overlap at %s" % [i - 1, i, vp])
			var ink: float = (rows[i] as Rect2).position.y - (rows[i - 1] as Rect2).position.y
			assert_gte(ink, label_box + ChromeRhythm.ROW_PAD,
				"the event row pitch is crushed at %s: %.1f (need %.1f)" % [
					vp, ink, label_box + ChromeRhythm.ROW_PAD])


func test_the_play_door_holds_its_label_inside_its_plate() -> void:
	var sheet := LeagueReportSheet.new()
	var bold := _bold()
	for vp in VIEWPORTS:
		var items: Array = sheet.layout(vp, _report_view(true))
		var doors: Array = []
		var rows: Array = []
		for item in items:
			if str(item.get("kind", "")) == "play":
				doors.append(item["rect"])
			if str(item.get("kind", "")) == "event":
				rows.append(item["rect"])
		assert_eq(doors.size(), 1, "the report lost its play door at %s" % vp)
		assert_eq((_columns(items)["home"] as Array).size(), 1,
			"the report lost its clip row at %s" % vp)
		var plate: Rect2 = doors[0]
		var line: Rect2 = rows[0]
		assert_true(line.encloses(plate), "the play door left its row at %s" % vp)
		assert_gte(line.size.y, ChromeRhythm.box_h(bold, ReportChrome.RESULT_SIZE)
			+ ChromeRhythm.ROW_PAD, "the clip row crushed its own label at %s" % vp)
		for loading in [false, true]:
			var label: String = ReportChrome.play_label(loading)
			assert_true(ChromeRhythm.inscribed(label, bold, ReportChrome.PLAY_SIZE, plate),
				"the play door's %s label overflows its plate at %s: %.1f in %.1f" % [
					label, vp, _style(label, bold, ReportChrome.PLAY_SIZE),
					ChromeRhythm.room(plate).x])
		assert_true(ChromeRhythm.legible(bold, ReportChrome.play_label(false)),
			"the play door paints a glyph the chrome font does not carry")


func test_the_play_door_is_measured_around_its_label_not_a_fixed_width() -> void:
	var bold := _bold()
	var label: String = ReportChrome.play_label(false)
	var plate: Rect2 = ReportChrome.play_rect(Rect2(24.0, 100.0, 700.0, 20.0))
	assert_almost_eq(plate.size.x,
		maxf(maxf(_style(label, bold, ReportChrome.PLAY_SIZE),
			_style(ReportChrome.play_label(true), bold, ReportChrome.PLAY_SIZE))
			+ ChromeRhythm.INSET_X * 2.0, ReportChrome.PLAY_FLOOR_W), 0.01,
		"the play door's width is not its widest label plus the control inset")
	assert_gte(plate.size.y, ChromeRhythm.box_h(bold, ReportChrome.PLAY_SIZE) + ChromeRhythm.ROW_PAD,
		"the play door's height is under its label plus air")


func test_a_roundup_keeps_transfer_news_off_the_sheet() -> void:
	var sheet := LeagueReportSheet.new()
	var view := {"roundup": [{"fixture": _fixture(), "events": [], "score": [2, 0],
		"played": true}], "interests": [], "day": "2026-08-15", "touch": false}
	for vp in VIEWPORTS:
		var items: Array = sheet.layout(vp, view)
		for item in items:
			assert_ne(str(item.get("kind", "")), "news",
				"RESULTS still draws transfer news at %s" % vp)


func test_a_competition_head_keeps_its_rule_clear_of_its_text() -> void:
	var sheet := LeagueReportSheet.new()
	var bold := _bold()
	for vp in VIEWPORTS:
		sheet.layout(vp, _report_view(false))
		var labels: Array = sheet.board._pools["head_label"]
		var rules: Array = sheet.board._pools["head_rule"]
		for i in range(labels.size()):
			var label := labels[i] as Label
			if not label.visible:
				continue
			var rule := rules[i] as Panel
			assert_true(rule.visible, "a competition head lost its rule at %s" % vp)
			var fill := rule.get_node("Fill") as ColorRect
			var ink_bottom: float = label.position.y + ChromeRhythm.box_h(bold,
				ReportChrome.HEAD_LABEL_SIZE)
			assert_lte(ink_bottom, fill.position.y,
				"the rule cuts the head's own label at %s" % vp)


func test_a_system_row_stacks_its_label_and_hint_inside_the_row() -> void:
	var sheet := LeagueSystemSheet.new()
	add_child(sheet.board)
	var bold := _bold()
	var view := {"naming": false, "save_name": "",
		"name": "My League", "date": "2026-09-05", "touch": false, "focus": ""}
	var densities := [[ChromeDensity.BASE, 1.0], [1.0, 2.0], [2.19, 2.625]]
	for d in densities:
		ChromeDensity.sync(float(d[0]), null, float(d[1]))
		for vp in VIEWPORTS:
			var items: Array = sheet.layout(vp, view)
			var rows: Array = []
			for item in items:
				if str(item.get("kind", "")) == "row":
					rows.append(item["rect"])
			assert_gte(rows.size(), 5, "the System sheet lost an action at %s" % vp)
			var shown := 0
			for i in range(sheet.board._rows.size()):
				var panel := sheet.board._rows[i] as Panel
				if not panel.visible:
					continue
				shown += 1
				var label := panel.get_node("Label") as Label
				var hint := panel.get_node("Hint") as Label
				assert_eq(label.get_theme_font_size("font_size"),
					maxi(UiTheme.font_size(&"TypeLead"), ChromeDensity.min_units()),
					"an action's label font drifted at %s density=%s" % [vp, d[1]])
				assert_eq(hint.get_theme_font_size("font_size"),
					maxi(UiTheme.font_size(&"TypeCaption"), ChromeDensity.min_units()),
					"an action's hint font drifted at %s density=%s" % [vp, d[1]])
				var label_top: float = ChromeRhythm.top(bold, SystemBoard.ROW_LABEL_SIZE,
					label.position.y + ChromeRhythm.ascent(bold, SystemBoard.ROW_LABEL_SIZE))
				var label_bottom: float = label_top + ChromeRhythm.box_h(bold,
					SystemBoard.ROW_LABEL_SIZE)
				var hint_top: float = ChromeRhythm.top(bold, SystemBoard.ROW_HINT_SIZE,
					hint.position.y + ChromeRhythm.ascent(bold, SystemBoard.ROW_HINT_SIZE))
				assert_gte(hint_top - label_bottom, ChromeRhythm.CLEAR,
					"an action's hint sits on its own label at %s: %.1f (need %.1f)" % [
						vp, hint_top - label_bottom, ChromeRhythm.CLEAR])
				assert_gte(label_top, ChromeRhythm.INSET_Y - 0.01,
					"an action's label lost its top inset at %s" % vp)
				assert_lte(hint_top + ChromeRhythm.box_h(bold, SystemBoard.ROW_HINT_SIZE),
					panel.size.y - ChromeRhythm.INSET_Y + 0.01,
					"an action's hint runs out of its row at %s" % vp)
				assert_gte(label.position.x, ChromeRhythm.INSET_X,
					"an action's label lost its left inset at %s" % vp)
				assert_lte(label.position.x + _style(label.text, bold, SystemBoard.ROW_LABEL_SIZE),
					panel.size.x - ChromeRhythm.INSET_X,
					"an action's label runs out of its right inset at %s" % vp)
			assert_eq(shown, rows.size(), "an action row lost its Control at %s" % vp)
			assert_eq(UiRobotAudit.check_label_containment("league-system", sheet.board).size(), 0,
				"a system label overflowed its panel at %s density=%s" % [vp, d[1]])
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	sheet.board.queue_free()


func test_a_table_chip_fits_inside_its_plate() -> void:
	var view := LeagueTableView.new()
	var bold := _bold()
	for vp in VIEWPORTS:
		view.mode = LeagueTableView.COMPACT
		view.board.size = vp
		var items: Array = view.layout(vp, {"table": [
			{"position": 1, "club_id": "A1", "club_abbr": "A1", "club_name": "Brighton and Hove",
				"played": 1, "won": 1, "drawn": 0, "lost": 0, "gf": 2, "ga": 0, "points": 3,
				"form": ["W"]},
		], "rules": LeagueRulesTemplates.defaults()})
		var chips: Array = []
		for item in items:
			if str(item.get("kind", "")) == "chip":
				chips.append(item)
		for chip in chips:
			var rect: Rect2 = (chip as Dictionary)["rect"]
			var label := str((chip as Dictionary).get("label", ""))
			assert_true(ChromeRhythm.inscribed(label, bold, TableBoard.CHIP_SIZE, rect),
				"the %s chip overflows its plate at %s: %.1f in %.1f" % [label, vp,
					_style(label, bold, TableBoard.CHIP_SIZE), ChromeRhythm.room(rect).x])


func test_every_non_match_chip_paints_a_glyph_the_chrome_font_carries() -> void:
	var bold := _bold()
	for path in CHROME_SCRIPTS:
		var text: String = FileAccess.get_file_as_string(path)
		assert_false(text.is_empty(), "%s did not load" % path)
		assert_true(ChromeRhythm.legible(bold, text),
			"%s paints a glyph the chrome font falls back on" % path)
	assert_true(ChromeRhythm.legible(bold, LeagueBusy.loading(LeagueBusy.CONTINUE)),
		"a busy door still paints a fallback glyph")
	assert_true(ChromeRhythm.legible(bold, ReportChrome.play_label(true)),
		"a loading play door still paints a fallback glyph")


func test_a_fit_shortens_with_the_same_ellipsis_the_callers_paint() -> void:
	var bold := _bold()
	var long := "Brighton and Hove Albion"
	var room := _style("Brighton", bold, 12)
	var cut: String = ChromeRhythm.fit(long, bold, 12, room)
	assert_true(cut.ends_with(ChromeRhythm.ELLIPSIS),
		"a shortened name lost its ellipsis: %s" % cut)
	assert_true(ChromeRhythm.holds(cut, bold, 12, room),
		"the shortened name still overflows its band: %s" % cut)
	assert_eq(ChromeRhythm.fit("Ajax", bold, 12, room), "Ajax",
		"a name that fits was shortened anyway")
	assert_eq(ChromeRhythm.fit(long, bold, 12, 0.0), "", "a zero band invented a name")


func test_a_chip_drops_its_mark_before_it_cuts_the_word() -> void:
	var bold := _bold()
	var plate := Rect2(0.0, 0.0, 60.0, 30.0)
	var label: String = ChromeRhythm.chip("PLAY", bold, 10, plate, ChromeRhythm.PLAY)
	assert_eq(label, "%s PLAY" % ChromeRhythm.PLAY, "a roomy chip dropped its mark")
	var tight := Rect2(0.0, 0.0, ChromeRhythm.width(bold, "PLAY", 10) + ChromeRhythm.INSET_X * 2.0,
		30.0)
	assert_eq(ChromeRhythm.chip("PLAY", bold, 10, tight, ChromeRhythm.PLAY), "PLAY",
		"a tight chip kept the mark and cut the word")
	assert_eq(ChromeRhythm.mark("play"), ChromeRhythm.PLAY, "the play mark moved")
	assert_eq(ChromeRhythm.mark("pending"), ChromeRhythm.PENDING, "the busy mark moved")
	assert_eq(ChromeRhythm.mark(""), "", "a plain door invented a mark")


func test_the_table_bar_stacks_the_legend_and_view_buttons_above_the_bar() -> void:
	for vp in VIEWPORTS:
		for touch in [false, true]:
			var legend: Rect2 = LeagueTableChrome.legend_rect(vp, touch, true)
			var band: Rect2 = BottomBandFixtures.status_bar_rect(vp, UiTheme.medium())
			if LeagueTableChrome.narrow(vp):
				assert_lt(legend.end.x, vp.x - 23.0 + 0.01,
					"a phone legend runs off the sheet at %s" % vp)
				assert_lte(legend.end.y, vp.y - 0.01,
					"a phone legend runs off the window at %s" % vp)
				continue
			assert_lte(legend.end.y, vp.y - 0.01,
				"the colour legend runs off the window at %s" % vp)
			assert_lte(legend.end.y, band.position.y - 0.01,
				"the colour legend enters the status bar at %s" % vp)
			var doors: Array = LeagueTableLayout.mode_bar(LeagueTableLayout.FULL, vp, touch,
				true)
			var row_rect: Rect2 = doors[0]["rect"]
			assert_lte(legend.end.y, row_rect.position.y + 0.01,
				"the colour legend runs into the view buttons at %s" % vp)
			assert_lte(row_rect.end.y, band.position.y - StatusBarLayout.CLEAR + 0.01,
				"the view buttons enter the gap above the bar at %s" % vp)
			assert_gte(row_rect.position.y, LeagueChrome.HEADER, "the view buttons left the sheet")


func test_an_empty_market_section_prints_no_heading() -> void:
	var sheet := LeagueTransferSheet.new()
	var view := {"windows": [], "news": [], "free_agents": [], "movers": []}
	for vp in VIEWPORTS:
		var labels: Array = []
		for item in sheet.layout(vp, view):
			if str(item.get("kind", "")) == "caption":
				labels.append(str(item.get("label", "")))
		assert_false(labels.has("FREE AGENTS"),
			"an empty FREE AGENTS section kept its heading at %s" % vp)
		assert_false(labels.has("TOP MOVERS"),
			"an empty TOP MOVERS section kept its heading at %s" % vp)
		assert_true(labels.has("NEWS"), "the trades sheet lost its news heading at %s" % vp)
	var funded := {"windows": [], "news": [],
		"free_agents": [{"id": "p1", "name": "Free Agent"}],
		"movers": [{"id": "d1", "player_name": "Mover"}]}
	for vp in VIEWPORTS:
		var labels: Array = []
		for item in sheet.layout(vp, funded):
			if str(item.get("kind", "")) == "caption":
				labels.append(str(item.get("label", "")))
		assert_true(labels.has("FREE AGENTS"), "a funded section lost its heading at %s" % vp)
		assert_true(labels.has("TOP MOVERS"), "a funded section lost its heading at %s" % vp)

func test_a_short_window_sits_above_the_layout_floor() -> void:
	var fullscreen := ChromeDensity.scale_for(Vector2(1512, 824))
	assert_lt(fullscreen, ChromeDensity.BASE, "a short retina window kept the reference scale")
	assert_gte(fullscreen, ChromeDensity.FLOOR, "a short window fell under the layout floor")
	assert_almost_eq(ChromeDensity.scale_for(Vector2(640, 360)), ChromeDensity.FLOOR, 0.001,
		"a tiny window did not stop at the layout floor")

func test_a_taller_window_than_the_reference_reads_larger() -> void:
	var small := ChromeDensity.scale_for(Vector2(800, 450))
	var full := ChromeDensity.scale_for(Vector2(1512, 824))
	assert_gt(full, small, "two desktop windows of different point height shared one scale")

func test_a_caption_lifts_to_the_reading_floor_in_density_points() -> void:
	ChromeDensity.sync(2.19, null, 2.625)
	var units := ChromeDensity.read_size(ChromeDensity.MIN_READ)
	assert_gte(float(units) * 2.19 / 2.625, float(ChromeDensity.MIN_READ),
		"a phone caption still paints under the reading floor")
	ChromeDensity.sync(1.0, null, 2.0)
	assert_eq(ChromeDensity.read_size(1), 20, "a retina desktop caption kept its hairline size")
	ChromeDensity.sync(ChromeDensity.BASE, null, 1.0)
	assert_eq(ChromeDensity.read_size(1), ChromeDensity.MIN_READ,
		"a stock desktop caption was lifted off the design floor")

func test_the_scale_is_one_design_unit_per_reading_point() -> void:
	var s := ChromeDensity.scale_for(REF)
	assert_almost_eq(s, ChromeDensity.BASE, 0.001, "the reference window lost its base scale")
	assert_gte(10.0 * s, 12.0, "a 10-unit caption is still too small")

func test_the_scale_grows_with_the_window() -> void:
	var ref := ChromeDensity.scale_for(REF)
	var tall := ChromeDensity.scale_for(Vector2(1920, 1080))
	assert_gt(tall, ref, "a taller window did not enlarge the chrome")
	assert_almost_eq(tall, 1.5, 0.001, "1080 points of window should read 1.5 units per point")
	assert_gt(ChromeDensity.scale_for(Vector2(2560, 1440)), tall,
		"a very tall window did not keep growing")

func test_the_scale_is_monotonic_and_capped() -> void:
	var prev := 0.0
	for h in [360.0, 600.0, 720.0, 900.0, 1080.0, 1440.0, 2160.0]:
		var s := ChromeDensity.scale_for(Vector2(h * 16.0 / 9.0, h))
		assert_gte(s, prev, "the scale fell as the window grew to %s" % h)
		assert_lte(s, ChromeDensity.MAX, "the scale left its range at %s" % h)
		prev = s
	assert_almost_eq(ChromeDensity.scale_for(Vector2(6000, 4000)), ChromeDensity.MAX, 0.001,
		"a huge window should clamp at the cap")

func test_the_scale_clamps_a_zero_window() -> void:
	assert_almost_eq(ChromeDensity.scale_for(Vector2.ZERO), ChromeDensity.FLOOR, 0.001,
		"a zero window should floor, not divide")

func test_the_reading_floor_is_ten_design_units() -> void:
	assert_eq(ChromeDensity.MIN_READ, 10, "the non-match caption floor moved")

func test_the_tap_floor_lifts_a_small_control_only_on_touch() -> void:
	assert_almost_eq(UiChrome.tap_h(24.0, false), 24.0, 0.001, "a mouse grew a control")
	assert_almost_eq(UiChrome.tap_h(24.0, true), UiChrome.TAP_H, 0.001,
		"a finger kept a control below the tap floor")
	assert_almost_eq(UiChrome.tap_h(52.0, true), 52.0, 0.001,
		"a door already over the floor was shrunk to it")

func test_the_menu_sheet_reads_at_the_chrome_scale() -> void:
	game.menus.open_menu()
	var shell = game.menus.shell
	assert_almost_eq(shell.ui_scale, game.chrome_scale, 0.001,
		"the menu shell did not take the shared chrome scale")
	var layer_scale: float = game.menus.layer.transform.get_scale().y
	assert_almost_eq(layer_scale, game.chrome_scale, 0.01,
		"the menu layer is not scaled by the chrome scale")
	var viewport_h: float = shell.get_viewport().get_visible_rect().size.y
	assert_almost_eq(shell.design_vp().y, viewport_h / game.chrome_scale, 1.0,
		"the menu design space does not shrink by the chrome scale")

func test_the_handset_override_still_wins() -> void:
	var boot_scale: float = game.chrome_scale
	game.dev.ui_scale = 2.19
	game._sync_overlay_scale()
	assert_almost_eq(game.hud_scale, 2.19, 0.001, "the forced phone scale was not applied")
	assert_almost_eq(game.chrome_scale, 2.19, 0.01, "the chrome scale did not follow the phone pose")
	game.dev.ui_scale = 0.0
	game._sync_overlay_scale()
	assert_almost_eq(game.chrome_scale, maxf(game.hud_scale, ChromeDensity.non_match_scale()), 0.001,
		"the desktop chrome scale did not come back")
	assert_almost_eq(game.chrome_scale, boot_scale, 0.001,
		"the desktop chrome scale did not settle back to the boot scale")


func test_auto_and_watch_read_as_switches_without_hover() -> void:
	var chip := PlanChip.new()
	add_child(chip)
	chip.setup(false)
	var auto_box := chip.get_theme_stylebox("normal") as StyleBoxFlat
	var auto_ink := chip.get_theme_color("font_color")
	chip.setup(true)
	var watch_box := chip.get_theme_stylebox("normal") as StyleBoxFlat
	var watch_ink := chip.get_theme_color("font_color")
	assert_ne(auto_box.bg_color, watch_box.bg_color, "AUTO and WATCH share one fill")
	assert_eq(watch_box.bg_color, UiTheme.color(&"gold").darkened(0.15),
		"WATCH lost its gold fill")
	assert_ne(auto_box.border_color, UiTheme.color(&"border"), "AUTO kept the faint border")
	assert_gt(auto_box.border_color.a, 0.5, "AUTO lost its clear outline")
	assert_eq(auto_ink, UiTheme.color(&"text"), "AUTO lost its readable ink")
	assert_eq(watch_ink, UiTheme.color(&"ink"), "WATCH lost its dark ink")
	chip.queue_free()
