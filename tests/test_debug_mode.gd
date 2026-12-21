extends GdToolsTest


const PRESETS := "res://export_presets.cfg"
var CACHE_DIR := TestScratch.dir("cache_test_debug_mode")
var SAVE_DIR := TestScratch.dir("saves_test_debug_mode")


func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()


func after_all() -> void:
	LeagueSaveBoot.close()
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	TestScratch.save_dir = ""
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	TestScratch.clear(CACHE_DIR)
	TestScratch.clear(SAVE_DIR)


func test_debug_is_off_without_the_flag_or_feature() -> void:
	assert_false(DebugMode.enabled(PackedStringArray(), false), "no flag, no feature")
	assert_false(DebugMode.enabled(PackedStringArray(["--debug-port=9000", "--paused"]), false),
		"a port alone does not turn debug on")


func test_debug_turns_on_from_the_flag_or_the_feature_tag() -> void:
	assert_true(DebugMode.enabled(PackedStringArray(["--debug"]), false), "the --debug flag")
	assert_true(DebugMode.enabled(PackedStringArray(), true), "the debug_mode feature tag")


func test_port_parsing_falls_back_to_the_default() -> void:
	assert_eq(DebugMode.port(PackedStringArray()), 8765, "default port")
	assert_eq(DebugMode.port(PackedStringArray(["--debug", "--debug-port=9123"])), 9123,
		"explicit port")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=abc"])), 8765, "not a number")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=0"])), 8765, "below range")
	assert_eq(DebugMode.port(PackedStringArray(["--debug-port=70000"])), 8765, "above range")


func test_mount_creates_nothing_when_debug_is_off() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(), false)
	assert_null(host, "no host without debug")
	assert_eq(game.get_child_count(), 0, "nothing was attached to the game")
	game.free()


func test_mount_adds_a_host_and_a_badge_when_debug_is_on() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug", "--debug-port=9001"]), false)
	assert_not_null(host, "host mounted")
	assert_eq(host.get_parent(), game, "host lives under the game")
	assert_eq(host.port, 9001, "host reads the port")
	assert_not_null(host.badge, "badge built")
	assert_eq(host.badge.label.text, "DEBUG :9001", "badge names the port")
	assert_eq(host.badge.mouse_filter, Control.MOUSE_FILTER_IGNORE, "badge never takes taps")
	assert_eq(host.status_text(), "DEBUG :9001", "status mirrors the badge")
	game.free()


func test_badge_reports_a_failed_bridge() -> void:
	assert_eq(DebugBadge.text_for(8765, false), "DEBUG (bridge off)", "bridge off text")
	assert_eq(DebugBadge.text_for(8765, true), "DEBUG :8765", "bridge on text")


func test_only_debug_presets_carry_the_debug_feature() -> void:
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(PRESETS), OK, "export presets load")
	var debug_presets := 0
	for section in cfg.get_sections():
		if not cfg.has_section_key(section, "name"):
			continue
		var preset_name := str(cfg.get_value(section, "name"))
		var features := str(cfg.get_value(section, "custom_features", ""))
		var is_debug := preset_name.ends_with(" Debug")
		if is_debug:
			debug_presets += 1
		assert_eq(features.contains(DebugMode.FEATURE), is_debug,
			"%s debug_mode tag must match its debug name" % preset_name)
	assert_gte(debug_presets, 2, "Android and iOS debug presets exist")


func test_breadcrumbs_keep_the_last_500_in_time_order() -> void:
	var crumbs := DebugBreadcrumbs.new()
	for i in range(520):
		crumbs.record("action", "match", "step_%d" % i)
	assert_eq(crumbs.count(), DebugBreadcrumbs.CAPACITY, "the ring cap is wrong")
	var all := crumbs.snapshot()
	assert_eq(all.size(), 500, "the buffer did not keep 500 entries")
	assert_eq(str(all[0]["target"]), "step_20", "the oldest entry was not dropped first")
	assert_eq(str(all[499]["target"]), "step_519", "the newest entry was not last")
	assert_eq(int(all[499]["seq"]) - int(all[0]["seq"]) + 1, 500, "the sequence gap is wrong")
	var newest := crumbs.snapshot(3)
	var targets: Array = []
	for item in newest:
		targets.append(str(item["target"]))
	assert_eq(targets, ["step_517", "step_518", "step_519"], "snapshot(limit) order is wrong")
	assert_eq(str(newest[0]["kind"]), "action", "the entry kind was lost")
	assert_true(str(newest[0]["wall"]).length() >= 10, "the wall clock is not an ISO timestamp")
	assert_gte(int(newest[0]["t_ms"]), 0, "the tick clock went negative")
	assert_true(crumbs.snapshot(0).is_empty(), "a zero limit returned entries")
	crumbs.clear()
	assert_eq(crumbs.count(), 0, "clear kept entries")
	assert_true(crumbs.snapshot().is_empty(), "clear left a snapshot")


