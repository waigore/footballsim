class_name WikiScreenFlows
extends RefCounted


const RADAR_PICKER := "radar_picker"
const PICKER := "picker"
const JUMP := "jump"
const PROMOTE := "promote"
const FFP_CLEAR := "ffp_clear"
const DEV_EXAMPLES := "dev_examples"
const SCROLLERS := [RADAR_PICKER, PICKER, JUMP, DEV_EXAMPLES]
const MODALS := [RADAR_PICKER, PROMOTE, FFP_CLEAR, DEV_EXAMPLES]
const CONFIRMS := [PROMOTE, FFP_CLEAR]


static func _flow(screen: Object, key: String):
	if screen == null:
		return null
	return screen.get(key)


static func is_open(screen: Object, key: String) -> bool:
	var flow = _flow(screen, key)
	return flow != null and flow.is_open()


static func modal_open(screen: Object) -> bool:
	for key in MODALS:
		if is_open(screen, key):
			return true
	return false


static func overlay_open(screen: Object) -> bool:
	return modal_open(screen) or is_open(screen, PICKER) or is_open(screen, JUMP)


static func wheel_blocked(screen: Object) -> bool:
	for key in SCROLLERS:
		if is_open(screen, key):
			return true
	return false


static func button_at(screen: Object, p: Vector2) -> String:
	for key in SCROLLERS:
		if is_open(screen, key):
			return _flow(screen, key).button_at(p)
	for key in CONFIRMS:
		if is_open(screen, key):
			return _flow(screen, key).hit(p)
	return ""


static func scroll_by(screen: Object, delta: float) -> bool:
	for key in SCROLLERS:
		if is_open(screen, key):
			_flow(screen, key).scroll_by(delta)
			screen.queue_redraw()
			return true
	return modal_open(screen)


static func key(screen: Object, code: int) -> bool:
	if is_open(screen, DEV_EXAMPLES):
		_flow(screen, DEV_EXAMPLES).key(code)
		screen.queue_redraw()
		return true
	if is_open(screen, RADAR_PICKER):
		_flow(screen, RADAR_PICKER).key(code)
		screen.queue_redraw()
		return true
	if is_open(screen, PICKER):
		if code == KEY_ESCAPE or code == KEY_BACKSPACE:
			_flow(screen, PICKER).close()
			screen.queue_redraw()
		return true
	if is_open(screen, JUMP):
		if code == KEY_ESCAPE or code == KEY_BACKSPACE:
			_flow(screen, JUMP).close(screen)
			screen.queue_redraw()
		return true
	for handle in CONFIRMS:
		if not is_open(screen, handle):
			continue
		_confirm_key(_flow(screen, handle), screen, code)
		return true
	return false


static func _confirm_key(flow: Object, screen: Object, code: int) -> void:
	match code:
		KEY_ENTER, KEY_KP_ENTER:
			flow.answer(screen)
		KEY_ESCAPE, KEY_BACKSPACE:
			flow.cancel(screen)
