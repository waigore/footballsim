class_name LeagueScreen
extends Control


signal closed
signal match_requested(home: String, away: String, fixture_id: String)
signal season_opened(season: LeagueSeason)

signal club_requested(club_id: String)

signal manager_requested(manager_id: String)

signal entity_requested(page: String, id: String)

signal goal_highlight_requested(fixture_id: String, goal_index: int)

signal wiki_return_requested

signal quit_requested

const MODE_HUB := LeagueModes.MODE_HUB
const MODE_WIZARD := LeagueModes.MODE_WIZARD
const MODE_LOAD := LeagueModes.MODE_LOAD
const MODE_PLACE := LeagueModes.MODE_PLACE
const MODE_TABLE := LeagueModes.MODE_TABLE
const MODE_CALENDAR := LeagueModes.MODE_CALENDAR
const MODE_REPORT := LeagueModes.MODE_REPORT
const MODE_PODIUM := LeagueModes.MODE_PODIUM

const MODE_SYSTEM := LeagueModes.MODE_SYSTEM

const MODE_STATS := LeagueModes.MODE_STATS
const MODE_INTEREST := LeagueModes.MODE_INTEREST
const MODE_INTEREST_NEWS := "interest_news"
const MODE_PULSE := "pulse"
const MODE_PLAYER_INTEREST := LeagueModes.MODE_PLAYER_INTEREST
const MODE_PLAYER_BRIEF := LeagueModes.MODE_PLAYER_BRIEF
const MODE_EUROPE := LeagueModes.MODE_EUROPE
const MODE_EUROPE_STAGE := LeagueModes.MODE_EUROPE_STAGE
const MODE_EUROPE_DRAW := LeagueModes.MODE_EUROPE_DRAW

const MODE_CONMEBOL := LeagueModes.MODE_CONMEBOL
const MODE_CONMEBOL_STAGE := LeagueModes.MODE_CONMEBOL_STAGE
const MODE_AFC := "afc"
const MODE_AFC_STAGE := "afc_stage"

const MODE_CUPS := LeagueModes.MODE_CUPS
const MODE_CUP := LeagueModes.MODE_CUP
const MODE_BRACKET := LeagueModes.MODE_BRACKET
const MODE_CUP_DRAW := LeagueModes.MODE_CUP_DRAW
const MODE_FRIENDLY := "friendly"

const MODE_TRANSFERS := LeagueModes.MODE_TRANSFERS
const MODE_DEAL := LeagueModes.MODE_DEAL
const MODE_WAR := LeagueModes.MODE_WAR
const MODE_NEWS := LeagueModes.MODE_NEWS
const MODE_NEWS_HUB := LeagueModes.MODE_NEWS_HUB
const MODE_NEWS_ARTICLE := LeagueModes.MODE_NEWS_ARTICLE
const MODE_NETWORKS := LeagueModes.MODE_NETWORKS

const MODE_JOBS := LeagueModes.MODE_JOBS
const MODE_JOB := LeagueModes.MODE_JOB
const MODE_JOB_PICK := LeagueModes.MODE_JOB_PICK

const MODE_RULES := LeagueModes.MODE_RULES

const MODE_DETAIL := LeagueModes.MODE_DETAIL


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
var busy_step := ""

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
var status_bar: StatusBar = null
var pinned: LeaguePinned = null
var sheets := LeagueSheets.new()

var deal_id := ""
var war_id := ""
var market_view := ""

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
var poses: LeaguePoses = null
var _last_mode := ""


func _init() -> void:
	poses = LeaguePoses.new(self)
	poses._bind(sheets.pulse, MODE_PULSE, "layout", "draw_chrome", "pulse_layer")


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
	if visible and input != null and input.watch_confirm_open():
		input.watch_confirm.set_mouse(mouse)
	if visible and not touch and body != null and body.content_layer != null \
			and body.content_layer.has_method("set_mouse"):
		body.content_layer.set_mouse(Vector2(mouse.x + body.hscroll, mouse.y + body.scroll))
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
	_stamp_news_type()


func _stamp_news_type() -> void:
	if mode != MODE_NEWS_HUB and mode != MODE_NEWS_ARTICLE:
		return
	var stack: Array = [self]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if not (node is Label) or not (node as Label).visible:
			continue
		var label := node as Label
		if label.text.strip_edges() == "":
			continue
		var role := &""
		if label.has_meta(&"typography_role"):
			role = StringName(str(label.get_meta(&"typography_role")))
		if not UiTypography.has_role(role):
			var px := label.get_theme_font_size("font_size")
			role = UiTypography.role_at(px)
			if role == &"" and px == 16:
				role = &"lead"
			if role == &"" and px < int(UiTypography.FALLBACK_BASE[&"caption"]):
				role = &"caption"
			if role == &"":
				for candidate in UiTypography.ROLES:
					if int(UiTypography.FALLBACK_BASE[candidate]) == px:
						role = candidate
						break
		if not UiTypography.has_role(role):
			continue
		label.set_meta(&"typography_role", role)
		label.add_theme_font_size_override("font_size", UiTypography.size(role))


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


func search_nav() -> bool:
	return has_search()


func search_right() -> float:
	var pose: LeaguePose = poses.of(mode)
	if pose == null or not pose.primary():
		return 0.0
	var vp: Vector2 = design_vp()
	if mode == MODE_WIZARD:
		var view := {"custom_club_count": int(state.wizard.get("custom_club_count", 0))}
		return LeagueExtra.primary_right(vp, LeagueStartSheet.create_width(view, vp), touch)
	return LeagueExtra.primary_right(vp, 140.0, touch)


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
