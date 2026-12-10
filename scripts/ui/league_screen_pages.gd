class_name LeagueScreenPages
extends RefCounted


var screen = null

func _init(host: Control) -> void:
	screen = host


func open_wizard() -> void:
	screen.mode = LeagueScreen.MODE_WIZARD
	screen.delete.clear()
	screen.nav.clear()
	screen.state.open_wizard(LeagueEurope.available(), LeagueConmebol.available())
	screen.visible = true
	screen.refresh()

func open_load() -> void:
	screen.mode = LeagueScreen.MODE_LOAD
	screen.delete.clear()
	screen.nav.clear()
	screen.state.load_from = "menu"
	screen.state.saves = LeagueSaveCatalog.list()
	screen.visible = true
	screen.refresh()

func open_season(target: LeagueSeason, show_podium: bool = false) -> void:
	screen.season = target
	screen.delete.clear()
	LeagueReportActions.reset(screen)
	LeagueHubFilters.reset(screen.state)


	screen.nav.clear()
	screen.season_opened.emit(target)
	if show_podium or (target != null and str(target.state().get("status", "")) == "complete"):
		screen.mode = LeagueScreen.MODE_PODIUM
	else:
		screen.mode = LeagueScreen.MODE_HUB
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.visible = true
	screen.refresh()

func show_report(fixture_id: String) -> void:
	if screen.season == null:
		return
	push_page()
	screen.state.report = screen.season.report(fixture_id)
	screen.state.roundup = []
	screen.mode = LeagueScreen.MODE_REPORT
	screen.refresh()

func show_roundup(reports: Array) -> void:
	push_page()
	screen.state.report = {}
	LeagueReportActions.reset(screen)
	screen.state.roundup = reports
	screen.mode = LeagueScreen.MODE_REPORT
	screen.refresh()


func push_page() -> void:
	screen.nav.push(LeagueNavStack.snapshot(screen))

func close() -> void:
	screen.visible = false
	screen.mode = LeagueScreen.MODE_HUB
	screen.delete.clear()

	screen.focus.blur()

	screen.nav.clear()
	screen.closed.emit()


func open_save(slug: String) -> void:
	LeagueSaveDoors.open_save(screen, slug)


func bottom_bar(items: Array) -> float:
	if screen.mode == LeagueScreen.MODE_TABLE:
		return LeagueChrome.BAR_H
	return 0.0


static func has_cups(screen: LeagueScreen) -> bool:
	if screen.season == null or screen.season.save == null:
		return false
	return not LeagueCup.active_ids(screen.season.save).is_empty()


func sheet(pose: Array) -> RefCounted:
	match str(pose[0]):
		"start":
			return screen.start
		"load":
			return screen.load_sheet
		"book":
			return screen.book
		"system":
			return screen.system
		"stats":
			return screen.sheet_stats
		"interest":
			return screen.sheet_interest
		"player_interest":
			return screen.sheet_player_interest
		"player_brief":
			return screen.sheet_player_brief
		"europe":
			return screen.sheet_europe
		"conmebol":
			return screen.sheet_conmebol
		"europe_stage":
			return screen.sheet_europe_stage
		"europe_draw":
			return screen.sheet_europe_draw
		"cups":
			return screen.sheet_cups
		"cup":
			return screen.sheet_cup
		"bracket":
			return screen.sheet_bracket
		"draw":
			return screen.sheet_cup_draw
		"transfers":
			return screen.sheet_transfers
		"deal":
			return screen.sheet_deal
		"war":
			return screen.sheet_war
		"news":
			return screen.sheet_news
		"jobs":
			return screen.sheet_jobs
		"job":
			return screen.sheet_job
		"job_pick":
			return screen.sheet_job_pick
		"rules":
			return screen.sheet_rules
	return screen.hub


