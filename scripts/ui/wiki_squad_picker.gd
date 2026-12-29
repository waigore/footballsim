class_name WikiSquadPicker
extends RefCounted


var state: Dictionary = {}
var scroll := 0.0
var _open := false
var _screen = null


func is_open() -> bool:
	return _open


func open(screen: Object, state_in: Dictionary = {}) -> void:
	_screen = screen
	_open = true
	scroll = 0.0
	state = state_in if not state_in.is_empty() else WikiSquadColumns.load()
	if state.is_empty():
		state = WikiSquadColumns.default_state()
	if screen == null:
		return
	if screen.get("interest") != null and screen.interest.is_open():
		screen.interest.close()
	if screen.get("jump") != null and screen.jump.is_open():
		screen.jump.close()
	if screen.get("search") != null:
		var search: SearchFocus = screen.search
		if search.state.open or search.focused:
			search.blur()


func close() -> void:
	_open = false


func scroll_by(delta: float) -> void:
	if not _open or _screen == null:
		return
	var built := layout(_screen.design_vp())
	scroll = clampf(scroll + delta, 0.0, float(built["max_scroll"]))


func press_preset(screen: Object, name: String) -> void:
	state = WikiSquadColumns.apply_preset(state, name)
	WikiSquadColumns.save(state)
	if screen != null and screen.sync != null:
		screen.sync.apply_squad_columns(state)
	screen.queue_redraw()


func press_column(screen: Object, id: String) -> void:
	if WikiSquadColumns.PINNED.has(id) or WikiSquadColumns.spec(id).is_empty():
		return
	state = WikiSquadColumns.toggle(state, id)
	WikiSquadColumns.save(state)
	if screen != null and screen.sync != null:
		screen.sync.apply_squad_columns(state)
	screen.queue_redraw()


func button_at(p: Vector2) -> String:
	if not _open or _screen == null:
		return ""
	var built := layout(_screen.design_vp())
	if (built["close"] as Rect2).has_point(p):
		return "squadpick:close"
	for raw in built["presets"]:
		var preset: Dictionary = raw
		if (preset["rect"] as Rect2).has_point(p):
			return "squadpick:preset:%s" % str(preset["name"])
	for raw in built["items"]:
		var item: Dictionary = raw
		if str(item.get("kind", "")) != "option":
			continue
		if bool(item.get("pinned", false)):
			continue
		if (item["rect"] as Rect2).has_point(p):
			return "squadpick:col:%s" % str(item["id"])
	if (built["panel"] as Rect2).has_point(p):
		return ""
	return "squadpick:outside"


func layout(vp: Vector2) -> Dictionary:
	var built := WikiSquadPickerLayout.build(_screen, state, scroll, vp)
	scroll = float(built.get("scroll", scroll))
	return built


func paint(screen: Object, view: WikiChromeView, vp: Vector2) -> void:
	_screen = screen
	var built := layout(vp)
	var usable: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	WikiSquadPickerPaint.paint(screen, view, vp, built, state, scroll, usable)