func test_breadcrumb_entries_carry_the_agreed_keys_and_clones() -> void:
	var crumbs := DebugBreadcrumbs.new()
	var entry := crumbs.record("page", "wiki", "team:ENG-MUN1", "depth=1")
	for key in ["seq", "t_ms", "wall", "kind", "screen", "target", "detail"]:
		assert_true(entry.has(key), "the entry is missing %s" % key)
	assert_eq(str(entry["kind"]), "page", "the kind did not stick")
	var snap := crumbs.snapshot()
	assert_true(snap is Array and snap.size() == 1, "the snapshot missed the entry")
	snap[0]["target"] = "mutated"
	assert_eq(str(crumbs.snapshot()[0]["target"]), "team:ENG-MUN1",
		"the snapshot shares the stored entry")


func test_shortcut_labels_are_readable() -> void:
	assert_eq(DebugBreadcrumbs.shortcut_label(KEY_SPACE), "SPACE", "space label")
	assert_eq(DebugBreadcrumbs.shortcut_label(KEY_ESCAPE), "ESCAPE", "escape label")
	assert_eq(DebugBreadcrumbs.shortcut_label(KEY_ENTER), "ENTER", "enter label")
	assert_eq(DebugBreadcrumbs.shortcut_label(KEY_N), "N", "letter label")
	assert_eq(DebugBreadcrumbs.shortcut_label(KEY_F12), "", "an unlisted key got a label")


func test_breadcrumbs_follow_menu_league_wiki_back_and_match() -> void:
	var world := _stub_world()
	var game: StubGame = world["game"]
	var shell: StubShell = world["shell"]
	var lscreen: StubLeagueScreen = world["screen"]
	var wscreen: StubWikiScreen = world["wscreen"]
	var host := DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	assert_not_null(host.breadcrumbs, "the host created no breadcrumb buffer")
	shell.state.open("menu")
	lscreen.mode = "hub"
	lscreen.nav.push({"mode": "hub"})
	wscreen.state.open("league", "")
	wscreen.state.push("team", "ENG-MUN1")
	assert_true(wscreen.state.back(), "the wiki did not step back")
	var engine := StubEngine.new()
	game.add_child(engine)
	host.bind_match(engine, true)
	engine.score = [1, 0]
	engine.event_fired.emit({"type": "half_time"})
	engine.score = [2, 1]
	engine.event_fired.emit({"type": "full_time"})
	engine.event_fired.emit({"type": "goal"})
	var got: Array = []
	for item in host.breadcrumbs.snapshot():
		got.append("%s|%s" % [str(item["kind"]), str(item["target"])])
	assert_eq(got, [
		"screen|menu",
		"page|hub",
		"page|league:",
		"page|team:ENG-MUN1",
		"page|league:",
		"match|kickoff",
		"match|half_time",
		"match|full_time",
	], "the breadcrumb trail does not match the session: %s" % str(got))
	var entries := host.breadcrumbs.snapshot()
	assert_true(str(entries[5]["detail"]).contains("seed=4242"),
		"the match start lost its seed detail")
	assert_true(str(entries[7]["detail"]).contains("score=2-1"),
		"the full-time entry lost the score")
	game.queue_free()


