class_name SheetDoor
extends Control

var id := ""


func _init(rect: Rect2, door_id: String) -> void:
	name = "Door"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	id = door_id
	position = rect.position
	size = rect.size
