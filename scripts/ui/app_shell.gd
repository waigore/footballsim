class_name AppShell
extends Control


signal start_requested
signal resume_requested
signal new_league_requested
signal load_league_requested


signal screen_changed


signal hud_visibility_changed(hud_on: bool)


signal match_mode_changed(mode: String)

const SCREEN_MENU := "menu"
const SCREEN_SETTINGS := "settings"
const SCREEN_CONFIRM := "confirm"
const SCREEN_NONE := ""

var state := ShellUiState.new()
var bus: UiBus = null

var screen: String:
	get:
		return state.screen
	set(value):
		if state.screen == value:
			return
		state.open(value, state.prev_screen)
		if bus != null:
			bus.announce_screen(value)

var prev_screen: String:
	get:
		return state.prev_screen
	set(value):
		state.prev_screen = value

var has_match: bool:
	get:
		return state.has_match
	set(value):
		state.set_has_match(value)

var volume: float:
	get:
		return state.volume
	set(value):
		state.set_volume(value)

var hud_visible: bool:
	get:
		return state.hud_visible
	set(value):
		state.set_hud(value)

var match_mode: String:
	get:
		return state.match_mode
	set(value):
		state.set_mode(value)

var prefs_path: String:
	get:
		return state.prefs_path
	set(value):
		state.prefs_path = value

var ui_scale := 1.0
var touch := false

var fonts: Dictionary = {}
var menu: MenuScreen = null
var settings: SettingsScreen = null
var confirm: ConfirmSheet = null
var music: MenuMusic = null
var stills: Array = []
var motion := 0.0


var scrim: GradientTexture2D = null
var input: AppShellInput = null
var paint: AppShellPaint = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	fonts = UiChrome.fonts()
	menu = MenuScreen.new()
	add_child(menu)
	settings = SettingsScreen.new()
	add_child(settings)
	confirm = ConfirmSheet.new()
	add_child(confirm)
	confirm.confirmed.connect(_on_confirm_quit)
	confirm.cancelled.connect(cancel_confirm)
	music = MenuMusic.new()
	add_child(music)
	volume = Prefs.load_bgm(prefs_path)
	hud_visible = Prefs.load_hud(prefs_path)
	match_mode = Prefs.load_mode(prefs_path)
	music.set_volume(volume)
	for path in MenuScreen.STILL_PATHS:
		var tex = load(path)
		if tex != null:
			stills.append(tex)
	scrim = UiChrome.make_scrim()
	input = AppShellInput.new(self)
	paint = AppShellPaint.new(self)
	state.changed.connect(_on_state_changed)
	visible = false

func _on_state_changed(scope: String) -> void:
	if scope == "volume" and music != null:
		music.set_volume(state.volume)
	queue_redraw()

func _process(delta: float) -> void:
	if not active():
		return
	motion += delta
	queue_redraw()

func active() -> bool:
	return screen != SCREEN_NONE

func design_vp() -> Vector2:
	var vp: Vector2 = size / maxf(ui_scale, 0.001)
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)
	return vp


func relayout() -> void:
	var vp := design_vp()
	if menu != null and screen == SCREEN_MENU:
		menu.show_menu(has_match, volume, touch, vp)
	if settings != null and settings.is_open():
		settings.settle(vp)
	if confirm != null and screen == SCREEN_CONFIRM:
		confirm.settle(vp)


func open_menu(has_match_now: bool) -> void:
	has_match = has_match_now
	screen = SCREEN_MENU
	prev_screen = SCREEN_NONE
	volume = Prefs.load_bgm(prefs_path)
	if settings != null:
		settings.close()
	if menu != null:
		menu.show_menu(has_match_now, volume, touch, design_vp())
	if music != null:
		music.set_volume(volume)
		music.play_menu()
	visible = true
	queue_redraw()
	screen_changed.emit()

func open_settings() -> void:
	screen = SCREEN_SETTINGS
	prev_screen = SCREEN_NONE
	if menu != null:
		menu.hide_menu()


	volume = Prefs.load_bgm(prefs_path)
	hud_visible = Prefs.load_hud(prefs_path)
	match_mode = Prefs.load_mode(prefs_path)
	if music != null:
		music.play_menu()
	visible = true
	if settings != null:
		settings.open(volume, hud_visible, match_mode, touch, design_vp())
	queue_redraw()
	screen_changed.emit()


func show_settings() -> void:
	if settings != null and settings.is_open():
		settings.volume = volume
		settings.hud_on = hud_visible
		settings.match_mode = match_mode
		settings.show_values()
		settings.settle(design_vp())


func close_settings() -> void:
	if settings != null:
		settings.close()

func open_quit_confirm() -> void:
	if screen == SCREEN_CONFIRM:
		return
	prev_screen = screen
	screen = SCREEN_CONFIRM
	visible = true
	_raise_confirm()
	queue_redraw()
	screen_changed.emit()


func confirm_body() -> String:
	if prev_screen == SCREEN_NONE:
		return "The match in progress will end and the game will close."
	return "The game will close."


func _raise_confirm() -> void:
	if confirm == null:
		return
	confirm.open("QUIT FOOTBALL SIM?", confirm_body(), "QUIT", "CANCEL", design_vp(), touch)
	confirm.move_to_front()


func _on_confirm_quit() -> void:
	if screen != SCREEN_CONFIRM:
		return
	get_tree().quit()

func back_to_menu() -> void:
	open_menu(has_match)


func close(keep_music: bool = false) -> void:
	screen = SCREEN_NONE
	prev_screen = SCREEN_NONE
	visible = false
	if menu != null:
		menu.hide_menu()
	if settings != null:
		settings.close()
	if confirm != null:
		confirm.close()
	if music != null and not keep_music:
		music.stop()
	screen_changed.emit()

func cancel_confirm() -> void:
	if screen != SCREEN_CONFIRM:
		return
	prev_screen = SCREEN_NONE if prev_screen == SCREEN_CONFIRM else prev_screen
	if confirm != null:
		confirm.close()
	if prev_screen == SCREEN_SETTINGS:
		screen = SCREEN_SETTINGS
		prev_screen = SCREEN_NONE
		visible = true
		show_settings()
	elif prev_screen == SCREEN_MENU:
		open_menu(has_match)
	else:
		screen = SCREEN_NONE
		prev_screen = SCREEN_NONE
		visible = false
	queue_redraw()
	screen_changed.emit()

func set_volume(v: float) -> void:
	state.set_volume(v)
	Prefs.save_bgm(state.volume, prefs_path)
	if music != null:
		music.set_volume(state.volume)
	show_settings()
	queue_redraw()


func set_match_mode(mode: String) -> void:
	var before := state.match_mode
	state.set_mode(mode)
	if state.match_mode == before:
		return
	Prefs.save_mode(state.match_mode, prefs_path)
	match_mode_changed.emit(state.match_mode)
	show_settings()
	queue_redraw()


func button_at(p: Vector2) -> String:
	return input.button_at(p) if input != null else ""

func click(p: Vector2) -> bool:
	return input.click(p) if input != null else false

func key(code: int) -> bool:
	return input.key(code) if input != null else false


func handle_input(event: InputEvent, p: Vector2) -> bool:
	return input.handle(event, p) if input != null else false


func _draw() -> void:
	if not active() or paint == null:
		return
	paint.draw(design_vp())