func test_input_breadcrumbs_use_readable_targets_and_ignore_motion() -> void:
	var world := _stub_world()
	var game: StubGame = world["game"]
	var shell: StubShell = world["shell"]
	var host := DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	host.observe_input(key)
	var move := InputEventMouseMotion.new()
	move.position = Vector2(3, 4)
	host.observe_input(move)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(5, 5)
	host.observe_input(click)
	var pick := InputEventMouseButton.new()
	pick.button_index = MOUSE_BUTTON_LEFT
	pick.pressed = true
	pick.position = Vector2(120, 0)
	host.observe_input(pick)
	shell.state.open("menu")
	var menu_click := InputEventMouseButton.new()
	menu_click.button_index = MOUSE_BUTTON_LEFT
	menu_click.pressed = true
	menu_click.position = Vector2(20, 20)
	host.observe_input(menu_click)
	var entries := host.breadcrumbs.snapshot()
	assert_eq(entries.size(), 5, "mouse motion was recorded or a click was dropped")
	assert_eq(str(entries[0]["kind"]), "key", "the key press kind is wrong")
	assert_eq(str(entries[0]["target"]), "SPACE", "the key press target is not readable")
	assert_eq(str(entries[0]["screen"]), "match", "the key press screen is wrong")
	assert_eq(str(entries[1]["kind"]), "action", "the HUD button kind is wrong")
	assert_eq(str(entries[1]["target"]), "pause", "the HUD button target is wrong")
	assert_eq(str(entries[2]["target"]), "player:3", "the pitch pick target is wrong")
	assert_eq(str(entries[3]["kind"]), "screen", "the menu screen entry is wrong")
	assert_eq(str(entries[3]["target"]), "menu", "the menu screen target is wrong")
	assert_eq(str(entries[4]["screen"]), "shell:menu", "the menu click screen is wrong")
	assert_eq(str(entries[4]["target"]), "settings", "the menu click target is wrong")
	game.queue_free()


func test_a_god_market_confirm_records_a_god_action() -> void:
	var world := _stub_world()
	var game: StubGame = world["game"]
	var lscreen: StubLeagueScreen = world["screen"]
	lscreen.mode = "hub"
	lscreen.door = "market_yes"
	lscreen.market_confirm.verb = "force"
	var host := DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(10, 10)
	host.observe_input(click)
	var entries := host.breadcrumbs.snapshot()
	assert_eq(entries.size(), 1, "the god click recorded the wrong entry count")
	assert_eq(str(entries[0]["kind"]), "god_action", "the market god confirm was not a god action")
	assert_eq(str(entries[0]["target"]), "market:force", "the god action target is wrong")
	game.queue_free()


func test_breadcrumb_sources_cover_shell_league_wiki_and_pointer_paths() -> void:
	var world := _stub_world()
	var game: StubGame = world["game"]
	var shell: StubShell = world["shell"]
	var lscreen: StubLeagueScreen = world["screen"]
	var wscreen: StubWikiScreen = world["wscreen"]
	var host := DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	shell.state.set_volume(0.4)
	shell.state.set_hud(false)
	var next_mode := "goals" if str(shell.state.match_mode) != "goals" else "highlights"
	shell.state.set_mode(next_mode)
	shell.state.set_has_match(true)
	lscreen.mode = "hub"
	shell.bus.announce_selection("club", "ENG-MUN1")
	lscreen.state.set_filter("stats", "stat", "assists")
	lscreen.state.set_filter("report", "interest", true)
	lscreen.visible = false
	lscreen.mode = "table"
	lscreen.visible = true
	wscreen.state.set_page({"page": "team"})
	wscreen.state.open("team", "ENG-MUN1")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(10, 10)
	host.observe_input(click)
	wscreen.state.close()
	game.select_open = true
	game.selector = StubButtons.new()
	game.selector.door = "home:ENG-MUN1"
	host.observe_input(click)
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	host.observe_input(key)
	game.select_open = false
	var pre := StubButtons.new()
	pre.door = "kick"
	var prematch := StubPrematch.new()
	prematch.screen = pre
	prematch.open = true
	game.prematch = prematch
	host.observe_input(click)
	host.observe_input(key)
	game.prematch = null
	shell.state.open("menu")
	lscreen.visible = true
	lscreen.mode = "hub"
	host.observe_input(click)
	lscreen.door = "nav:table"
	host.observe_input(click)
	lscreen.door = "god:force"
	host.observe_input(click)
	lscreen.door = "market_no"
	lscreen.market_confirm.verb = "force"
	host.observe_input(click)
	lscreen.door = "other"
	host.observe_input(click)
	game.select_open = true
	game.selector = null
	host.observe_input(click)
	game.selector = RefCounted.new()
	host.observe_input(click)
	game.select_open = false
	var seen: Array = []
	for item in host.breadcrumbs.snapshot():
		seen.append("%s|%s|%s" % [str(item["kind"]), str(item["screen"]),
			str(item["target"])])
	for wanted in [
		"action|shell|volume",
		"action|shell|hud",
		"action|shell|match_mode",
		"action|shell|session",
		"action|league|select:club:ENG-MUN1",
		"page|league|hub:stats",
		"page|league|hub:report",
		"screen|league|leave",
		"action|wiki|team:ENG-MUN1",
		"action|select|home:ENG-MUN1",
		"key|select|ENTER",
		"action|prematch|kick",
		"key|prematch|ENTER",
		"action|league|nav:table",
		"god_action|league|god:force",
		"action|league|market:cancel",
	]:
		assert_in(wanted, seen, "the source trail is missing %s: %s" % [wanted, str(seen)])
	game.queue_free()


