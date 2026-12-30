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
			if screen.radar_picker != null:
				screen.radar_picker.close()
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
		screen.bar_values = _bar_values()
		sync_bar()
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
	screen.state.page_data = WikiModel.page(page, str(top.get("id", "")), read_mode,
		screen.radar)
	_apply_saved_sorts()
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
	view_page["blocks"] = WikiStatBlock.inject(
		WikiTabs.blocks_for(screen.state.page_data, tab), screen)
	var band: Rect2 = WikiHeader.strip_band(vp, screen.touch)
	screen.strip.rebuild(screen.state.page_data, screen.f_bold, band.size.x, band.size.y)
	if screen.body != null:
		var box: Rect2 = WikiHeader.body_for(screen)
		screen.body.touch = screen.touch
		screen.body.position = box.position
		screen.body.size = box.size
		screen.body.open_slot = str(screen.state.open_bar)
		screen.body.open_stat = str(screen.state.stat_expanded.get("metric", ""))
		screen.body.set_page(view_page, WikiHeader.compact(screen), keep_scroll)
		_refresh_bar()
		box = WikiHeader.body_for(screen)
		screen.body.position = box.position
		screen.body.size = box.size
		_box = box
		screen.body.clamp_scroll()
	else:
		_refresh_bar()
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
	screen.state.open_bar = ""
	screen.state.stat_expanded = {}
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
	_apply_saved_sorts()
	relayout(true)
	screen.queue_redraw()
	return true


func set_table_sort(rest: String) -> bool:
	var cut := rest.find(":")
	if cut <= 0:
		return false
	var table_id := rest.substr(0, cut)
	var col_id := rest.substr(cut + 1)
	if col_id == "":
		return false
	var blocks: Array = screen.state.page_data.get("blocks", [])
	var sorts := Prefs.load_table_sorts()
	var choice := WikiTableSort.next(sorts, blocks, table_id, col_id)
	if choice.is_empty():
		return false
	sorts[table_id] = choice
	Prefs.save_table_sorts(sorts)
	WikiTableSort.apply_blocks(blocks, sorts)
	relayout(true)
	screen.queue_redraw()
	return true


func _apply_saved_sorts() -> void:
	var blocks: Array = screen.state.page_data.get("blocks", [])
	WikiTableSort.apply_blocks(blocks, Prefs.load_table_sorts())


func _bar_values() -> Array:
	var season = screen.current_season()
	var ctx: Dictionary = StatusContext.season_context(season) if season != null else {}
	if not ctx.is_empty():
		return [true, str(ctx.get("name", "")), str(ctx.get("season_label", "")),
			str(ctx.get("date", ""))]
	if LeagueLedger.bound():
		var save := LeagueSave.current
		if save != null:
			return [true, save.name(), save.season_label(), save.current_date()]
		return [false, "", "", ""]
	return [false, "", "", StatusContext.snapshot_date()]


func _mark_tip_target(kinds: Dictionary, target: Dictionary) -> void:
	match str(target.get("page", "")):
		WikiModel.TEAM:
			kinds["clubs"] = true
		WikiModel.PLAYER:
			kinds["players"] = true


func _tip_flags(top: Dictionary) -> Dictionary:
	var kinds := {"clubs": false, "players": false}
	match str(top.get("page", "")):
		WikiModel.TEAM:
			kinds["clubs"] = true
		WikiModel.PLAYER:
			kinds["players"] = true
	for raw in screen.state.page_data.get("blocks", []):
		var block: Dictionary = raw
		var kind := str(block.get("k", ""))
		if kind == "chips":
			for chip in block.get("items", []):
				_mark_tip_target(kinds, (chip as Dictionary).get("target", {}))
		elif kind == "table":
			var block_cell := int(block.get("club_cell", -1))
			for row in block.get("rows", []):
				var item: Dictionary = row
				var idx := int(item.get("club_cell", block_cell))
				if idx < 0 or idx >= (item.get("cells", []) as Array).size():
					continue
				_mark_tip_target(kinds, item.get("target", {}))
	return kinds


func _refresh_bar() -> void:
	screen.bar_values = _bar_values()
	if bool(screen.bar_values[0]):
		var kinds := _tip_flags(screen.current())
		var tips: Array = FollowTip.wording(bool(kinds["clubs"]), bool(kinds["players"]),
			bool(screen.touch))
		screen.bar_tip_full = str(tips[0])
		screen.bar_tip_short = str(tips[1])
	else:
		screen.bar_tip_full = ""
		screen.bar_tip_short = ""
	sync_bar()


func sync_bar() -> void:
	if screen == null or screen.status_bar == null:
		return
	var vp: Vector2 = screen.design_vp()
	var margins: Vector4 = DisplayCaps.safe_area_margins(vp)
	var values: Array = screen.bar_values
	screen.status_bar.present(bool(values[0]), str(values[1]), str(values[2]),
		str(values[3]), str(screen.bar_tip_full), str(screen.bar_tip_short), vp, margins,
		false, WikiHeader.page_column(vp))


func set_attr_view(mode: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.PLAYER:
		return false
	Prefs.save_attrs(mode)
	apply_radar()
	return true


func set_radar(action: String) -> bool:
	if str(screen.current().get("page", "")) != WikiModel.PLAYER:
		return false
	match action:
		"FACE":
			screen.radar.mode = WikiRadarState.FACE
		"GROUPS":
			screen.radar.mode = WikiRadarState.GROUPS
		"SQUAD":
			screen.radar.squad = not screen.radar.squad
		"LEAGUE":
			screen.radar.league = not screen.radar.league
		"COMPARE":
			return _open_radar_picker()
		"COMPARE_CLEAR":
			screen.radar.compare_id = ""
		_:
			return false
	apply_radar()
	return true


func set_radar_compare(player_id: String) -> bool:
	if str(screen.current().get("page", "")) != WikiModel.PLAYER:
		return false
	screen.radar.compare_id = player_id
	if screen.radar_picker != null:
		screen.radar_picker.close()
	apply_radar()
	return true


func apply_radar() -> void:
	var saved: float = screen.body.scroll if screen.body != null else 0.0
	refresh()
	if screen.body != null:
		screen.body.scroll_to(saved)
	screen.queue_redraw()


func _open_radar_picker() -> bool:
	if screen.radar_picker == null:
		return false
	screen.radar_picker.open(screen, str(screen.current().get("id", "")))
	screen.queue_redraw()
	return true


func set_bar(action: String) -> bool:
	var page := str(screen.current().get("page", ""))
	if page != WikiModel.TEAM and page != WikiModel.MANAGER:
		return false
	var slot := ""
	var verb := action
	if action != "close":
		var cut := action.find(":")
		if cut <= 0:
			return false
		verb = action.substr(0, cut)
		slot = action.substr(cut + 1)
		if slot == "" or (verb != "toggle" and verb != "close"):
			return false
	if verb == "toggle":
		screen.state.open_bar = "" if str(screen.state.open_bar) == slot else slot
	else:
		screen.state.open_bar = ""
	screen.state.stat_expanded = {}
	relayout(true)
	if verb == "toggle" and str(screen.state.open_bar) == slot and screen.body != null:
		for raw in screen.body.rows():
			var row: Dictionary = raw
			if str(row.get("k", "")) != "drawer" or str(row.get("slot_key", "")) != slot:
				continue
			var rect: Rect2 = row["rect"]
			var bottom: float = screen.body.scroll + screen.body.size.y
			if rect.end.y > bottom:
				screen.body.scroll_to(screen.body.scroll + rect.end.y - bottom)
			break
	screen.queue_redraw()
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
	sync_bar()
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
