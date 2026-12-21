class_name DebugKeyDialog
extends CenterContainer


signal closed

var field: LineEdit = null
var copy_door: DoorButton = null
var summary: Label = null


func _init() -> void:
	name = "KeyDialog"
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var parts := DebugChromeKit.sheet("KeySheet")
	add_child(parts[0])
	var rows: VBoxContainer = parts[1]
	rows.add_child(DebugChromeKit.label("Incident saved", &"Band"))
	rows.add_child(DebugChromeKit.label("Key (%s ready):" % DisplayCaps.primary_shortcut("C"), &"Dim"))
	field = LineEdit.new()
	field.name = "Key"
	field.editable = false
	field.selecting_enabled = true
	field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy_door = DebugChromeKit.door("Copy", copy)
	copy_door.size_flags_horizontal = Control.SIZE_SHRINK_END
	rows.add_child(DebugChromeKit.row([field, copy_door]))
	summary = DebugChromeKit.label("", &"Caption")
	rows.add_child(summary)
	var close_door := DebugChromeKit.door("Close", closed.emit)
	close_door.size_flags_horizontal = Control.SIZE_SHRINK_END
	rows.add_child(close_door)
	visible = false


func open(key: String, saved: String) -> void:
	field.text = key
	summary.text = saved
	copy_door.setup("Copy")
	visible = true
	if field.is_inside_tree():
		field.grab_focus()
	field.select_all()


func copy() -> void:
	DisplayServer.clipboard_set(field.text)
	copy_door.setup("Copied")
