class_name LeagueDoorPool
extends Control


var layer: Control = null

var _doors: Array = []

var _pinned_doors: Array = []

var pan := 0.0


func _init() -> void:
	name = "Doors"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	layer = Control.new()
	layer.name = "Scrolling"
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(layer)


func sync(scroll: float, hscroll: float, top: float) -> void:
	pan = hscroll
	layer.position = Vector2(-hscroll, -top - scroll)


func settle(content: Array, pinned: Array, origin: Vector2) -> void:
	var used := 0
	for item in content:
		var rect: Rect2 = item["rect"]
		_door_at(_door(used), rect, item)
		used += 1
	BoardPool.hide_tail(_doors, used)
	used = 0
	for item in pinned:
		var rect: Rect2 = item["rect"]
		if item.get("clip") is Rect2:
			var clip: Rect2 = item["clip"]
			if not rect.intersects(clip):
				continue
			rect = rect.intersection(clip)
		var pin: Dictionary = item.duplicate()
		pin["pinned"] = true
		_door_at(_pinned_door(used), Rect2(rect.position - origin, rect.size), pin)
		used += 1
	BoardPool.hide_tail(_pinned_doors, used)


func entries(origin: Vector2) -> Array:
	var out: Array = []
	for door in _doors:
		var node := door as Control
		if not node.visible:
			continue
		out.append(_entry(node,
			Rect2(node.position + layer.position + origin, node.size)))
	for door in _pinned_doors:
		var node := door as Control
		if not node.visible:
			continue
		out.append(_entry(node, _pinned_rect(node, origin)))
	return out


static func _entry(node: Control, rect: Rect2) -> Dictionary:
	var entry: Dictionary = (node.get_meta(&"door") as Dictionary).duplicate()
	entry["rect"] = rect
	return entry


func _pinned_rect(door: Control, origin: Vector2 = Vector2.ZERO) -> Rect2:
	var rect := Rect2(door.position + origin, door.size)
	if bool((door.get_meta(&"door") as Dictionary).get("sticky", false)):
		rect.position.x -= pan
	return rect


func pinned_hit(at: Vector2, plain: bool = true) -> String:
	for i in range(_pinned_doors.size() - 1, -1, -1):
		var door := _pinned_doors[i] as Control
		if not door.visible or not _pinned_rect(door).has_point(at):
			continue
		if plain and bool((door.get_meta(&"door") as Dictionary).get("sticky", false)):
			continue
		var found := str((door.get_meta(&"door") as Dictionary).get("id", ""))
		if found != "":
			return found
	return ""


func hit(at: Vector2, window: Rect2) -> String:
	for i in range(_pinned_doors.size() - 1, -1, -1):
		var door := _pinned_doors[i] as Control
		if not door.visible or not _pinned_rect(door).has_point(at):
			continue
		var found := str((door.get_meta(&"door") as Dictionary).get("id", ""))
		if found != "":
			return found
	if not window.has_point(at):
		return ""
	var layer_at := at - layer.position
	for i in range(_doors.size() - 1, -1, -1):
		var door := _doors[i] as Control
		if not door.visible or not Rect2(door.position, door.size).has_point(layer_at):
			continue
		var found := str((door.get_meta(&"door") as Dictionary).get("id", ""))
		if found != "":
			return found
	return ""


func _door_at(door: Control, rect: Rect2, item: Dictionary) -> void:
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	door.set_meta(&"door", item)


func _door(index: int) -> Control:
	while _doors.size() <= index:
		var door := Control.new()
		door.name = "Door%d" % _doors.size()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(door)
		_doors.append(door)
	return _doors[index] as Control


func _pinned_door(index: int) -> Control:
	while _pinned_doors.size() <= index:
		var door := Control.new()
		door.name = "PinnedDoor%d" % _pinned_doors.size()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(door)
		_pinned_doors.append(door)
	return _pinned_doors[index] as Control
