class_name AppShell
extends Control


signal start_requested
signal resume_requested
signal season_resume_requested
signal new_league_requested
signal load_league_requested


signal screen_changed


signal hud_visibility_changed(hud_on: bool)


signal match_mode_changed(mode: String)

const SCREEN_MENU := "menu"
const SCREEN_SETTINGS := "settings"
const SCREEN_CONFIRM := "confirm"
const SCREEN_CLUBS := "clubs"
const SCREEN_CLUB_EDIT := "club_edit"
const SCREEN_COMPETITIONS := "competitions"
const SCREEN_COMP_EDIT := "comp_edit"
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

var has_season: bool:
	get:
		return state.has_season
	set(value):
		state.set_has_season(value)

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

var currency: String:
	get:
		return state.currency
	set(value):
		state.set_currency(value)

var prefs_path: String:
	get:
		return state.prefs_path
	set(value):
		state.prefs_path = value

var ui_scale := 1.0
var touch := false
var menu_context: Dictionary = {}

var fonts: Dictionary = {}
var menu: MenuScreen = null
var settings: SettingsScreen = null
var confirm: ConfirmSheet = null
var clubs: CustomClubsScreen = null
var clubs_flow: CustomClubsFlow = null
var wizard: CustomClubWizard = null
var comps: CustomCompetitionsScreen = null
var comp_wizard: CustomCompetitionWizard = null
var comps_flow: CustomCompetitionsFlow = null
var wizard_flow: CustomClubWizardFlow = null
var music: MenuMusic = null
var stills: Array = []
var motion := 0.0


var scrim: GradientTexture2D = null
var input: AppShellInput = null
var backdrop: AppShellBackdrop = null
var nav: AppShellNav = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	fonts = UiChrome.fonts()
	backdrop = AppShellBackdrop.new()
	backdrop.name = "Backdrop"
	add_child(backdrop)
	menu = MenuScreen.new()
	add_child(menu)
	settings = SettingsScreen.new()
	add_child(settings)
	clubs = CustomClubsScreen.new()
	add_child(clubs)
	wizard = CustomClubWizard.new()
	add_child(wizard)
	comps = CustomCompetitionsScreen.new()
	add_child(comps)
	comp_wizard = CustomCompetitionWizard.new()
	add_child(comp_wizard)
	confirm = ConfirmSheet.new()
	add_child(confirm)
	music = MenuMusic.new()
	add_child(music)
	volume = Prefs.load_bgm(prefs_path)
	hud_visible = Prefs.load_hud(prefs_path)
	match_mode = Prefs.load_mode(prefs_path)
	currency = Prefs.load_currency(prefs_path)
	music.set_volume(volume)
	for path in MenuStills.PATHS:
		var tex = load(path)
		if tex != null:
			stills.append(tex)
	scrim = UiChrome.make_scrim()
	input = AppShellInput.new(self)
	nav = AppShellNav.new(self)
	clubs_flow = CustomClubsFlow.new(self)
	wizard_flow = CustomClubWizardFlow.new(self)
	comps_flow = CustomCompetitionsFlow.new(self)
	comps_flow.editor = CustomCompetitionWizardFlow.new(self)
	confirm.confirmed.connect(nav.on_confirmed)
	confirm.cancelled.connect(nav.cancel_confirm)
	state.changed.connect(_on_state_changed)
	visible = false

func _on_state_changed(scope: String) -> void:
	if scope == "volume" and music != null:
		music.set_volume(state.volume)
	_settle_backdrop()

func _process(delta: float) -> void:
	if not active():
		return
	motion += delta
	_settle_backdrop()

func _settle_backdrop() -> void:
	if backdrop == null:
		return
	backdrop.settle(screen, prev_screen, stills, motion, scrim, design_vp())

func refresh() -> void:
	if nav != null:
		nav.relayout()


func active() -> bool:
	return screen != SCREEN_NONE

func design_vp() -> Vector2:
	var vp: Vector2 = size / maxf(ui_scale, 0.001)
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)
	return vp


func button_at(p: Vector2) -> String:
	return input.button_at(p) if input != null else ""

func click(p: Vector2) -> bool:
	return input.click(p) if input != null else false

func key(code: int) -> bool:
	return input.key(code) if input != null else false


func handle_input(event: InputEvent, p: Vector2) -> bool:
	return input.handle(event, p) if input != null else false

