class_name WikiUiState
extends RefCounted


signal changed(scope: String)

var nav := WikiNav.new()
var page_data: Dictionary = {}


func open(page: String, id: String) -> void:
	nav.open(page, id)
	changed.emit("page")


func push(page: String, id: String) -> bool:
	if not nav.push(page, id):
		return false
	changed.emit("page")
	return true


func back() -> bool:
	if not nav.back():
		return false
	changed.emit("page")
	return true


func truncate_to(index: int) -> void:
	nav.truncate_to(index)
	changed.emit("page")


func close() -> void:
	nav.close()
	page_data = {}
	changed.emit("page")


func set_page(data: Dictionary) -> void:
	page_data = data
	changed.emit("data")


func is_open() -> bool:
	return nav.is_open()


func current() -> Dictionary:
	return nav.current()


func stack() -> Array:
	return nav.entries


func crumb_pages() -> Array:
	return nav.crumb_pages()
