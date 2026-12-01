class_name MenuHost
extends RefCounted


const SHEET_LAYER := 30
const CONFIRM_LAYER := 40

var game = null
var port: HostPort = null
var match_port: MatchPort = null
var bus: UiBus = null
var layer: CanvasLayer = null
var shell: AppShell = null

var league: LeagueHost = null
var prefs: MenuHostPrefs = null
var input: MenuHostInput = null
var actions: MenuHostActions = null

func attach(main_node) -> void:
	game = main_node
	port = HostPort.new(main_node)
	match_port = MatchPort.new(main_node)
	bus = UiBus.make()
	layer = CanvasLayer.new()
	layer.layer = SHEET_LAYER
	main_node.add_child(layer)
	shell = AppShell.new()
	shell.name = "Shell"
	shell.bus = bus
	layer.add_child(shell)
	shell.set_anchors_preset(Control.PRESET_FULL_RECT)
	shell.visible = false
	prefs = MenuHostPrefs.new(self)
	input = MenuHostInput.new(self)
	actions = MenuHostActions.new(self)
	actions.wire()
	prefs.wire()
	league = LeagueHost.new()
	league.attach(main_node)
	league.build()


func restore_hud() -> void:
	if prefs != null:
		prefs.restore_hud()


func restore_mode() -> void:
	if prefs != null:
		prefs.restore_mode()


func save_mode(mode: String) -> void:
	if prefs != null:
		prefs.save_mode(mode)


func active() -> bool:
	return (shell != null and shell.active()) or league_active() or league_holding()

func league_active() -> bool:
	return league != null and league.is_open()


func league_holding() -> bool:
	return league != null and league.is_holding()

func open_league_menu() -> void:
	if league != null:
		league.open_wizard()

func open_menu() -> void:
	if league != null and league.watch != null and league.watch.leave():
		return
	var wiki = port.wiki()
	if wiki != null and wiki.is_open():
		wiki.close()
	if league != null and league.is_open():
		league.close()
	port.set_paused(true)
	port.clear_select()
	if input != null:
		input.hide_chrome()
	if shell != null:
		shell.nav.open_menu(match_port.match_started(), league_holding_season())


func league_holding_season() -> bool:
	return league != null and league.season != null


func resume_season() -> void:
	if league == null or league.season == null:
		return
	league.show_season(league.season)

func open_settings() -> void:
	var wiki = port.wiki()
	if wiki != null and wiki.is_open():
		wiki.close()
	port.set_paused(true)
	if input != null:
		input.hide_chrome()
	if shell != null:
		shell.nav.open_settings()

func ask_quit() -> void:
	if shell != null:
		shell.nav.open_quit_confirm()

func close(keep_music: bool = false) -> void:
	if shell != null:
		shell.nav.close(keep_music)


func pose(dev) -> void:
	if dev.open_settings:
		open_settings()
	elif dev.open_menu or not match_port.fixture_arg_given():
		open_menu()
	else:
		match_port.set_match_started(true)
	if dev.open_fixture:
		open_menu()
		match_port.open_select(true)
	if dev.open_confirm and shell != null:
		shell.nav.open_quit_confirm()

func sync(frame: Transform2D, scale: float, touch: bool) -> void:
	if input != null:
		input.sync(frame, scale, touch)


func handle_input(event: InputEvent, screen_point: Vector2) -> bool:
	return input.handle(event, screen_point) if input != null else false