func refresh() -> void:
	var surface := "league:%s" % str(screen.mode)
	QueryMeter.begin(surface)
	var vp: Vector2 = screen.design_vp()
	var view: Dictionary = LeagueView.build(screen)

	if screen.mode != LeagueScreen.MODE_LOAD:
		screen.delete.clear()
	var pose: Array = LeagueView.pose(screen.mode)
	if screen.body == null or pose.is_empty():
		QueryMeter.end(surface)
		return
	var owned: RefCounted = sheet(pose)
	screen.rows_hints = owned.hints
	screen.rows_names = owned.get("names") if owned.get("names") is InterestNames else null
	screen.interest.vp = vp
	if screen.mode != screen._last_mode:
		screen.interest.close()
	var items: Array = Callable(owned, str(pose[1])).call(vp, view)
	screen.start.create_list = items


	var can_back: bool = LeagueDoors.can_back(screen)
	for item in items:
		if str(item.get("id", "")) == "back":
			item["disabled"] = not can_back
	LeagueBusy.mark(screen, items)
	var content: Array = screen.body.set_sheet(items, vp, screen.mode != screen._last_mode, bottom_bar(items))
	screen.body.cue = LeagueView.scroll_cue(screen.mode)
	screen.body.layout_cue()
	var fonts: Dictionary = UiChrome.fonts()
	var layer := _layer(owned, pose)
	if layer is PlanRowStrip:
		(layer as PlanRowStrip).settle(content)
	elif layer is CupList:
		(layer as CupList).settle(content)
	if owned.has_method("settle") and layer != null:
		Callable(owned, "settle").call(content, vp)
	_add_layer_doors(screen, layer)
	screen.body.attach_layer(layer)
	screen.pinned.fonts = fonts
	screen.pinned.cache = screen.hub.cache
	screen.pinned.size = vp
	screen.pinned.strip.settle(screen.body.pinned, vp)
	_sync_list(screen, items,
		str(view.get("floor_open", "")) if screen.mode == LeagueScreen.MODE_WIZARD else "")
	screen.body.scroll_locked = screen.pinned.list_open()
	screen.body.frozen = screen.delete_confirm_open() or LeagueBusy.busy(screen)
	screen.panel.active = LeagueView.panel_reading(screen.mode)
	var save: LeagueSave = screen.season.save if screen.season != null else null
	screen.panel.europe_on = LeagueEurope.runs(save)
	screen.panel.conmebol_on = LeagueConmebol.runs(save)


	if screen.panel.active == "":
		screen.panel.close()
		screen.panel.settle()


	screen.panel.touch = screen.touch
	screen.panel.cups = has_cups(screen)
	screen.overlay.active_pose = screen.panel.active
	screen.overlay.ui_scale = screen.ui_scale


	screen.focus.sync(screen)
	screen._last_mode = screen.mode
	screen.overlay.queue_redraw()
	paint(vp, view)
	QueryMeter.end(surface)


static func _sync_list(screen: LeagueScreen, items: Array, open: String) -> void:
	if open == "":
		screen.pinned.hide_list()
		return
	for item in items:
		if str(item.get("id", "")) == "wlist:" + open:
			screen.pinned.show_list(item, open)
			return
	screen.pinned.hide_list()


static func _add_layer_doors(screen: LeagueScreen, layer: Control) -> void:
	if layer == null or not layer.has_method("name_zones"):
		return
	var zones: Array = layer.call("name_zones")
	if zones.is_empty():
		return
	screen.body.add_doors(EntityLabel.club_doors(zones))


static func _layer(owned: RefCounted, pose: Array) -> Control:
	if pose.size() > 4 and str(pose[4]) != "":
		return Callable(owned, str(pose[4])).call() as Control
	var strip: Variant = owned.get("strip")
	return strip as Control if strip is Control else null


func paint(vp: Vector2, view: Dictionary) -> void:
	var chrome: LeagueChromeView = screen.chrome_view
	if chrome == null or vp.x <= 1.0 or vp.y <= 1.0:
		return
	chrome.size = vp
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.014, 0.018, 0.94))
	var pose: Array = LeagueView.pose(screen.mode)
	if pose.is_empty():
		chrome.end()
		return
	var owned: RefCounted = sheet(pose)
	var fonts: Dictionary = UiChrome.fonts()
	screen.hints.clear()
	_reserve_search(screen)
	Callable(owned, str(pose[3])).call(chrome, vp, fonts, view, screen.hints)
	LeagueExtra.release()
	chrome.end()
	screen.search.settle()


static func _reserve_search(screen: LeagueScreen) -> void:
	if screen.has_search():
		LeagueExtra.reserve(Callable(screen.search, "lanes"))
	else:
		LeagueExtra.release()
