class_name SearchOverlay
extends Control


var state: EntitySearchState = null
var touch := false
var vp := Vector2(1600, 900)
var fold := -1.0
var accent := Color(0.96, 0.78, 0.30)
var followed: Dictionary = {}
var mouse := Vector2(-1000, -1000)
var field := Rect2()
var show_search := true

var _door: Panel = null
var _door_ring: Panel = null
var _door_stem: Panel = null
var _field: SearchOverlayField = null
var _list: SearchOverlayList = null


func _init() -> void:
	name = "SearchOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_build()


func _build() -> void:
	_field = SearchOverlayField.new()
	_field.build(self, "Field")
	_door = Panel.new()
	_door.name = "Door"
	_door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_door)
	_door_ring = Panel.new()
	_door_ring.name = "DoorRing"
	_door_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door.add_child(_door_ring)
	_door_stem = Panel.new()
	_door_stem.name = "DoorStem"
	_door_stem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door.add_child(_door_stem)
	_list = SearchOverlayList.new()
	_list.build(self)


static func hint_text(touch_in: bool) -> String:
	return SearchOverlayField.hint_text(touch_in)


func _sync() -> void:
	if _field == null or _list == null:
		return
	_field.touch = touch
	_field.accent = accent
	_list.touch = touch
	_list.accent = accent
	_list.mouse = mouse
	_list.followed = followed


func settle(state_in: EntitySearchState, viewport: Vector2, touch_in: bool,
		field_rect: Rect2, fold_y: float, door: Rect2 = Rect2()) -> void:
	state = state_in
	vp = viewport
	touch = touch_in
	field = field_rect
	fold = fold_y
	visible = state != null and show_search
	if not visible:
		_hide_all()
		return
	_sync()
	_settle_door(door)
	if field == Rect2():
		_hide_field()
		return
	_field.settle(state, field)
	_list.settle(state, field, vp, fold)


func _hide_all() -> void:
	_field.hide_all()
	_list.hide_all()
	_door.visible = false


func _hide_field() -> void:
	_field.hide_all()
	_list.hide_all()


func _settle_door(door: Rect2) -> void:
	_door.visible = door != Rect2()
	if not _door.visible:
		return
	_door.position = door.position
	_door.size = door.size
	_door.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(0.045, 0.070, 0.085, 0.92), 8,
		Color(UiTheme.color(&"dim"), 0.55), 1))
	var cx: float = door.size.x * 0.5
	var cy: float = door.size.y * 0.5
	var ink: Color = UiTheme.color(&"soft")
	_door_ring.position = Vector2(cx - 7.0, cy - 8.0)
	_door_ring.size = Vector2(12.0, 12.0)
	_door_ring.add_theme_stylebox_override("panel", SearchOverlaySkin.ring(ink, 2, 6))
	_door_stem.position = Vector2(cx + 3.0, cy + 3.0)
	_door_stem.size = Vector2(6.0, 2.0)
	_door_stem.add_theme_stylebox_override("panel", SearchOverlaySkin.fill_style(ink, 1))


func set_mouse(p: Vector2) -> void:
	mouse = p


func thumb_at(p: Vector2) -> bool:
	return field != Rect2() and field.has_point(p)


func owns(p: Vector2) -> bool:
	if not visible or state == null or not state.open:
		return false
	if field != Rect2() and field.has_point(p):
		return true
	return not _list.list_rect() == Rect2() and _list.list_rect().has_point(p)


func doors() -> Array:
	var out: Array = []
	if not visible or state == null:
		return out
	if _door != null and _door.visible and Rect2(_door.position, _door.size) != Rect2():
		out.append({"id": "search:door", "kind": "search",
			"rect": Rect2(_door.position, _door.size)})
	if _field != null:
		out.append_array(_field.doors(field))
	if _list != null:
		out.append_array(_list.doors())
	return out


func button_at(p: Vector2) -> String:
	var items: Array = doors()
	for i in range(items.size() - 1, -1, -1):
		var entry: Dictionary = items[i]
		if (entry["rect"] as Rect2).has_point(p):
			return str(entry["id"])
	return ""


func row_index_at(p: Vector2) -> int:
	return _list.row_index_at(p) if _list != null else -1


func chip_at(p: Vector2) -> String:
	return _list.chip_at(p) if _list != null else ""


func list_rect() -> Rect2:
	return _list.list_rect() if _list != null else Rect2()
