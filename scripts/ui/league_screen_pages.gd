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
	LeaguePlaceDoors.refresh_count(screen)
	screen.visible = true
	screen.refresh()


func open_load() -> void:
	screen.mode = LeagueScreen.MODE_LOAD
	screen.delete.clear()
	screen.nav.clear()
	screen.state.load_from = "menu"
	screen.state.load_error = ""
	screen.state.saves = LeagueSaveCatalog.list()
	screen.visible = true
	screen.refresh()

func reset_hub_state() -> void:
	screen.delete.clear()
	screen.state.report = {}
	screen.state.roundup = []
	screen.state.report_back = screen.MODE_HUB
	LeagueReportActions.reset(screen)
	screen.nav.clear()


func land_hub() -> void:
	if screen.season == null:
		return
	screen.mode = screen.MODE_HUB
	reset_hub_state()
	var date := ""
	if screen.season.save != null:
		date = str(screen.season.save.current_date())
	LeagueHubFilters.sync(screen.state, date)
	screen.state.month = LeagueMonth.state_month(screen.season, screen.state.month)
	screen.refresh()


func open_season(target: LeagueSeason, show_podium: bool = false) -> void:
	screen.season = target
	reset_hub_state()
	LeagueHubFilters.reset(screen.state)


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


func bottom_bar(items: Array, view: Dictionary = {}, vp: Vector2 = Vector2.ZERO) -> float:
	if screen.mode == LeagueScreen.MODE_TABLE or screen.mode == LeagueScreen.MODE_PODIUM:
		var bar := LeagueChrome.BAR_H
		if screen.mode == LeagueScreen.MODE_TABLE:
			bar = maxf(bar, LeagueTableChrome.notice_reserve(str(view.get("notice", "")),
				UiTheme.medium(), vp))
		return bar
	return 0.0


static func has_cups(screen: LeagueScreen) -> bool:
	if screen.season == null or screen.season.save == null:
		return false
	return not LeagueCupActive.ids(screen.season.save).is_empty()


func refresh() -> void:
	var surface := "league:%s" % str(screen.mode)
	QueryMeter.begin(surface)
	var vp: Vector2 = screen.design_vp()
	var previous_mode := str(screen._last_mode)
	var view: Dictionary = LeagueView.build(screen)
	if previous_mode == "interest_news" and screen.mode != "interest_news" \
			and screen.season != null and screen.season.save != null:
		LeagueInterestEvent.mark_viewed(screen.season.save,
			screen.season.save.current_date())

	if screen.mode != LeagueScreen.MODE_LOAD:
		screen.delete.clear()
	var pose: LeaguePose = screen.poses.of(screen.mode)
	if screen.body == null or pose == null:
		QueryMeter.end(surface)
		return
	var owned: RefCounted = pose.sheet
	screen.rows_hints = owned.hints
	screen.rows_names = owned.get("names") if owned.get("names") is InterestNames else null
	screen.interest.vp = vp
	if screen.mode != screen._last_mode:
		screen.interest.close()
	var items: Array = pose.layout_items(vp, view)
	screen.sheets.start.create_list = items


	var can_back: bool = LeagueDoors.can_back(screen)
	for item in items:
		if str(item.get("id", "")) == "back":
			item["disabled"] = not can_back
	LeagueBusy.mark(screen, items)
	var content: Array = screen.body.set_sheet(items, vp, screen.mode != screen._last_mode,
		bottom_bar(items, view, vp))
	screen.body.cue = pose.cue()
	screen.body.layout_cue()
	var fonts: Dictionary = UiChrome.fonts()
	var layer: Control = pose.layer_control()
	if layer is PlanRowStrip:
		(layer as PlanRowStrip).settle(content)
	elif layer is CupList:
		(layer as CupList).settle(content)
	if owned.has_method("settle") and layer != null:
		Callable(owned, "settle").call(content, vp)
	_add_layer_doors(screen, layer)
	screen.body.attach_layer(layer)
	screen.pinned.fonts = fonts
	screen.pinned.cache = screen.sheets.hub.cache
	screen.pinned.size = vp
	screen.pinned.strip.settle(screen.body.pinned, vp)
	_sync_list(screen, items,
		str(view.get("floor_open", "")) if screen.mode == LeagueScreen.MODE_WIZARD else "")
	screen.body.scroll_locked = screen.pinned.list_open()
	screen.body.frozen = screen.delete_confirm_open() or LeagueBusy.busy(screen)
	screen.panel.active = pose.reading()
	var save: LeagueSave = screen.season.save if screen.season != null else null
	screen.panel.europe_on = LeagueEurope.runs(save)
	screen.panel.conmebol_on = LeagueConmebol.runs(save)
	screen.panel.afc_on = LeagueAfc.runs(save)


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
	var doors: Array = EntityLabel.club_doors(zones)
	if screen.touch:
		doors = NameTapFit.fit(doors, screen.body.content)
	screen.body.add_doors(doors)


func paint(vp: Vector2, view: Dictionary) -> void:
	var chrome: LeagueChromeView = screen.chrome_view
	if chrome == null or vp.x <= 1.0 or vp.y <= 1.0:
		return
	chrome.size = vp
	chrome.begin()
	chrome.rect(Rect2(Vector2.ZERO, vp), Color(0.008, 0.014, 0.018, 0.94))
	var pose: LeaguePose = screen.poses.of(screen.mode)
	if pose == null:
		chrome.end()
		return
	var fonts: Dictionary = UiChrome.fonts()
	screen.hints.clear()
	_reserve_search(screen)
	pose.paint_chrome(chrome, vp, fonts, view, screen.hints)
	LeagueExtra.release()
	chrome.end()
	screen.search.settle()


static func _reserve_search(screen: LeagueScreen) -> void:
	if screen.has_search():
		LeagueExtra.reserve(Callable(screen.search, "lanes"))
	else:
		LeagueExtra.release()