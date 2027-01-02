class_name LeagueHost
extends RefCounted


const LAYER := 32

var game = null
var port: HudPort = null
var menu_port: MenuPort = null
var match_port: MatchPort = null
var layer: CanvasLayer = null
var screen: LeagueScreen = null

var pointer: SheetPointer = null
var season: LeagueSeason = null
var bus: UiBus = null

var watch: LeagueWatch = null


var result: LeagueResult = null

var was_paused := false

func attach(host) -> void:
	game = host
	port = HudPort.new(host)
	menu_port = MenuPort.new(host)
	match_port = MatchPort.new(host)
	bus = UiBus.make()
	bus.data_changed.connect(_on_data_changed)
	watch = LeagueWatch.new(self)
	result = LeagueResult.new(self)

func build() -> void:
	if layer != null or game == null:
		return
	layer = CanvasLayer.new()
	layer.layer = LAYER
	game.add_child(layer)
	screen = LeagueScreen.new()
	screen.bus = bus
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)


	if screen.body != null:
		screen.body.host = self
	screen.closed.connect(_on_closed)
	screen.match_requested.connect(watch.on_match_requested)
	screen.season_opened.connect(_on_season_opened)
	screen.club_requested.connect(_on_club_requested)
	screen.manager_requested.connect(_on_manager_requested)
	screen.entity_requested.connect(_on_entity_requested)
	screen.goal_highlight_requested.connect(watch.on_goal_highlight)
	screen.wiki_return_requested.connect(_on_wiki_return_requested)
	screen.quit_requested.connect(_on_quit_requested)
	pointer = SheetPointer.new(screen)


	pointer.hold = screen.interest
	layer.visible = false


func is_open() -> bool:
	return layer != null and layer.visible and screen != null and screen.is_open()


func is_holding() -> bool:
	return result != null and result.holding

func sync(frame: Transform2D, scale: float, touch: bool) -> void:
	if layer == null:
		return
	layer.transform = frame
	screen.ui_scale = scale
	screen.touch = touch
	screen.refresh()


func open_wizard() -> void:
	if not _activate():
		return
	screen.pages.open_wizard()

func open_load() -> void:
	if not _activate():
		return
	screen.pages.open_load()

func open_save(slug: String) -> void:
	if not _activate():
		return
	screen.pages.open_save(slug)


func show_season(season_in: LeagueSeason, podium: bool = false) -> void:
	if not _activate():
		return
	screen.pages.open_season(season_in, podium)

func close() -> void:
	if screen != null and screen.pages != null and screen.is_open():
		screen.pages.close()

func _activate() -> bool:
	if layer == null:
		build()
	if screen == null or screen.pages == null:
		return false
	was_paused = port.paused()
	port.set_paused(true)
	port.clear_select()
	menu_port.close_menus(true)
	port.set_hud_visible(false)
	port.set_select_visible(false)
	layer.visible = true
	screen.ui_scale = port.chrome_scale()
	screen.touch = port.touch()
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.visible = true
	screen.search.load_prefs()
	screen.refresh()
	return true


func _on_closed() -> void:
	if layer != null:
		layer.visible = false
	if screen != null and screen.season == null:
		season = null
	port.set_paused(true)
	port.set_hud_visible(false)
	menu_port.open_menu()


func _on_club_requested(club_id: String) -> void:
	var wiki = menu_port.wiki()
	if wiki == null:
		return
	wiki.open_page_over_league(WikiModel.TEAM, club_id)


func _on_manager_requested(manager_id: String) -> void:
	var wiki = menu_port.wiki()
	if wiki == null:
		return
	wiki.open_page_over_league(WikiModel.MANAGER, manager_id)


func _on_entity_requested(page: String, id: String) -> void:
	var wiki = menu_port.wiki()
	if wiki == null:
		return
	if wiki.is_showing():
		var top: Dictionary = wiki.screen.current()
		if str(top.get("page", "")) == page and str(top.get("id", "")) == id:
			return
		wiki.screen.push(page, id)
		return
	wiki.open_page_over_league(page, id)


func cover_for_wiki(hidden: bool) -> void:
	if layer == null:
		return
	if hidden:


		if screen != null:
			screen.focus.blur()
		layer.visible = false
		return
	if screen == null:
		return
	port.set_paused(true)
	layer.visible = true
	screen.refresh()


