class_name CustomClubForm
extends Control

const ROW_H := CustomClubFormRows.ROW_H
const GAP := CustomClubFormRows.GAP
const LABEL_SHARE := CustomClubFormRows.LABEL_SHARE
const NARROW := 420.0
const CAPTION_H := CustomClubFormRows.CAPTION_H
const TAG_W := 108.0
const PIN_MIN_H := 360.0

var rows: Array = []
var doors: Dictionary = {}
var sliders: Dictionary = {}
var scroll := 0.0
var layout: CustomClubFormLayout = null
var _content_h := 0.0
var _hover := ""
var _holders: Array = []
var _pin_h := 0.0
var _scroll_clip: Control = null
var _thumb: ColorRect = null

var content_height: float:
	get:
		return ChromeRhythm.scroll_extent(_content_h, size.y)

var scroll_metrics: Dictionary:
	get:
		return {
			"name": "CustomClubForm",
			"axes": {
				"v": {"raw": _content_h, "view": size.y, "extent": content_height,
					"max": max_scroll()},
			},
		}


func _init() -> void:
	name = "Form"
	layout = CustomClubFormLayout.new(self)
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_scroll_clip = Control.new()
	_scroll_clip.name = "ScrollArea"
	_scroll_clip.clip_contents = true
	_scroll_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scroll_clip)
	_thumb = ColorRect.new()
	_thumb.name = "ScrollThumb"
	_thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tint := UiTheme.color(&"soft")
	tint.a = 0.65
	_thumb.color = tint
	_thumb.z_index = 30
	_thumb.visible = false
	add_child(_thumb)


func show_rows(next: Array) -> void:
	rows = next
	for holder in _holders:
		if is_instance_valid(holder):
			var node := holder as Node
			node.get_parent().remove_child(node)
			node.queue_free()
	_holders.clear()
	doors.clear()
	sliders.clear()
	_hover = ""
	for i in range(rows.size()):
		var holder := Control.new()
		holder.name = "Row%d" % i
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_scroll_clip.add_child(holder)
		_holders.append(holder)
		CustomClubFormRows.fill(holder, self, doors, sliders, rows[i] as Dictionary)
	settle()


func narrow() -> bool:
	return size.x < NARROW


func row_height(row: Dictionary, wide: float) -> float:
	return layout.row_height(row, wide)


static func row_h() -> float:
	return CustomClubFormLayout.row_h()


static func caption_h() -> float:
	return CustomClubFormLayout.caption_h()


static func end_h() -> float:
	return CustomClubFormLayout.end_h()


static func per_line_segments(wide: float, options: Array = []) -> int:
	return CustomClubFormLayout.per_line_segments(wide, options)


func settle() -> void:
	layout.settle()


func max_scroll() -> float:
	return maxf(content_height - size.y, 0.0)


func trigger_rect(path: String) -> Rect2:
	var node := doors.get("nation:" + path, null) as Control
	if node == null or not node.is_visible_in_tree():
		return Rect2()
	return node.get_global_rect()


func scroll_by(dy: float) -> void:
	scroll = clampf(scroll + dy, 0.0, max_scroll())
	_shift()


func _shift() -> void:
	for i in range(_holders.size()):
		var node := _holders[i] as Control
		var pinned := bool(node.get_meta("pinned", false))
		node.position.y = float(node.get_meta("rest_y", 0.0)) - (0.0 if pinned else scroll)
	_update_thumb()


func _update_thumb() -> void:
	layout.update_thumb()


func reveal_door(id: String) -> void:
	var node := doors.get(id, null) as Control
	if node == null:
		return
	var holder: Node = node
	while holder != null and holder.get_parent() != _scroll_clip:
		holder = holder.get_parent()
	if holder == null:
		return
	var row_holder := holder as Control
	var top := float(row_holder.get_meta("rest_y", 0.0))
	var bottom := top + row_holder.size.y
	var view_h := maxf(size.y - _pin_h, 1.0)
	var want := scroll
	if bottom > scroll + view_h:
		want = bottom - view_h + 8.0
	elif top < scroll:
		want = top
	scroll = clampf(want, 0.0, max_scroll())
	_shift()


func button_at(p: Vector2) -> String:
	if not get_global_rect().has_point(p):
		return ""
	for id in doors.keys():
		var node := doors[id] as Control
		if not node.visible or node is BaseButton and (node as BaseButton).disabled:
			continue
		if not node.get_global_rect().has_point(p):
			continue
		if _scroll_clip.is_ancestor_of(node) \
				and not _scroll_clip.get_global_rect().has_point(p):
			continue
		return str(id)
	return ""


func picker_at(p: Vector2) -> Dictionary:
	if not get_global_rect().has_point(p):
		return {}
	for raw in _holders:
		var picker := (raw as Control).get_node_or_null("ColourPicker") as ColourPickerPanel
		if picker == null or not is_instance_valid(picker):
			continue
		if _scroll_clip != null and _scroll_clip.is_ancestor_of(picker) \
				and not _scroll_clip.get_global_rect().has_point(p):
			continue
		var hit := picker.pad_at(p)
		if not hit.is_empty():
			return hit
	return {}


func slider_at(p: Vector2) -> Array:
	if not get_global_rect().has_point(p):
		return []
	for path in sliders.keys():
		var unit := (sliders[path] as VolumeSlider).value_at(p)
		if unit >= 0.0:
			return [str(path), unit]
	return []


func visible_doors() -> Array:
	var out: Array = []
	for id in doors.keys():
		var node := doors[id] as Control
		if node is BaseButton and (node as BaseButton).disabled:
			continue
		var visible := node.visible and get_global_rect().encloses(node.get_global_rect())
		if _scroll_clip.is_ancestor_of(node):
			visible = _scroll_clip.get_global_rect().encloses(node.get_global_rect())
		if visible:
			out.append({"id": str(id), "node": node})
	return out


func set_mouse(p: Vector2) -> void:
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	for id in doors.keys():
		if doors[id].has_method("set_hover"):
			doors[id].set_hover(str(id) == next)
