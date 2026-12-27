class_name LeagueScreenKeys
extends LeagueScreenModals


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
