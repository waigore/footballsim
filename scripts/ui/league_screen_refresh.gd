class_name LeagueScreenRefresh
extends RefCounted


const NO_BAR_MODES := [LeagueScreen.MODE_WIZARD, LeagueScreen.MODE_LOAD,
	LeagueScreen.MODE_PLACE]


var screen = null


func _init(host: Control) -> void:
	screen = host


func _bar_allowed() -> bool:
	if screen.season == null or screen.season.save == null:
		return false
	return not NO_BAR_MODES.has(screen.mode)


func _bar_context() -> Dictionary:
	if screen.season == null or screen.season.save == null:
		return {}
	return LeagueSeasonState.context(screen.season)


func _header_shows(bar: Dictionary) -> bool:
	var caption := LeagueExtra.caption_seen
	if caption == "" or bar.is_empty():
		return false
	var day := FixtureCalendar.day_label(str(bar.get("date", "")))
	if day != "" and caption.contains(day):
		return true
	var season := str(bar.get("season_label", ""))
	return season != "" and caption.contains(season)


func _sync_bar(bar: Dictionary, vp: Vector2, header_shows: bool) -> bool:
	if screen.status_bar == null:
		return false
	var margins: Vector4 = DisplayCaps.safe_area_margins(vp)
	if not _bar_allowed() or bar.is_empty():
		screen.status_bar.present(false, "", "", "", "", "", vp, margins, false)
		return false
	var tips: Array = FollowTip.for_names(screen.rows_names, bool(screen.touch))
	if screen.mode == LeagueSetupSheet.MODE:
		tips = ["", ""]
	screen.status_bar.present(true, str(bar.get("name", "")),
		str(bar.get("season_label", "")), str(bar.get("date", "")), str(tips[0]),
		str(tips[1]), vp, margins, header_shows)
	return screen.status_bar.shown()


func bottom_bar(items: Array, view: Dictionary = {}, vp: Vector2 = Vector2.ZERO) -> float:
	var safe: float = DisplayCaps.safe_bottom(vp)
	var usable: float = ChromeRhythm.usable_bottom(vp, safe)
	var shown := bool(view.get("bar_shown", true))
	var content: float = StatusBarLayout.content_bottom(vp, safe, UiTheme.medium(), shown)
	var reserved := usable - content
	if screen.mode == LeagueScreen.MODE_TABLE:
		var touch := bool(screen.touch)
		var notice := str(view.get("notice", ""))
		if notice != "":
			return LeagueTableChrome.notice_reserve(notice, UiTheme.medium(), vp, touch,
				shown)
		reserved += LeagueTableLayout.mode_row_h(touch) + ChromeRhythm.CLEAR
		if not LeagueTableChrome.narrow(vp):
			reserved += LeagueTableChrome.legend_height() + ChromeRhythm.CLEAR
		return reserved
	if screen.mode == LeagueScreen.MODE_PODIUM:
		reserved += LeaguePodiumSheet.bar_height(bool(screen.touch)) + ChromeRhythm.CLEAR
		return reserved
	return reserved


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
	LeagueExtra.caption_seen = ""
	view["bar_shown"] = true
	paint(vp, view, false)
	var bar: Dictionary = _bar_context()
	var header_shows := _header_shows(bar)
	view["bar_shown"] = _sync_bar(bar, vp, header_shows)
	var items: Array = pose.layout_items(vp, view)
	screen.sheets.start.create_list = items


	var can_back: bool = LeagueDoors.can_back(screen)
	for item in items:
		if str(item.get("id", "")) == "back":
			item["disabled"] = not can_back
	LeagueBusy.mark(screen, items)
	var body_top := LeagueBody.TOP
	if screen.mode == LeagueScreen.MODE_TABLE:
		body_top = LeagueTableChrome.header_h(vp)
	elif screen.mode == LeagueScreen.MODE_CALENDAR:
		body_top = LeagueCalendarView.body_top(view)
	elif screen.mode == LeagueScreen.MODE_CUPS:
		body_top = LeagueCupsSheet.body_top()
	var content: Array = screen.body.set_sheet(items, vp, screen.mode != screen._last_mode,
		bottom_bar(items, view, vp), body_top)
	if screen.mode == LeagueScreen.MODE_STATS:
		screen.sheets.stats.apply_focus_scroll(screen)
	screen.body.cue = pose.cue()
	screen.body.layout_cue()
	var fonts: Dictionary = UiChrome.fonts()
	var layer: Control = pose.layer_control()
	screen.body.attach_layer(layer)
	if layer is PlanRowStrip:
		(layer as PlanRowStrip).settle(content)
	elif layer is CupList:
		(layer as CupList).settle(content)
	if owned.has_method("settle") and layer != null:
		Callable(owned, "settle").call(content, vp)
	_add_layer_doors(screen, layer)
	screen.pinned.fonts = fonts
	screen.pinned.cache = screen.sheets.hub.cache
	screen.pinned.size = vp
	screen.pinned.strip.settle(screen.body.pinned, vp)
	_sync_list(screen, items, _floor_open(screen, view))
	screen.body.scroll_locked = screen.pinned.list_open()
	screen.body.frozen = screen.delete_confirm_open() or LeagueBusy.busy(screen)
	screen.panel.active = pose.reading()
	_sync_panel_flags()


	if screen.panel.active == "":
		screen.panel.close()
		screen.panel.settle()


	screen.panel.touch = screen.touch
	screen.panel.cups = has_cups(screen)
	screen.overlay.active_pose = screen.panel.active
	screen.overlay.ui_scale = screen.ui_scale


	screen.focus.sync(screen)
	_sync_reason_layer(screen, vp)
	screen._last_mode = screen.mode
	screen.overlay.queue_redraw()
	_sync_bar(bar, vp, header_shows)
	paint(vp, view)
	QueryMeter.end(surface)


func _sync_reason_layer(screen: LeagueScreen, vp: Vector2) -> void:
	var reason_layer = screen.get_meta("reason_layer", null)
	if reason_layer != null and reason_layer.has_method("sync"):
		reason_layer.sync(vp)


func _sync_panel_flags() -> void:
	LeagueNewsBadge.apply(screen)
	var save: LeagueSave = screen.season.save if screen.season != null else null
	screen.panel.europe_on = LeagueEurope.runs(save)
	screen.panel.conmebol_on = LeagueConmebol.runs(save)
	screen.panel.afc_on = LeagueAfc.runs(save)


static func _floor_open(screen: LeagueScreen, view: Dictionary) -> String:
	if screen.mode == LeagueScreen.MODE_WIZARD or screen.mode == LeagueScreen.MODE_DETAIL:
		return str(view.get("floor_open", ""))
	return ""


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


func paint(vp: Vector2, view: Dictionary, settle_search: bool = true) -> void:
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
	if settle_search:
		screen.search.settle()


static func _reserve_search(screen: LeagueScreen) -> void:
	if screen.has_search():
		LeagueExtra.reserve(Callable(screen.search, "lanes"))
	else:
		LeagueExtra.release()
