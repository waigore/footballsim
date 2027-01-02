class_name SearchFrame
extends RefCounted


var screen = null
var overlay: SearchOverlay = null
var state: EntitySearchState = null
var touch := false


func _init(host: Control, layer: SearchOverlay, shared: EntitySearchState) -> void:
	screen = host
	overlay = layer
	state = shared


func ready() -> bool:
	return screen != null and overlay != null


func list_open() -> bool:
	return state != null and state.open


func right_lane() -> float:
	if screen == null or not screen.has_method("search_right"):
		return 0.0
	return float(screen.search_right())


func nav_lane() -> bool:
	if screen == null or not screen.has_method("search_nav"):
		return false
	return bool(screen.search_nav())


func field_rect() -> Rect2:
	if screen == null or state == null:
		return Rect2()
	return SearchBand.field_rect(screen.design_vp(), touch, right_lane(), state.expanded, 0.0,
		nav_lane())


func door_rect() -> Rect2:
	if screen == null or state == null:
		return Rect2()
	if not door_shown():
		return Rect2()
	var reserve_title: bool = not screen.has_method("search_nav")
	return SearchBand.door_rect(screen.design_vp(), reserve_title)


func door_shown() -> bool:
	return not field_shown()


func field_shown() -> bool:
	return state != null and (not touch or state.expanded)


func fold() -> float:
	if screen == null:
		return 0.0
	var vp: Vector2 = screen.design_vp()
	var bar := 0.0
	if screen.has_method("search_fold"):
		bar = float(screen.search_fold())
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	return floor_y - bar - 12.0


func settle() -> void:
	if not ready() or state == null:
		return
	overlay.set_mouse(screen.mouse)
	overlay.followed = followed_set()
	var field: Rect2 = field_rect()
	overlay.settle(state, screen.design_vp(), touch, field, fold(), door_rect())
	if screen.body != null and state.open and "scroll_locked" in screen.body:
		screen.body.scroll_locked = true


func followed_set() -> Dictionary:
	var out := {}
	if screen == null or screen.get("season") == null:
		return out
	var season = screen.season
	if season == null or season.record == null:
		return out
	for club_id in season.record.interest.interests():
		out[str(club_id)] = true
	return out


func take_keyboard() -> void:
	if screen == null or not touch or screen.get("focus") == null:
		return
	if not state.expanded:
		return
	var own: LeagueFieldFocus = screen.focus
	if own.kind == SearchFocus.FIELD and SoftKeyboard.shown():
		return
	own.kind = ""
	if overlay == null:
		return
	var rect: Rect2 = overlay.field
	if rect == Rect2():
		return
	own.kind = SearchFocus.FIELD
	SoftKeyboard.show_field(state.query, SoftKeyboard.frame_of(rect, float(screen.ui_scale)),
		LeagueTextField.MAX_CHARS)


func drop_keyboard() -> void:
	SoftKeyboard.hide()
	if screen == null or screen.get("focus") == null:
		return
	var own: LeagueFieldFocus = screen.focus
	if own.kind == SearchFocus.FIELD:
		own.kind = ""
