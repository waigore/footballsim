class_name Clipboard
extends RefCounted


static var last := ""


static func copy(text: String) -> void:
	last = text
	DisplayServer.clipboard_set(text)
