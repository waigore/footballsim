class_name SearchKeys
extends RefCounted


static func field_keys() -> Array:
	return [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE,
		KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END, KEY_ESCAPE]


static func wants_focus(code_in: int, modifiers: int, typing: bool) -> bool:
	if typing:
		return false
	if code_in == KEY_SLASH:
		return modifiers & (SearchFocus.MOD_CTRL | SearchFocus.MOD_META) == 0
	if code_in == KEY_K:
		return modifiers & (SearchFocus.MOD_CTRL | SearchFocus.MOD_META) != 0
	return false


static func code(focus: SearchFocus, code_in: int, shift: bool = false) -> bool:
	if not focus.available() or not focus.field_shown():
		return false
	if code_in == KEY_BACKSPACE:
		if focus.state.query == "":
			return false
		focus.state.open = true
		focus.state.backspace()
		focus.refresh()
		return true
	focus.state.open = true
	if not focus.state.type_code(code_in, shift):
		return false
	focus.refresh()
	return true


static func unicode(focus: SearchFocus, cp: int) -> bool:
	if not focus.available() or not focus.field_shown() or cp <= 0:
		return false
	if not focus.state.expanded:
		focus.state.expanded = true
	if not focus.state.accept_unicode(cp):
		return false
	focus.refresh()
	return true


static func key(focus: SearchFocus, code_in: int) -> bool:
	if not focus.available() or not focus.state.open:
		return false
	if code_in == KEY_UP or code_in == KEY_W:
		focus.state.move(-1)
		focus.refresh()
		return true
	if code_in == KEY_DOWN or code_in == KEY_S:
		focus.state.move(1)
		focus.refresh()
		return true
	if code_in == KEY_ENTER or code_in == KEY_KP_ENTER:
		return accept(focus)
	return false


static func ladder(focus: SearchFocus, code_in: int) -> bool:
	if not focus.available():
		return false
	if not (code_in == KEY_ESCAPE or code_in == KEY_BACKSPACE):
		return false
	if focus.state.open:
		focus.state.open = false
		focus.state.highlight = -1
		focus.refresh()
		return true
	if focus.focused:
		focus.blur()
		return true
	return false


static func accept(focus: SearchFocus) -> bool:
	if not focus.available():
		return false
	var hit: Dictionary = focus.state.chosen()
	if hit.is_empty() or not focus.on_pick.is_valid():
		return false
	if not bool(focus.on_pick.call(hit)):
		return false
	focus.state.open = false
	focus.state.query = ""
	focus.state.highlight = -1
	focus.state.rows = []
	focus.focused = false
	focus.frame.drop_keyboard()
	focus.refresh()
	return true
