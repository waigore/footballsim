class_name WikiScreenInput
extends RefCounted


var screen = null


func _init(host: Control) -> void:
	screen = host


func _flow_open() -> bool:
	if _promote_open():
		return true
	if _radar_picker_open():
		return true
	return screen.ffp_clear != null and screen.ffp_clear.is_open()


func _radar_picker():
	if screen == null:
		return null
	return screen.get("radar_picker")


func _radar_picker_open() -> bool:
	var picker = _radar_picker()
	return picker != null and picker.is_open()


func _promote_open() -> bool:
	var flow = screen.get("promote")
	return flow != null and flow.is_open()


func _picker():
	if screen == null:
		return null
	return screen.get("picker")


func _picker_open() -> bool:
	var picker = _picker()
	return picker != null and picker.is_open()


func _jump():
	if screen == null:
		return null
	return screen.get("jump")


func _jump_open() -> bool:
	var jump = _jump()
	return jump != null and jump.is_open()


func _tab_key(code: int, shift: bool = false) -> bool:
	if not WikiTabs.desktop(screen.design_vp()):
		return false
	var tabs := WikiTabs.tabs_for(screen.page_data)
	if tabs.size() < 2:
		return false
	if code == KEY_TAB:
		if screen.tab_focus < 0:
			screen.tab_focus = tabs.size() - 1 if shift else 0
		else:
			var step: int = -1 if shift else 1
			screen.tab_focus = (screen.tab_focus + step + tabs.size()) % tabs.size()
		screen.queue_redraw()
		return true
	if screen.tab_focus < 0:
		return false
	if code == KEY_LEFT or code == KEY_RIGHT:
		var step: int = 1 if code == KEY_RIGHT else -1
		screen.tab_focus = (screen.tab_focus + step + tabs.size()) % tabs.size()
		screen.queue_redraw()
		return true
	if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_SPACE:
		var index := clampi(screen.tab_focus, 0, tabs.size() - 1)
		screen.sync.set_tab(str((tabs[index] as Dictionary).get("id", "")))
		return true
	if code == KEY_ESCAPE or code == KEY_BACKSPACE:
		screen.tab_focus = -1
		screen.queue_redraw()
		return true
	return false


func button_at(p: Vector2) -> String:
	if _radar_picker_open():
		return _radar_picker().button_at(p)
	if _picker_open():
		return _picker().button_at(p)
	if _jump_open():
		return _jump().button_at(p)
	if _promote_open():
		return screen.promote.hit(p)
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		return screen.ffp_clear.hit(p)
	if layer() != null and layer().owns(p):
		var found: String = layer().button_at(p)
		return found if found != "" else "search:outside"
	for b in screen.buttons:
		if (b["rect"] as Rect2).has_point(p):
			return str(b["id"])
	if search_open():
		return "search:outside"
	return ""


func layer() -> SearchOverlay:
	if screen == null or not ("search_layer" in screen):
		return null
	var found = screen.search_layer
	return found as SearchOverlay if found is SearchOverlay else null


func field() -> SearchFocus:
	if screen == null or not ("search" in screen):
		return null
	var found = screen.search
	return found as SearchFocus if found is SearchFocus else null


func search_open() -> bool:
	var own := field()
	return own != null and own.list_open()


func scroll_by(delta: float, dx: float = 0.0) -> void:
	if _radar_picker_open():
		_radar_picker().scroll_by(delta)
		screen.queue_redraw()
		return
	if _picker_open():
		_picker().scroll_by(delta)
		screen.queue_redraw()
		return
	if _jump_open():
		_jump().scroll_by(delta)
		screen.queue_redraw()
		return
	if _flow_open():
		return
	var band: Rect2 = WikiHeader.strip_band(screen.design_vp(), screen.touch)
	if not is_zero_approx(dx) and absf(dx) >= absf(delta) and screen.strip.overflows() \
			and band.has_point(screen.drag_from):
		if screen.strip.scroll_by(dx):
			screen.queue_redraw()
		return
	if screen.body != null:
		if not is_zero_approx(dx) and absf(dx) > absf(delta) and screen.body.scroll_x_max() > 0.01:
			screen.body.scroll_x_by(dx)
			return
		screen.body.scroll_by(delta)


func scroll_page(direction: float) -> void:
	if screen.body != null:
		screen.body.scroll_by(direction * screen.body.size.y * 0.9)


func scroll_to(at: float) -> void:
	if screen.body != null:
		screen.body.scroll_to(at)


