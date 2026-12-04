class_name SearchFocus
extends RefCounted


const FIELD := "search"
const MOD_CTRL := KEY_MASK_CTRL
const MOD_META := KEY_MASK_META


var state := EntitySearchState.new()
var frame: SearchFrame = null
var overlay: SearchOverlay = null
var touch := false
var focused := false
var prefs_path := Prefs.PATH
var on_refresh := Callable()
var on_pick := Callable()


func bind(host: Control, prefs: String = Prefs.PATH) -> void:
	frame = SearchFrame.new(host, null, state)
	prefs_path = prefs


func attach(node: SearchOverlay) -> void:
	overlay = node
	if frame != null:
		frame.overlay = node


func load_prefs() -> void:
	if frame == null or frame.screen == null:
		return
	touch = bool(frame.screen.touch)
	frame.touch = touch
	state.expanded = Prefs.load_search(touch, prefs_path)
	state.open = false
	state.query = ""
	state.highlight = -1
	state.rows = []


func available() -> bool:
	return frame != null and frame.ready()


func field_shown() -> bool:
	return not touch or state.expanded


func door_shown() -> bool:
	return not field_shown()


func list_open() -> bool:
	return state.open


func field_rect() -> Rect2:
	if frame == null:
		return Rect2()
	frame.touch = touch
	return frame.field_rect()


func focus() -> void:
	if not available():
		return
	if not field_shown():
		state.expanded = true
	focused = true
	state.open = true
	state.changed()
	frame.touch = touch
	frame.take_keyboard()
	refresh()


func blur() -> void:
	focused = false
	state.blur()
	if frame != null:
		frame.drop_keyboard()
	refresh()


func collapse() -> void:
	state.collapse()
	focused = false
	if frame != null:
		frame.drop_keyboard()
	Prefs.save_search(false, prefs_path)
	refresh()


func expand() -> void:
	state.expand()
	focused = false
	if frame != null:
		frame.drop_keyboard()
	Prefs.save_search(true, prefs_path)
	refresh()


func code(code_in: int, shift: bool = false) -> bool:
	if not available() or not field_shown():
		return false
	if code_in == KEY_BACKSPACE:
		if state.query == "":
			return false
		state.open = true
		state.backspace()
		refresh()
		return true
	state.open = true
	if not state.type_code(code_in, shift):
		return false
	refresh()
	return true


func unicode(cp: int) -> bool:
	if not available() or not field_shown() or cp <= 0:
		return false
	if not state.expanded:
		state.expanded = true
	if not state.accept_unicode(cp):
		return false
	refresh()
	return true


func field_keys() -> Array:
	return [KEY_UP, KEY_DOWN, KEY_W, KEY_S, KEY_ENTER, KEY_KP_ENTER, KEY_BACKSPACE,
		KEY_LEFT, KEY_RIGHT, KEY_HOME, KEY_END, KEY_ESCAPE]


func key(code_in: int) -> bool:
	if not available() or not state.open:
		return false
	if code_in == KEY_UP or code_in == KEY_W:
		state.move(-1)
		refresh()
		return true
	if code_in == KEY_DOWN or code_in == KEY_S:
		state.move(1)
		refresh()
		return true
	if code_in == KEY_ENTER or code_in == KEY_KP_ENTER:
		return accept()
	return false


func ladder(code_in: int) -> bool:
	if not available():
		return false
	if not (code_in == KEY_ESCAPE or code_in == KEY_BACKSPACE):
		return false
	if state.open:
		state.open = false
		state.highlight = -1
		refresh()
		return true
	if focused:
		blur()
		return true
	return false


func accept() -> bool:
	if not available():
		return false
	var hit: Dictionary = state.chosen()
	if hit.is_empty() or not on_pick.is_valid():
		return false
	if not bool(on_pick.call(hit)):
		return false
	state.open = false
	state.query = ""
	state.highlight = -1
	state.rows = []
	focused = false
	frame.drop_keyboard()
	refresh()
	return true


func chip(kind: String) -> void:
	if not available():
		return
	if not state.expanded:
		state.expanded = true
	state.set_type(kind)
	refresh()


func press(id: String) -> bool:
	if not available() or not handles(id):
		return false
	match id:
		"search:door", "search:field":
			focus()
		"search:collapse":
			collapse()
		"search:clear":
			state.query = ""
			state.open = false
			state.rows = []
			state.highlight = -1
			focus()
		"search:outside":
			state.open = false
			state.highlight = -1
			focused = false
			frame.drop_keyboard()
			refresh()
		_:
			if id.begins_with("search:chip:"):
				chip(id.substr(12))
			elif id.begins_with("search:row:"):
				state.mark(int(id.substr(11)))
				accept()
			else:
				return false
	return true


func handles(id: String) -> bool:
	return id.begins_with("search:")


static func wants_focus(code_in: int, modifiers: int, typing: bool) -> bool:
	if typing:
		return false
	if code_in == KEY_SLASH:
		return modifiers & (MOD_CTRL | MOD_META) == 0
	if code_in == KEY_K:
		return modifiers & (MOD_CTRL | MOD_META) != 0
	return false


func lanes(vp: Vector2, touch_in: bool, right: float) -> Array:
	touch = touch_in
	var field: Rect2 = SearchBand.field_rect(vp, touch_in, right, state.expanded)
	var door: Rect2 = SearchBand.door_rect(vp) if door_shown() else Rect2()
	return [field, door]


func settle() -> void:
	if frame == null:
		return
	frame.touch = touch
	frame.settle()


func refresh() -> void:
	if on_refresh.is_valid():
		on_refresh.call()
