class_name LeagueScreenInput
extends RefCounted


var screen = null
var watch_confirm: LeagueWatchConfirm = null

func _init(host: Control) -> void:
	screen = host
	if screen != null and screen.get("interest") is InterestHold:
		screen.interest.hint_at = func(p: Vector2) -> Dictionary:
			if not screen.touch:
				return {}
			var zone: Dictionary = screen.hints.at(p)
			return zone if bool(zone.get("hold", false)) else {}
	watch_confirm = LeagueWatchConfirm.new()
	watch_confirm.name = "WatchConfirm"
	host.add_child(watch_confirm)


func delete_confirm_open() -> bool:
	return screen.mode == LeagueScreen.MODE_LOAD and screen.delete.is_open()


func overwrite_open() -> bool:
	var flow = screen.get("overwrite")
	return flow != null and flow.is_open()


func market_confirm_open() -> bool:
	var confirm = screen.get("market_confirm")
	return confirm != null and confirm.is_open()


func menu_open() -> bool:
	return str(screen.state.market_menu) != ""


func setup_confirm_open() -> bool:
	var confirm := LeagueSetupSheet.confirm_of(screen)
	return confirm != null and confirm.is_open()


func setup_picker_open() -> bool:
	if screen.mode != "setup":
		return false
	var setup := LeagueSetupSheet.sheet_of(screen)
	return setup != null and setup.picker_open and setup.strip.pick_list() != null


func place_picker_open() -> bool:
	if screen.mode != LeagueModes.MODE_PLACE:
		return false
	return LeaguePicker.active(LeaguePlaceSheet.sheet_of(screen))


func watch_confirm_open() -> bool:
	return watch_confirm != null and watch_confirm.is_open()


func modal() -> bool:
	return LeagueBusy.busy(screen) or delete_confirm_open() or overwrite_open() \
		or market_confirm_open() or setup_confirm_open() or watch_confirm_open() \
		or screen.interest.is_open()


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
	if menu_open():
		var menu_hit: String = screen.body.pinned_hit(p) if screen.body != null else ""
		return menu_hit if menu_hit != "" else MarketMenu.CLOSE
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
	if not (table is LeagueTableView) or table.tab_max <= 0.0:
		return false
	if not table.tab_band.has_point(screen.drag_from) \
			and not table.tab_band.has_point(screen.mouse):
		return false
	var step: float = dx if not is_zero_approx(dx) else delta
	if is_zero_approx(step):
		return false
	var at: float = clampf(table.tab_scroll + step, 0.0, table.tab_max)
	if is_equal_approx(at, table.tab_scroll):
		return true
	table.tab_scroll = at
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


func shortcut(event: InputEventKey) -> bool:
	if modal() or not screen.search.available():
		return false
	if not SearchKeys.wants_focus(event.keycode, modifiers(event), screen.focus.kind != ""):
		return false
	screen.search.focus()
	screen.refresh()
	return true


static func modifiers(event: InputEventKey) -> int:
	var mods := 0
	if event.ctrl_pressed:
		mods |= KEY_MASK_CTRL
	if event.meta_pressed:
		mods |= KEY_MASK_META
	return mods


func _busy_key(code: int) -> void:
	if code == KEY_ESCAPE and not screen.touch:
		LeagueBusy.stop(screen)


func key(code: int) -> bool:
	if LeagueBusy.busy(screen):
		_busy_key(code)
		return true

	if watch_confirm_open():
		watch_confirm.key(code)
		return true

	if overwrite_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.overwrite.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.overwrite.cancel(screen)
		return true

	if setup_confirm_open():
		var setup := LeagueSetupSheet.confirm_of(screen)
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				setup.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				setup.cancel(screen)
		return true

	if setup_picker_open() and LeagueInterestDoors.setup_picker_key(screen, code):
		return true

	if place_picker_open() and LeaguePicker.key(screen, LeaguePlaceSheet.sheet_of(screen), code):
		return true

	if screen.mode == "setup" and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		var setup_back := LeagueSetupSheet.confirm_of(screen)
		if setup_back != null:
			setup_back.ask(screen)
		return true

	if delete_confirm_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.delete.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.delete.cancel(screen)
		return true

	if market_confirm_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.market_confirm.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.market_confirm.cancel(screen)
			KEY_TAB:
				if screen.overlay != null and screen.overlay.market_confirm != null:
					screen.overlay.market_confirm.toggle_focus()
		return true
	if menu_open():
		if code == KEY_ESCAPE or code == KEY_BACKSPACE:
			screen.state.market_menu = ""
			screen.refresh()
			return true

	if screen.interest.is_open() and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		screen.interest.close()
		screen.refresh()
		return true
	if screen.search.focused and screen.search.field_shown():
		if SearchKeys.ladder(screen.search, code):
			screen.refresh()
			return true
		if SearchKeys.key(screen.search, code):
			screen.refresh()
			return true
		if code in SearchKeys.field_keys():
			return true
		return false
	if SearchKeys.ladder(screen.search, code):
		screen.refresh()
		return true
	return LeagueDoors.key(screen, code)


func text_key(code: int, unicode: int) -> bool:
	if LeagueBusy.busy(screen):
		_busy_key(code)
		return true
	if overwrite_open():
		return true
	if watch_confirm_open():
		return false
	if delete_confirm_open() or screen.interest.is_open() or setup_confirm_open():
		return false
	if setup_picker_open() and code in [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_HOME, KEY_END,
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return LeagueInterestDoors.setup_picker_key(screen, code)
	if place_picker_open() and code in [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_HOME, KEY_END,
			KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
		return LeaguePicker.key(screen, LeaguePlaceSheet.sheet_of(screen), code)
	if screen.mode == "setup" and not screen.search.focused:
		var setup := LeagueSetupSheet.sheet_of(screen)
		if setup == null or not setup.type_key(code, unicode):
			return false
		screen.refresh()
		return true
	if not screen.search.focused:
		return LeagueDoors.text_key(screen, code, unicode)
	if not screen.search.field_shown():
		return false
	if unicode > 0:
		var typed: bool = SearchKeys.unicode(screen.search, unicode)
		screen.refresh()
		return typed
	if code == KEY_BACKSPACE:
		var cut: bool = SearchKeys.code(screen.search, KEY_BACKSPACE)
		screen.refresh()
		return cut
	return false
