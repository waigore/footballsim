class_name LeaguePinned
extends Control


var body: LeagueBody = null

var fonts: Dictionary = {}

var cache: Dictionary = {}

var strip := PinnedStrip.new()

var group_strip := PinnedStrip.new()

var list: FloorList = null

var _nation := ""


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(strip)
	group_strip.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(group_strip)
	_ensure_list()


func _ensure_list() -> FloorList:
	if list == null:
		list = FloorList.new()
		list.name = "FloorList"
		list.visible = false
		add_child(list)
	return list


func _process(_delta: float) -> void:
	if body == null:
		return
	var main: Array = []
	var groups: Array = []
	for raw in body.pinned:
		var item: Dictionary = raw
		if bool(item.get("group_band", false)):
			groups.append(item)
		else:
			main.append(item)
	strip.settle(main, size)
	group_strip.settle(groups, size)


func show_list(item: Dictionary, nation: String) -> void:
	var target := _ensure_list()
	if item.is_empty():
		hide_list()
		return
	_nation = nation
	target.touch = bool(item.get("touch", false))
	target.set_options(item.get("labels", []), int(item.get("chosen", 0)), item.get("ids", []))
	target.settle(item.get("rect", Rect2()))
	target.move_to_front()


func hide_list() -> void:
	_nation = ""
	if list != null:
		list.visible = false


func list_open() -> bool:
	return list != null and list.visible


func nation() -> String:
	return _nation


func list_hit(p: Vector2) -> String:
	if not list_open() or list == null:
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