func test_input_observation_is_safe_without_a_host_tree() -> void:
	var game := Node2D.new()
	add_child(game)
	var host := DebugHost.mount(game, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	host.observe_input(click)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	host.observe_input(key)
	host.observe_input(null)
	var echo := InputEventKey.new()
	echo.keycode = KEY_SPACE
	echo.pressed = true
	echo.echo = true
	host.observe_input(echo)
	var other := InputEventKey.new()
	other.keycode = KEY_F12
	other.pressed = true
	host.observe_input(other)
	var relay := Callable(host.sources, "_record_initial")
	host.sources._connect(null, "ready", relay)
	host.sources._connect(game, "ready", relay)
	host.sources._connect(game, "ready", relay)
	host.bind_match(null, true)
	assert_eq(host.breadcrumbs.count(), 2, "a host-less input recorded extra entries")
	assert_eq(str(host.breadcrumbs.snapshot()[1]["screen"]), "match",
		"a host-less key press had no screen")
	host.sources.game = null
	host.sources.bind_world()
	host.observe_input(click)
	host.observe_input(key)
	assert_eq(str(host.breadcrumbs.snapshot()[2]["screen"]), "",
		"a host-less screen lookup invented a screen")
	host.sources.breadcrumbs = null
	host.observe_input(key)
	host.sources._on_shell_changed("screen")
	host.sources._on_league_changed("mode")
	host.sources._on_league_visibility()
	host.sources._on_wiki_changed("page")
	host.sources._on_bus_selection("club", "ENG-MUN1")
	host.sources._on_match_event({})
	game.queue_free()


func test_debug_breadcrumbs_follow_a_real_session_through_to_kickoff() -> void:
	var prefs := TestScratch.file("test_debug_breadcrumbs_prefs.cfg")
	if FileAccess.file_exists(prefs):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs))
	var season := LeagueSeasonClock.create("Debug Breadcrumb Season", "generated",
		"fixture_days", 2027)
	assert_not_null(season, "the breadcrumb season was not created")
	var local := Node2D.new()
	local.set_script(load("res://scripts/main.gd"))
	add_child(local)
	await get_tree().process_frame
	local.menus.shell.prefs_path = prefs
	local.menus.league.season = season
	local.menus.open_menu()
	var host := DebugHost.mount(local, PackedStringArray(["--debug"]), false)
	assert_not_null(host, "the debug host did not mount")
	local.debug = host
	assert_not_null(host.breadcrumbs, "the host created no breadcrumb buffer")
	var resume := InputEventKey.new()
	resume.keycode = KEY_R
	resume.pressed = true
	local._input(resume)
	assert_true(local.menus.league_active(), "the menu R key did not open the league hub")
	local.menus.league.screen.club_requested.emit("ENG-MUN1")
	assert_true(local.wiki_host.is_open(), "the club wiki page did not open")
	assert_eq(str(local.wiki_host.screen.current()["page"]), "team",
		"the wrong wiki page opened")
	var back := InputEventKey.new()
	back.keycode = KEY_ESCAPE
	back.pressed = true
	local._input(back)
	assert_false(local.wiki_host.is_open(), "the wiki back key did not close the page")
	local.menus.league.close()
	local._on_fixture_confirmed("ENG-MUN1", "ENG-MCI1")
	assert_true(TestBriefing.kick(local), "the briefing kick did not start the match")
	var seen: Array = []
	for item in host.breadcrumbs.snapshot():
		seen.append("%s|%s|%s" % [str(item["kind"]), str(item["screen"]),
			str(item["target"])])
	var expected := [
		"screen|shell|menu",
		"key|shell:menu|R",
		"page|league|hub",
		"page|wiki|team:ENG-MUN1",
		"key|wiki|ESCAPE",
		"page|wiki|close",
		"action|prematch|kick",
		"match|match|kickoff",
	]
	var last := -1
	for line in expected:
		var at := seen.find(line)
		assert_gt(at, last, "the real session trail is out of order at %s: %s" % [
			line, str(seen)])
		last = at
	local.queue_free()
	season.close()
	LeagueSeason.active = null
	if FileAccess.file_exists(prefs):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(prefs))


