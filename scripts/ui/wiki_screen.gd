class_name WikiScreen
extends Control


signal closed()


signal interest_toggled(club_id: String)

var ui_scale := 1.0
var touch := false
var mouse := Vector2(-1000, -1000)


var holding := false
var drag_from := Vector2(-10000, -10000)
var buttons: Array = []
var body: WikiBody = null


var hints := DateHints.new()
var rows_hints: DateHints = null
var tooltip: DateOverlay = null


var names := InterestNames.new()

var interest := InterestHold.new()

var menu_layer: InterestLayer = null

var state := WikiUiState.new()
var season: LeagueSeason = null
var strip := WikiPageStrip.new()
var input: WikiScreenInput = null
var sync: WikiScreenSync = null

var search := SearchFocus.new()
var search_layer: SearchOverlay = null

var nav: WikiNav:
	get:
		return state.nav

var stack: Array:
	get:
		return state.stack()
	set(value):
		state.nav.entries = value

var page_data: Dictionary:
	get:
		return state.page_data
	set(value):
		state.page_data = value

var f_bold: FontFile
var f_med: FontFile
var f_body: FontFile

var chrome: WikiChromeView = null

var ffp_clear: WikiFfpClear = null
var confirm: ConfirmSheet = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	f_bold = UiTheme.bold()
	f_med = UiTheme.medium()
	f_body = UiTheme.body()
	chrome = WikiChromeView.new()
	chrome.name = "Chrome"
	add_child(chrome)
	body = WikiBody.new()
	body.name = "Body"
	body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(body)
	rows_hints = body.hints
	tooltip = DateOverlay.attach(self, body, true)
	sync = WikiScreenSync.new(self)
	input = WikiScreenInput.new(self)
	search_layer = SearchOverlay.new()
	search_layer.name = "Search"
	add_child(search_layer)
	if chrome != null:
		move_child(search_layer, chrome.get_index() + 1)
	search.bind(self)
	search.attach(search_layer)
	search.on_refresh = func() -> void:
		queue_redraw()
		if is_open() and search_layer != null:
			search.settle()
	search.on_pick = func(hit: Dictionary) -> bool:
		return _search_pick(hit)
	state.changed.connect(_on_state_changed)
	sync.wire_interest()
	menu_layer = InterestLayer.new()
	menu_layer.hold = interest
	menu_layer.screen = self
	add_child(menu_layer)
	confirm = ConfirmSheet.new()
	confirm.name = "FfpConfirm"
	add_child(confirm)
	ffp_clear = WikiFfpClear.new()
	ffp_clear.bind(confirm, self)


func bind_season(target: LeagueSeason) -> void:
	if season == target:
		return
	season = target
	if state.is_open() and sync != null:
		sync.refresh()


func current_season():
	return season if season != null else LeagueSeason.active


func open(page: String = WikiModel.LEAGUE, id: String = "") -> void:
	state.open(page, id)

func push(page: String, id: String) -> void:
	state.push(page, id)

func back() -> void:
	if not state.back():
		close()
		return

func close() -> void:
	state.close()
	strip.clear()
	closed.emit()

func current() -> Dictionary:
	return state.current()

func is_open() -> bool:
	return state.is_open()

func crumb_pages() -> Array:
	return state.crumb_pages()

func _on_state_changed(scope: String) -> void:
	if sync != null:
		sync.on_state_changed(scope)


func has_search() -> bool:
	return state.is_open()


func search_right() -> float:
	return WikiSearch.right(self)


func _search_pick(hit: Dictionary) -> bool:
	return WikiSearch.pick(self, hit)

func click(id: String) -> void:
	if input != null:
		input.click(id)


func tap(p: Vector2) -> bool:
	return input.tap(p) if input != null else false


func scroll_by(delta: float, dx: float = 0.0) -> void:
	if input != null:
		input.scroll_by(delta, dx)


func key(code: int) -> bool:
	return input.key(code) if input != null else false


func button_at(p: Vector2) -> String:
	return input.button_at(p) if input != null else ""


func design_vp() -> Vector2:
	return get_viewport().get_visible_rect().size / maxf(ui_scale, 0.001)

func is_compact() -> bool:
	return HudLayout.is_compact(design_vp())


func body_rect(vp: Vector2) -> Rect2:
	return WikiHeader.body_rect(vp, is_compact(), touch, not strip.chips.is_empty())


func refresh_chrome() -> void:
	if chrome != null and is_open():
		WikiHeader.paint(self)


func _add(id: String, r: Rect2) -> void:
	buttons.append({"id": id, "rect": r})

func _process(d: float) -> void:
	if sync != null:
		sync.tick(d)
	if ffp_clear != null and ffp_clear.is_open():
		ffp_clear.sync()
	refresh_chrome()
