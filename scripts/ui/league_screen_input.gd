class_name LeagueScreenInput
extends LeagueScreenKeys


func _init(host: Control) -> void:
	super(host)
	if screen != null and screen.get("interest") is InterestHold:
		screen.interest.hint_at = func(p: Vector2) -> Dictionary:
			if not screen.touch:
				return {}
			var zone: Dictionary = screen.hints.at(p)
			if not zone.is_empty():
				return zone if bool(zone.get("hold", false)) else {}
			if screen.rows_hints == null or screen.body == null:
				return {}
			if DateOverlay.sheet_list_open(screen):
				return {}
			if not Rect2(screen.body.position, screen.body.size).has_point(p):
				return {}
			var offset := Vector2(screen.body.hscroll, screen.body.scroll)
			var found: Dictionary = screen.rows_hints.at(p + offset)
			return found if bool(found.get("hold", false)) else {}
	watch_confirm = LeagueWatchConfirm.new()
	watch_confirm.name = "WatchConfirm"
	host.add_child(watch_confirm)


func button_at(p: Vector2) -> String:
	if LeagueBusy.busy(screen):
		return LeagueBusy.stop_hit(screen, p)
	if watch_confirm_open():
		return watch_confirm.hit(p)
	if delete_confirm_open():
		return screen.delete.hit(p)
	if overwrite_open():
		return screen.overwrite.hit(p)
	if market_confirm_open():
		return screen.market_confirm.hit(p)
	if setup_confirm_open():
		return LeagueSetupSheet.confirm_of(screen).hit(p)
	if setup_picker_open():
		return LeagueInterestDoors.setup_picker_hit(screen, p)
	if place_picker_open():
		return LeaguePicker.hit(screen, LeaguePlaceSheet.sheet_of(screen), p, "place:")
	if screen.interest.is_open():
		return screen.interest.menu.hit(p, screen.design_vp())
	if screen.search_owns(p):
		var found: String = screen.search_layer.button_at(p)
		return found if found != "" else "search:outside"
	if screen.search.door_shown() and screen.search_layer != null:
		var door: String = screen.search_layer.button_at(p)
		if door != "":
			return door
	var over_panel: String = screen.panel.hit(p, screen.design_vp())
	if over_panel != "":
		return over_panel
	var reason_layer = screen.get_meta("reason_layer", null)
	if reason_layer != null and reason_layer.visible:
		var reason_hit: String = reason_layer.hit(p)
		if reason_hit != "":
			return reason_hit
	if screen.pinned != null and screen.pinned.list_open():
		return screen.pinned.list_hit(p)
	if screen.search.list_open():
		return "search:outside"
	return screen.body.hit(p) if screen.body != null else ""


func scroll_by(delta: float, dx: float = 0.0) -> void:
	if LeagueBusy.busy(screen):
		return
	if watch_confirm_open():
		return
	if delete_confirm_open() or overwrite_open():
		return
	if market_confirm_open():
		return
	if setup_confirm_open():
		return
	if setup_picker_open():
		LeagueInterestDoors.setup_picker_scroll(screen, delta)
		return
	if place_picker_open():
		LeaguePicker.scroll(LeaguePlaceSheet.sheet_of(screen), delta)
		return
	if screen.interest.is_open():
		return
	if screen.search.list_open():
		return
	if screen.pinned != null and screen.pinned.list_open():
		screen.pinned.scroll_list(delta)
		return
	if _hub_strip_scroll(delta, dx):
		return
	if _table_strip_scroll(delta, dx):
		return
	if screen.body != null:
		screen.body.pan_by(Vector2(dx, delta))


func _hub_strip_scroll(delta: float, dx: float) -> bool:
	if screen.mode != LeagueScreen.MODE_HUB:
		return false
	var hub: LeagueSheet = screen.sheets.hub
	var max_scroll: float = hub.filter_max
	if max_scroll <= 0.0:
		return false
	if not hub.filter_band.has_point(screen.drag_from):
		return false
	var step: float = dx if not is_zero_approx(dx) else delta
	if is_zero_approx(step):
		return false
	var at: float = clampf(float(screen.state.hub_scroll) + step, 0.0, max_scroll)
	if is_equal_approx(at, float(screen.state.hub_scroll)):
		return true
	screen.state.hub_scroll = at
	screen.refresh()
	return true


func _table_strip_scroll(delta: float, dx: float) -> bool:
	if screen.mode != LeagueScreen.MODE_TABLE:
		return false
	var table = screen.sheets.book.table
	if not (table is LeagueTableView):
		return false
	var step: float = dx if not is_zero_approx(dx) else delta
	if is_zero_approx(step):
		return false
	var strips: LeagueTableStrips = table.strips
	if strips.group_max > 0.0 and (strips.group_band.has_point(screen.drag_from) \
			or strips.group_band.has_point(screen.mouse)):
		var group_at: float = clampf(strips.group_scroll + step, 0.0, strips.group_max)
		if is_equal_approx(group_at, strips.group_scroll):
			return true
		strips.group_scroll = group_at
		screen.refresh()
		return true
	if strips.tab_max <= 0.0:
		return false
	if not strips.tab_band.has_point(screen.drag_from) \
			and not strips.tab_band.has_point(screen.mouse):
		return false
	var at: float = clampf(strips.tab_scroll + step, 0.0, strips.tab_max)
	if is_equal_approx(at, strips.tab_scroll):
		return true
	strips.tab_scroll = at
	screen.refresh()
	return true


func has_clip(index: int) -> bool:
	return LeagueGoalDoors.has_clip(screen, index)

func click(id: String) -> void:
	if LeagueBusy.busy(screen):
		if id == LeagueBusy.ADVANCE:
			LeagueBusy.stop(screen)
		return
	if screen.mode == LeagueModes.MODE_PLACE and id == LeagueBusy.CREATE:
		LeaguePicker.close(LeaguePlaceSheet.sheet_of(screen))
		screen.refresh()
	if watch_confirm_open():
		watch_confirm.press(id)
		return
	if market_confirm_open():
		match id:
			"market_yes":
				screen.market_confirm.answer(screen)
			"market_no":
				screen.market_confirm.cancel(screen)
			_:
				LeagueDoors.press(screen, id)
		return
	if overwrite_open():
		match id:
			"overwrite_yes":
				screen.overwrite.answer(screen)
			"overwrite_no":
				screen.overwrite.cancel(screen)
		return
	if setup_confirm_open():
		var setup := LeagueSetupSheet.confirm_of(screen)
		match id:
			"setup_yes":
				setup.answer(screen)
			"setup_no":
				setup.cancel(screen)
		return
	if delete_confirm_open():
		LeagueDoors.press(screen, id)
		return
	if screen.interest.click(id):
		return
	if SearchPress.handles(id):
		SearchPress.press(screen.search, id)
		screen.refresh()
		return
	if id == "reason:toggle":
		screen.set_meta("reason_open", not bool(screen.get_meta("reason_open", false)))
		screen.refresh()
		var layer = screen.get_meta("reason_layer", null)
		if layer != null:
			layer.sync(screen.design_vp())
		return
	LeagueDoors.press(screen, id)