func wheel(event: InputEventMouseButton) -> bool:
	if _radar_picker_open():
		return false
	if not event.pressed or _picker_open() or _jump_open():
		return false
	var horizontal := event.button_index == MOUSE_BUTTON_WHEEL_LEFT \
		or event.button_index == MOUSE_BUTTON_WHEEL_RIGHT
	if not horizontal and not event.shift_pressed:
		return false
	if screen.body == null or screen.body.scroll_x_max() <= 0.01:
		return false
	var direction := 1.0
	if event.button_index == MOUSE_BUTTON_WHEEL_UP \
			or event.button_index == MOUSE_BUTTON_WHEEL_LEFT:
		direction = -1.0
	screen.body.scroll_x_by(direction * 110.0)
	return true


func click(id: String) -> void:
	if _flow_open():
		WikiDoors.press(screen, id)
		return
	var own := field()
	if own != null and SearchPress.handles(id):
		SearchPress.press(own, id)
		screen.queue_redraw()
		return
	WikiDoors.press(screen, id)


func tap(p: Vector2) -> bool:
	if _flow_open() or _picker_open() or _jump_open():
		return false
	if screen.body == null:
		return false
	if WikiStatBlock.tap(screen, p):
		return true
	var door: String = WikiBodyHits.button_id(screen.body.rows(), screen.body.position,
		screen.body.size, screen.body.scroll, p)
	if door != "":
		screen.click(door)
		return true
	var target: Dictionary = WikiBodyHits.hit(screen.body.rows(), screen.body.position,
		screen.body.size, screen.body.scroll, p)
	if target.is_empty():
		return false
	screen.push(str(target.get("page", "")), str(target.get("id", "")))
	return true


func key(code: int, shift: bool = false) -> bool:
	if _radar_picker_open():
		_radar_picker().key(code)
		screen.queue_redraw()
		return true
	if _picker_open():
		if code == KEY_ESCAPE or code == KEY_BACKSPACE:
			_picker().close()
			screen.queue_redraw()
		return true
	if _jump_open():
		if code == KEY_ESCAPE or code == KEY_BACKSPACE:
			_jump().close(screen)
			screen.queue_redraw()
		return true
	if _promote_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.promote.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.promote.cancel(screen)
		return true
	if screen.ffp_clear != null and screen.ffp_clear.is_open():
		match code:
			KEY_ENTER, KEY_KP_ENTER:
				screen.ffp_clear.answer(screen)
			KEY_ESCAPE, KEY_BACKSPACE:
				screen.ffp_clear.cancel(screen)
		return true
	if screen.interest.is_open() and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		screen.interest.close()
		screen.queue_redraw()
		return true
	if edge(code):
		return true
	if _tab_key(code, shift):
		return true
	if str(screen.state.open_bar) != "" \
			and (code == KEY_ESCAPE or code == KEY_BACKSPACE):
		screen.sync.set_bar("close")
		return true
	if code == KEY_ESCAPE or code == KEY_BACKSPACE or code == KEY_LEFT:
		screen.back()
	elif code == KEY_UP or code == KEY_W:
		scroll_by(-120.0)
	elif code == KEY_DOWN or code == KEY_S:
		scroll_by(120.0)
	elif code == KEY_PAGEUP:
		scroll_page(-1.0)
	elif code == KEY_PAGEDOWN:
		scroll_page(1.0)
	elif code == KEY_HOME:
		scroll_to(0.0)
	elif code == KEY_END:
		scroll_to(INF)
	else:
		return false
	return true


func shortcut(event: InputEventKey) -> bool:
	if _flow_open() or _picker_open() or _jump_open():
		return false
	var own := field()
	if own == null or not own.available():
		return false
	if not SearchKeys.wants_focus(event.keycode, modifiers(event), false):
		return false
	own.focus()
	screen.queue_redraw()
	return true


static func modifiers(event: InputEventKey) -> int:
	var mods := 0
	if event.ctrl_pressed:
		mods |= KEY_MASK_CTRL
	if event.meta_pressed:
		mods |= KEY_MASK_META
	return mods


func text_key(code: int, unicode: int) -> bool:
	if _flow_open() or _picker_open() or _jump_open():
		return false
	var own := field()
	if own == null or not own.focused or not own.field_shown():
		return false
	if unicode > 0:
		var typed: bool = SearchKeys.unicode(own, unicode)
		screen.queue_redraw()
		return typed
	if code == KEY_BACKSPACE:
		var cut: bool = SearchKeys.code(own, KEY_BACKSPACE)
		screen.queue_redraw()
		return cut
	return false


func edge(code: int) -> bool:
	var own := field()
	if own == null:
		return false
	if own.focused and own.field_shown():
		if SearchKeys.ladder(own, code):
			screen.queue_redraw()
			return true
		if SearchKeys.key(own, code):
			screen.queue_redraw()
			return true
		if code in SearchKeys.field_keys():
			return true
		return false
	if SearchKeys.ladder(own, code):
		screen.queue_redraw()
		return true
	return false
