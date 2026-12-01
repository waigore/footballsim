class_name DoorZone
extends Control

var _doors: Array = []
var _items: Array = []


func _init() -> void:
	name = "Doors"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)


func settle(items: Array) -> void:
	var used := 0
	_items = items
	for item in items:
		var door := _borrow(used)
		used += 1
		door.id = str(item.get("id", ""))
		var rect: Rect2 = item["rect"]
		door.position = rect.position
		door.size = rect.size
		door.visible = true
	WikiNodePool.hide_tail(_doors, used)


func door_at(layout_point: Vector2) -> String:
	for i in range(_doors.size() - 1, -1, -1):
		var door := _doors[i] as SheetDoor
		if not door.visible or door.id == "":
			continue
		if Rect2(door.position, door.size).has_point(layout_point):
			return door.id
	return ""


func rects(offset: Vector2) -> Array:
	var out: Array = []
	for i in range(_items.size()):
		if i >= _doors.size():
			break
		var door := _doors[i] as SheetDoor
		if not door.visible:
			continue
		var copy: Dictionary = (_items[i] as Dictionary).duplicate()
		copy["rect"] = Rect2(door.position - offset, door.size)
		out.append(copy)
	return out


func _borrow(index: int) -> SheetDoor:
	while _doors.size() <= index:
		var door := SheetDoor.new(Rect2(), "")
		door.name = "Door%d" % _doors.size()
		add_child(door)
		_doors.append(door)
	return _doors[index] as SheetDoor
