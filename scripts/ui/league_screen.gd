class_name LeagueScreen
extends Control


signal closed
signal match_requested(home: String, away: String, fixture_id: String)
signal season_opened(season: LeagueSeason)

signal club_requested(club_id: String)

signal manager_requested(manager_id: String)

signal entity_requested(page: String, id: String)

signal goal_highlight_requested(fixture_id: String, goal_index: int)

signal quit_requested

const MODE_HUB := "hub"
const MODE_WIZARD := "wizard"
const MODE_LOAD := "load"
const MODE_TABLE := "table"
const MODE_CALENDAR := "calendar"
const MODE_REPORT := "report"
const MODE_PODIUM := "podium"

const MODE_SYSTEM := "system"

const MODE_STATS := "stats"
const MODE_INTEREST := "interest"
const MODE_PLAYER_INTEREST := "player_interest"
const MODE_PLAYER_BRIEF := "player_brief"
const MODE_EUROPE := "europe"
const MODE_EUROPE_STAGE := "europe_stage"
const MODE_EUROPE_DRAW := "europe_draw"

const MODE_CONMEBOL := "conmebol"
const MODE_CONMEBOL_STAGE := "conmebol_stage"

const MODE_CUPS := "cups"
const MODE_CUP := "cup"
const MODE_BRACKET := "bracket"
const MODE_CUP_DRAW := "cup_draw"

const MODE_TRANSFERS := "transfers"
const MODE_DEAL := "deal"
const MODE_WAR := "war"
const MODE_NEWS := "news"

const MODE_JOBS := "jobs"
const MODE_JOB := "job"
const MODE_JOB_PICK := "job_pick"

const MODE_RULES := "rules"


var ui_scale := 1.0
var touch := false
var mouse := Vector2(-1000, -1000)

var drag_from := Vector2(-10000, -10000)

var holding := false

var clip_loading := false

var busy := false
var busy_hold := 0
var busy_door := ""
var busy_work := Callable()
var busy_finish := Callable()
var busy_job: LeagueBusyJob = null
var busy_done := 0
var busy_total := 0
var busy_painted := 0
var busy_clock := 0.0
var busy_error := ""
var busy_stop := false

var state := LeagueUiState.new()
var bus: UiBus = null
var season: LeagueSeason = null

var mode: String:
	get:
		return state.mode
	set(value):
		state.set_mode(value)
		if bus != null:
			bus.announce_screen("league" if value != "" else "")

var delete := LeagueDelete.new()
var overwrite := LeagueOverwrite.new()
var overwrite_drop: Array = []
var market_confirm := MarketGodConfirm.new()

var buttons: Array:
	get:
		var out: Array = body.doors() if body != null else []
		out.append_array(list_doors())
		out.append_array(search_doors())
		return out
var body: LeagueBody = null


var chrome_view: LeagueChromeView = null
var pinned: LeaguePinned = null
var hub: LeagueSheet = LeagueSheet.new()

var start := LeagueStartSheet.new()
var load_sheet := LeagueLoadSheet.new()
var book: LeagueBook = LeagueBook.new()

var system := LeagueSystemSheet.new()

var sheet_stats := LeagueStatsSheet.new()
var sheet_interest := LeagueInterestSheet.new()
var sheet_player_interest := LeaguePlayerInterestSheet.new()
var sheet_player_brief := LeaguePlayerBrief.new()
var sheet_europe := LeagueEuropeSheet.new()
var sheet_europe_stage := LeagueEuropeStage.new()
var sheet_europe_draw := LeagueEuropeDraw.new()
var sheet_conmebol := LeagueConmebolSheet.new()

var sheet_cups := LeagueCupsSheet.new()
var sheet_cup := LeagueCupSheet.new()
var sheet_bracket := LeagueCupBracket.new()
var sheet_cup_draw := LeagueCupDrawSheet.new()

var sheet_transfers := LeagueTransferSheet.new()
var sheet_deal := LeagueDealSheet.new()
var sheet_war := LeagueWarSheet.new()
var sheet_news := LeagueNewsSheet.new()
var deal_id := ""
var war_id := ""
var market_view := ""