func open_stat_hub_from_wiki(metric: String, scope: String, position: String) -> void:
	if screen == null or layer == null:
		return
	var wiki = menu_port.wiki()
	if wiki == null or wiki.screen == null or not bool(wiki.from_league):
		return
	var top: Dictionary = wiki.screen.current()
	var entity_id := str(top.get("id", ""))
	if entity_id == "":
		return
	if screen.state.stats_return.is_empty():
		screen.state.stats_return = {"mode": screen.mode,
			"nav": screen.nav.entries.duplicate(true)}
	screen.nav.clear()
	screen.mode = LeagueScreen.MODE_STATS
	var entry := StatMetricCatalog.entry(metric)
	var kind := str(entry.get("kind", StatMetrics.kind_of(metric)))
	var filters: Dictionary = screen.state.stats_filter
	var resolved := str(scope)
	if resolved == "" or resolved == StatMetrics.POSITION_LEAGUE:
		resolved = StatMetrics.LEAGUE
	if not StatCohortIndex.SCOPES.has(resolved):
		resolved = StatMetrics.LEAGUE
	var focus_page := str(top.get("page", ""))
	if focus_page != "team" and focus_page != "player":
		focus_page = "player" if kind == StatMetrics.PLAYER else "team"
	var state := LeagueUiState.stats_tab_of(filters, LeagueStatsTabs.EXPLORER)
	var prefix := "player_" if kind == StatMetrics.PLAYER else "club_"
	var family := str(entry.get("hub_family", StatMetrics.family(metric)))
	state["explore_kind"] = "players" if kind == StatMetrics.PLAYER else "clubs"
	state[prefix + "family"] = family
	state[prefix + "metric"] = metric
	if kind == StatMetrics.PLAYER and family == "attributes":
		var group := LeagueStatsExplorerSpec.group_for(metric)
		if group != "":
			state["attr_group"] = group
	state["position"] = "" if position == "all" or kind != StatMetrics.PLAYER else str(position)
	state["scope"] = resolved
	state["scope_id"] = ""
	if resolved != StatMetrics.WORLD:
		state["scope_id"] = StatCohortIndex.shared().scope_id_of(metric, entity_id, resolved)
	state["sort_desc"] = true
	state["page"] = 0
	filters["tab"] = LeagueStatsTabs.EXPLORER
	filters["query"] = ""
	filters["focus"] = {"page": focus_page, "id": entity_id}
	filters["focus_scroll"] = true
	LeagueUiState.stats_project(filters)
	if wiki.layer != null:
		wiki.layer.visible = false
	layer.visible = true
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.ui_scale = scale
	screen.touch = port.touch()
	screen.visible = true
	screen.refresh()


func open_news_from_wiki(kind: String, id: String) -> void:
	if screen == null or layer == null:
		return
	var wiki = menu_port.wiki()
	if wiki == null or wiki.screen == null or not bool(wiki.from_league):
		return
	if id == "" or (kind != "club" and kind != "player" and kind != "competition"):
		return
	if screen.state.news_return.is_empty():
		screen.state.news_return = {"mode": screen.mode,
			"nav": screen.nav.entries.duplicate(true)}
	LeagueNewsFilters.reset(screen.state)
	var filter: Dictionary = screen.state.news_filter as Dictionary
	if kind == "club":
		filter["club_id"] = id
	elif kind == "player":
		filter["player_id"] = id
	else:
		filter["competition_id"] = id
	screen.nav.clear()
	screen.mode = LeagueScreen.MODE_NEWS_HUB
	if wiki.layer != null:
		wiki.layer.visible = false
	layer.visible = true
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.ui_scale = scale
	screen.touch = port.touch()
	screen.visible = true
	LeagueNewsBadge.sync(screen)
	screen.refresh()


func _on_wiki_return_requested() -> void:
	if screen == null:
		return
	if not screen.state.news_return.is_empty():
		var back: Dictionary = screen.state.news_return
		screen.state.news_return = {}
		screen.mode = str(back.get("mode", screen.MODE_HUB))
		screen.nav.entries = (back.get("nav", []) as Array).duplicate(true)
		var wiki = menu_port.wiki()
		if wiki != null and wiki.is_open() and bool(wiki.from_league):
			layer.visible = false
			wiki.reveal_from_stat_hub()
			return
		screen.refresh()
		return
	if screen.state.stats_return.is_empty():
		return
	var back: Dictionary = screen.state.stats_return
	screen.state.stats_return = {}
	screen.state.stats_filter["focus"] = {}
	screen.state.stats_filter["focus_scroll"] = false
	screen.mode = str(back.get("mode", screen.MODE_HUB))
	screen.nav.entries = (back.get("nav", []) as Array).duplicate(true)
	var wiki = menu_port.wiki()
	if wiki != null and wiki.is_open() and bool(wiki.from_league):
		layer.visible = false
		wiki.reveal_from_stat_hub()
		return
	screen.refresh()


func detach_season() -> void:
	if season != null and season.match_recorded.is_connected(_on_recorded):
		season.match_recorded.disconnect(_on_recorded)
	if season != null:
		season.finishing = false
	if result != null:
		result.clear()
	if watch != null:
		watch.clear()
	if screen != null:
		screen.season = null
		screen.state.stats_return = {}
	season = null
	if bus != null:
		bus.unbind_season()
	if LeagueSeason.active != null:
		LeagueSeason.active.close()

func _on_season_opened(opened: LeagueSeason) -> void:
	if season != null and season.match_recorded.is_connected(_on_recorded):
		season.match_recorded.disconnect(_on_recorded)
	season = opened
	if season != null and not season.match_recorded.is_connected(_on_recorded):
		season.match_recorded.connect(_on_recorded)
	bus.bind_season(season)


func _on_data_changed(scope: String) -> void:
	if scope != "season" and scope != "match":
		return
	if layer == null or not layer.visible or screen == null:
		return
	if result != null and result.holding:
		return
	screen.on_season_changed()


func _on_quit_requested() -> void:
	menu_port.ask_quit()


func _on_recorded(report: Dictionary) -> void:
	if screen == null:
		return
	if result.take(report):
		return
	result.reveal()


func handle_input(event: InputEvent, design_point: Vector2) -> bool:
	if is_holding():
		return result.input(event)
	if not is_open() or pointer == null:
		return false
	if pointer.handle(event, design_point):
		return true
	return event is InputEventMouse
