class_name WikiHost
extends RefCounted


const LAYER := 30

var game = null
var port: HudPort = null
var menu_port: MenuPort = null
var bus: UiBus = null
var screen = null
var layer: CanvasLayer = null
var season: LeagueSeason = null

var pointer: SheetPointer = null
var from_select := false


var from_league := false
var was_paused := false

func _init(host) -> void:
	game = host
	port = HudPort.new(host)
	menu_port = MenuPort.new(host)
	bus = UiBus.make()
	bus.data_changed.connect(_on_data_changed)

func build() -> void:
	if layer != null or game == null:
		return
	layer = CanvasLayer.new()
	layer.layer = LAYER
	game.add_child(layer)
	screen = Control.new()
	screen.set_script(load("res://scripts/ui/wiki_screen.gd"))
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(screen)
	screen.closed.connect(_on_screen_closed)
	screen.interest_toggled.connect(_on_interest_toggled)
	screen.player_interest_toggled.connect(_on_player_interest_toggled)
	screen.stat_hub_requested.connect(_on_stat_hub_requested)
	screen.news_requested.connect(_on_news_requested)
	pointer = SheetPointer.new(screen)

	pointer.hold = screen.interest
	layer.visible = false

func is_open() -> bool:
	return screen != null and screen.is_open()


func is_showing() -> bool:
	return is_open() and layer != null and layer.visible


func open_page(page: String, id: String) -> void:
	_open(page, id, port.select_open(), false)


func open_league() -> void:
	open_page(WikiModel.LEAGUE, "")


func open_team(club_id: String) -> void:
	open_page(WikiModel.TEAM, club_id)


func open_player(player_id: String) -> void:
	open_page(WikiModel.PLAYER, player_id)


func open_page_over_league(page: String, id: String) -> void:
	_open(page, id, false, true)

func _open(page: String, id: String, over_select: bool, over_league: bool) -> void:
	if layer == null:
		build()
	reset_pointer()
	from_select = over_select
	from_league = over_league
	was_paused = port.paused()
	port.set_paused(true)
	port.set_hud_visible(false)
	if from_select:
		port.set_select_visible(false)
	if from_league:
		var league = league_host()
		if league != null:
			league.cover_for_wiki(true)
	layer.visible = true
	screen.mouse = Vector2(-1000, -1000)
	screen.touch = port.touch()
	screen.ui_scale = port.chrome_scale()
	screen.stat_hub_available = stat_hub_available()
	screen.news_available = stat_hub_available()
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.visible = true
	bind_season(LeagueSeason.active)
	screen.open(page, id)


func bind_season(target: LeagueSeason) -> void:
	if season == target:
		return
	season = target
	if bus != null:
		bus.bind_season(season)
	if screen != null:
		screen.bind_season(season)


func league_host():
	var menus = menu_port.menus()
	if menus == null or not ("league" in menus):
		return null
	return menus.league


func stat_hub_available() -> bool:
	var league = league_host()
	return from_league and league != null and league.season != null


func _on_stat_hub_requested(metric: String, scope: String, position: String) -> void:
	var league = league_host()
	if league != null and league.has_method("open_stat_hub_from_wiki"):
		league.open_stat_hub_from_wiki(metric, scope, position)


func _on_news_requested(kind: String, id: String) -> void:
	var league = league_host()
	if league != null and league.has_method("open_news_from_wiki"):
		league.open_news_from_wiki(kind, id)


func _on_data_changed(scope: String) -> void:
	if not is_open():
		return
	if scope == "data":
		screen.state.changed.emit("data")
		return
	if scope != "season" and scope != "match":
		return
	screen.state.changed.emit("season")


func _on_interest_toggled(club_id: String) -> void:
	var target = season if season != null else LeagueSeason.active
	if target == null or club_id == "":
		return
	target.set_interest(club_id, not target.record.interest.is_interested(club_id))
	if screen != null:
		screen.queue_redraw()


func _on_player_interest_toggled(player_id: String) -> void:
	var target = season if season != null else LeagueSeason.active
	if target == null or player_id == "":
		return
	target.set_player_interest(player_id,
		not target.record.player_interest.is_starred(player_id))
	if screen != null:
		screen.queue_redraw()


func close() -> void:
	if screen != null:
		screen.close()


func reveal_from_stat_hub() -> void:
	if layer == null or screen == null or not screen.is_open():
		return
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.ui_scale = scale
	screen.touch = port.touch()
	layer.visible = true
	screen.visible = true
	screen.stat_hub_available = stat_hub_available()
	screen.news_available = stat_hub_available()
	screen.queue_redraw()

func _on_screen_closed() -> void:
	if layer != null:
		layer.visible = false
	if from_league:

		from_league = false
		from_select = false
		var league = league_host()
		if league != null:
			league.cover_for_wiki(false)
		return
	if from_select:
		port.set_select_visible(true)
		if "selector" in game and game.selector != null:
			game.selector.visible = true
		port.set_paused(true)
	else:
		port.set_hud_visible(true)
		port.set_paused(was_paused)
	from_select = false

func sync_scale() -> void:
	if layer == null:
		return
	var scale := port.chrome_scale()
	layer.transform = Transform2D.IDENTITY.scaled(Vector2(scale, scale))
	screen.ui_scale = scale
	screen.touch = port.touch()


func handle_input(event: InputEvent) -> void:
	if screen == null or pointer == null:
		return
	if event is InputEventMouseButton and screen.wheel(event):
		return


	var point: Vector2 = _point(event) if event is InputEventMouse else Vector2.ZERO
	pointer.handle(event, point)


func reset_pointer() -> void:
	if pointer != null:
		pointer.reset()

func _point(event: InputEvent) -> Vector2:
	return event.position / maxf(port.chrome_scale(), 0.001)
