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


func lanes(vp: Vector2, touch_in: bool, right: float) -> Array:
	touch = touch_in
	var nav: bool = frame != null and frame.nav_lane()
	var field: Rect2 = SearchBand.field_rect(vp, touch_in, right, state.expanded, 0.0, nav)
	var reserve_title: bool = frame == null or frame.screen == null \
		or not frame.screen.has_method("search_nav")
	var door: Rect2 = SearchBand.door_rect(vp, reserve_title) if door_shown() else Rect2()
	return [field, door]


func settle() -> void:
	if frame == null:
		return
	frame.touch = touch
	frame.settle()


func refresh() -> void:
	var surface := "overlay:search"
	QueryMeter.begin(surface)
	if on_refresh.is_valid():
		on_refresh.call()
	QueryMeter.end(surface)