var sheet_jobs := LeagueJobsSheet.new()
var sheet_job := LeagueJobSheet.new()
var sheet_job_pick := LeagueJobPickSheet.new()
var sheet_rules := LeagueRulesSheet.new()
var job_id := ""
var job_pick_club := ""

var nav := LeagueNavStack.new()

var panel := LeaguePanel.new()
var overlay: LeagueOverlay = null


var hints := DateHints.new()
var rows_hints: DateHints = null


var rows_names: InterestNames = null

var interest := InterestHold.new()


var focus := LeagueFieldFocus.new()

var search := SearchFocus.new()

var search_layer: SearchOverlay = null

var menu_layer: InterestLayer = null
var tooltip: DateOverlay = null
var pages: LeagueScreenPages = null
var input: LeagueScreenInput = null
var _last_mode := ""

func _ready() -> void:
	LeagueScreenBoot.setup(self)


func _process(delta: float) -> void:
	if busy_hold > 0:
		busy_hold -= 1
	else:
		LeagueBusy.tick(self, delta)
	if interest.tick(delta):
		overlay.queue_redraw()
	if visible and panel.update(delta):
		overlay.queue_redraw()
	if visible and LeagueEuropeActions.tick(self, delta):
		overlay.queue_redraw()
	if visible and pages != null:
		LeagueCupDoors.tick(self, delta)
	overwrite.sync()

func design_vp() -> Vector2:
	var vp: Vector2 = size / maxf(ui_scale, 0.001)
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)
	return vp

func is_open() -> bool:
	return visible and mode != ""


func current_view() -> Dictionary:
	return LeagueView.build(self)


func refresh() -> void:
	if pages != null:
		pages.refresh()


func on_season_changed() -> void:
	if pages == null or not is_open():
		return
	if mode == MODE_LOAD or mode == MODE_WIZARD:
		return
	refresh()


func on_session_changed() -> void:
	if bus != null and season != null and bus.season != season:
		bus.bind_season(season)


func list_doors() -> Array:
	if pinned == null or not pinned.list_open() or pinned.list == null:
		return []
	var out: Array = []
	for row in pinned.list.items():
		var option := pinned.list.option_at(int(row["index"]))
		out.append({"id": "wpick:%s:%s" % [str(pinned.nation()), option],
			"kind": "choice", "label": str(row["label"]), "rect": row["rect"],
			"selected": bool(row["selected"]), "option": option, "overlay": true})
	return out


func delete_confirm_open() -> bool:
	return input.delete_confirm_open() if input != null else false


func button_at(p: Vector2) -> String:
	return input.button_at(p) if input != null else ""


func scroll_by(delta: float, dx: float = 0.0) -> void:
	if input != null:
		input.scroll_by(delta, dx)


func has_clip(index: int) -> bool:
	return input.has_clip(index) if input != null else false


func click(id: String) -> void:
	if input != null:
		input.click(id)

func key(code: int) -> bool:
	return input.key(code) if input != null else false


func text_key(code: int, unicode: int) -> bool:
	return input.text_key(code, unicode) if input != null else false


func shortcut(event: InputEventKey) -> bool:
	return input.shortcut(event) if input != null else false


func has_search() -> bool:
	return LeagueView.panel_reading(mode) != ""


func search_right() -> float:
	var pose: Array = LeagueView.pose(mode)
	if pose.is_empty():
		return 0.0
	if not LeagueView.header_primary(mode):
		return 0.0
	return LeagueExtra.primary_right(design_vp(), 140.0, touch)


func search_fold() -> float:
	return 0.0


func search_doors() -> Array:
	if search_layer == null or not search_layer.visible:
		return []
	return search_layer.doors()


func search_row_at(p: Vector2) -> int:
	return search_layer.row_index_at(p) if search_layer != null else -1


func search_owns(p: Vector2) -> bool:
	return search_layer != null and search_layer.owns(p)
