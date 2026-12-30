class_name WikiUiState
extends RefCounted


signal changed(scope: String)

var nav := WikiNav.new()
var page_data: Dictionary = {}
var radar: WikiRadarState = null
var open_bar := ""
var stat_expanded: Dictionary = {}


func open(page: String, id: String) -> void:
	nav.open(page, id)
	_reset_radar()
	changed.emit("page")


func push(page: String, id: String) -> bool:
	if not nav.push(page, id):
		return false
	_reset_radar()
	changed.emit("page")
	return true


func back() -> bool:
	if not nav.back():
		return false
	_reset_radar()
	changed.emit("page")
	return true


func truncate_to(index: int) -> void:
	nav.truncate_to(index)
	_reset_radar()
	changed.emit("page")


func close() -> void:
	nav.close()
	page_data = {}
	_reset_radar()
	changed.emit("page")


func _reset_radar() -> void:
	if radar != null:
		radar.reset()
	open_bar = ""
	stat_expanded = {}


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
