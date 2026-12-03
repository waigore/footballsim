class_name LeaguePinned
extends Control


var body: LeagueBody = null

var fonts: Dictionary = {}

var cache: Dictionary = {}

var strip := PinnedStrip.new()

var list: FloorList = null

var _open := false
var _nation := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)


func _process(_delta: float) -> void:
	if body == null:
		return
	strip.settle(body.pinned, size)


func show_list(source: FloorList, nation: String) -> void:
	if source == null:
		hide_list()
		return
	list = source
	_nation = nation
	if list.get_parent() != self:
		if list.get_parent() != null:
			list.get_parent().remove_child(list)
		add_child(list)
	list.move_to_front()
	_open = true


func hide_list() -> void:
	_open = false
	_nation = ""
	if list != null:
		list.visible = false


func list_open() -> bool:
	return _open


func nation() -> String:
	return _nation


func list_hit(p: Vector2) -> String:
	if not _open or list == null:
		return ""
	var found := list.hit_id(p, _nation)
	if found != "":
		return found
	if list.owns(p):
		return ""
	return "wlist:close"


func scroll_list(delta: float) -> void:
	if list != null:
		list.scroll_by(delta)