func _stub_world() -> Dictionary:
	var game := StubGame.new()
	add_child(game)
	var shell := StubShell.new()
	shell.bus = UiBus.make()
	var lscreen := StubLeagueScreen.new()
	lscreen.state.mode = ""
	lscreen.bus = UiBus.make()
	game.add_child(lscreen)
	var league := StubLeagueHost.new()
	league.screen = lscreen
	league.bus = lscreen.bus
	var menus := StubMenus.new()
	menus.shell = shell
	menus.league = league
	menus.bus = shell.bus
	var wscreen := StubWikiScreen.new()
	game.add_child(wscreen)
	var wiki := StubWikiHost.new()
	wiki.screen = wscreen
	wiki.bus = UiBus.make()
	game.wiki_host = wiki
	game.menus = menus
	game.view = StubView.new()
	return {"game": game, "shell": shell, "screen": lscreen, "wscreen": wscreen, "wiki": wiki}


class StubGame extends Node:
	var menus: Object = null
	var wiki_host: Object = null
	var prematch: Object = null
	var select_open := false
	var selector: Object = null
	var view: Object = null
	var engine: Object = null
	var chrome_scale := 1.0
	var home_id := "ENG-MUN1"
	var away_id := "ENG-MCI1"


class StubShell extends RefCounted:
	var state := ShellUiState.new()
	var bus: UiBus = null
	var ui_scale := 1.0
	var door := "settings"

	func active() -> bool:
		return state.screen != ""

	func button_at(_p: Vector2) -> String:
		return door


class StubMenus extends RefCounted:
	var shell: Object = null
	var league: Object = null
	var bus: UiBus = null

	func active() -> bool:
		if shell != null and bool(shell.call("active")):
			return true
		if league != null and bool(league.call("is_open")):
			return true
		return false


class StubLeagueScreen extends Control:
	var state := LeagueUiState.new()
	var bus: UiBus = null
	var nav := LeagueNavStack.new()
	var market_confirm := MarketGodConfirm.new()
	var door := ""

	var mode: String:
		get:
			return state.mode
		set(value):
			state.set_mode(value)

	func is_open() -> bool:
		return visible and mode != ""

	func button_at(_p: Vector2) -> String:
		return door


class StubLeagueHost extends RefCounted:
	var screen: Object = null
	var bus: UiBus = null

	func is_open() -> bool:
		return screen != null and bool(screen.call("is_open"))


class StubWikiScreen extends Control:
	var state := WikiUiState.new()
	var door := "team:ENG-MUN1"

	func is_open() -> bool:
		return state.is_open()

	func button_at(_p: Vector2) -> String:
		return door


class StubButtons extends RefCounted:
	var door := ""

	func button_at(_p: Vector2) -> String:
		return door


class StubPrematch extends RefCounted:
	var screen: Object = null
	var open := false

	func is_open() -> bool:
		return open


class StubWikiHost extends RefCounted:
	var screen: Object = null
	var bus: UiBus = null

	func is_open() -> bool:
		return screen != null and bool(screen.call("is_open"))


class StubView extends RefCounted:
	var door := "pause"

	func button_at(p: Vector2) -> String:
		return door if p.x < 100.0 else ""

	func pick(_p: Vector2) -> int:
		return 3


class StubEngine extends Node:
	signal event_fired(entry: Dictionary)

	var score := [0, 0]
	var seed_value := 4242
