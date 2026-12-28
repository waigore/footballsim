class_name WikiScreenSync
extends RefCounted


var screen = null
var _box := Rect2()
var _desktop := false


func _init(host: Control) -> void:
	screen = host


func wire_interest() -> void:
	screen.interest.club_at = func(p: Vector2) -> String:
		var own: String = screen.names.at(p)
		if own != "":
			return own
		return screen.body.club_at(p) if screen.body != null else ""
	screen.interest.entity_at = func(p: Vector2) -> Dictionary:
		var found: Dictionary = screen.names.entity_at(p)
		if not found.is_empty():
			return found
		if screen.body != null and screen.body.has_method("entity_at"):
			var body_found: Variant = screen.body.call("entity_at", p)
			if body_found is Dictionary and not (body_found as Dictionary).is_empty():
				return body_found
		var own: String = screen.names.at(p)
		return {"kind": InterestNames.CLUB, "id": own} if own != "" else {}
	screen.interest.season_of = func(): return screen.current_season()
	screen.interest.on_changed = func():
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
		screen.body.queue_redraw()
		screen.queue_redraw()


func on_state_changed(scope: String) -> void:
	if scope == "page" or scope == "season":
		if scope == "page":
			screen.tab_focus = -1
		if screen.state.is_open():
			refresh()
		return
	if scope == "data" and screen.body != null:
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
		var page := str(screen.current().get("page", ""))
		if screen.state.is_open() and page in [WikiModel.TEAM, WikiModel.PLAYER, WikiModel.MANAGER]:
			var saved_scroll: float = screen.body.scroll
			refresh()
			screen.body.scroll_to(saved_scroll)
			return
		screen.queue_redraw()


func refresh() -> void:
	var top: Dictionary = screen.current()
	var page := str(top.get("page", WikiModel.LEAGUE))
	var surface := "wiki:%s" % page
	QueryMeter.begin(surface)
	var mode := ""
	if page == WikiModel.PLAYER:
		mode = Prefs.load_attrs()
	var read_mode: String = mode if mode != "" else "SIMPLIFIED"
	screen.state.page_data = WikiModel.page(page, str(top.get("id", "")), read_mode)
	relayout(false)
	if screen.body != null:
		screen.body.followed = WikiInterest.followed_set(screen.current_season())
	if screen.chrome != null and screen.is_open():
		WikiHeader.paint(screen)
	screen.queue_redraw()
	QueryMeter.end(surface)


func relayout(keep_scroll: bool) -> void:
	var vp: Vector2 = screen.design_vp()
	var desktop := WikiTabs.desktop(vp)
	var tab := WikiTabs.active_for(screen.state.page_data,
		str(screen.current().get("tab", "")), desktop)
	if desktop and tab != "":
		screen.current()["tab"] = tab
	var view_page: Dictionary = screen.state.page_data.duplicate()
	view_page["blocks"] = WikiTabs.blocks_for(screen.state.page_data, tab)
	var band: Rect2 = WikiHeader.strip_band(vp, screen.touch)
	screen.strip.rebuild(screen.state.page_data, screen.f_bold, band.size.x, band.size.y)
	if screen.body != null:
		var box: Rect2 = WikiHeader.body_for(screen)
		screen.body.touch = screen.touch
		screen.body.position = box.position
		screen.body.size = box.size
		screen.body.set_page(view_page, WikiHeader.compact(screen), keep_scroll)
		_box = box
	_desktop = desktop


func set_tab(tab: String) -> bool:
	if not WikiTabs.desktop(screen.design_vp()):
		return false
	var tabs := WikiTabs.tabs_for(screen.state.page_data)
	if tabs.size() < 2:
		return false
	var known := false
	for raw in tabs:
		if str((raw as Dictionary).get("id", "")) == tab:
			known = true
	if not known:
		return false
	screen.current()["tab"] = tab
	relayout(false)
	screen.queue_redraw()
	return true


func _retarget_tab() -> void:
	var heading := WikiJump.top_heading(screen)
	if heading == "":
		return
	var page_kind := str(screen.current().get("page", ""))
	var tabs := WikiTabs.tabs_for(screen.state.page_data)
	var first := str((tabs[0] as Dictionary).get("id", "")) if not tabs.is_empty() else ""
	screen.current()["tab"] = WikiTabs.section_tab(page_kind, heading, first)


func _cross_breakpoint(desktop: bool) -> void:
	if desktop:
		_retarget_tab()
		relayout(false)
		return
	var heading := WikiJump.top_heading(screen)
	relayout(false)
	_scroll_to_section(heading)


func _scroll_to_section(heading: String) -> void:
	if heading == "" or screen.body == null:
		return
	for raw in WikiJump.sections(screen):
		var row: Dictionary = raw
		if str(row.get("text", "")) == heading:
			screen.body.scroll_to(float(row["y"]))
			return


func apply_squad_columns(state: Dictionary) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.TEAM or screen.state.page_data.is_empty():
		return false
	WikiSquad.refresh(screen.state.page_data, state)
	relayout(true)
	screen.queue_redraw()
	return true


func set_attr_view(mode: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.PLAYER:
		return false
	Prefs.save_attrs(mode)
	refresh()
	return true


func set_dev_view(mode: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.PLAYER:
		return false
	Prefs.save_dev_view(mode)
	refresh()
	return true


func tick(d: float) -> void:
	if screen.interest.tick(d):
		screen.queue_redraw()
	if screen.body != null:
		screen.body.mouse = screen.mouse
		var box: Rect2 = WikiHeader.body_for(screen)
		var desktop := WikiTabs.desktop(screen.design_vp())
		if desktop != _desktop:
			_cross_breakpoint(desktop)
			screen.body.mouse = screen.mouse
		elif not _box.is_equal_approx(box):
			relayout(true)
			screen.body.mouse = screen.mouse
		else:
			screen.body.position = box.position
			screen.body.size = box.size
			screen.body.clamp_scroll()
		var band: Rect2 = WikiHeader.strip_band(screen.design_vp(), screen.touch)
		if screen.strip.stale(screen.page_data, band.size.x, band.size.y):
			screen.strip.rebuild(screen.page_data, screen.f_bold, band.size.x, band.size.y)
	screen.queue_redraw()
