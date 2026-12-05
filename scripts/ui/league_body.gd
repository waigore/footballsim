class_name LeagueBody
extends Control


const TOP := LeagueChrome.HEADER

const BAR := LeagueChrome.BAR_H

var scroll := 0.0

var hscroll := 0.0


var bottom_bar := BAR
var content_height := 0.0

var content_width := 0.0

var door_layer: Control = null

var _doors: Array = []
var _pinned_doors: Array = []


var frozen := false

var scroll_locked := false


var content: Array = []
var pinned: Array = []


var host: LeagueHost = null

var cue := false

var content_layer: Control = null

var cue_font: Font = null

const CUE_H := 30.0

var _cue_root: Control = null
var _cue_fade: Array = []
var _cue_rule: ColorRect = null
var _cue_label: Label = null

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_ensure_doors()
	_cue_root = Control.new()
	_cue_root.name = "ScrollCue"
	_cue_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_cue_root)
	for i in range(5):
		var band := ColorRect.new()
		band.name = "Fade%d" % i
		band.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_cue_root.add_child(band)
		_cue_fade.append(band)
	_cue_rule = ColorRect.new()
	_cue_rule.name = "Rule"
	_cue_rule.color = Color(UiTheme.color(&"gold"), 0.85)
	_cue_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cue_root.add_child(_cue_rule)
	_cue_label = WikiText.label(_cue_root, "Label", ChromeDensity.read_size(10), true,
		UiTheme.color(&"gold"))
	_cue_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cue_root.visible = false


func _process(_delta: float) -> void:
	if host != null and host.watch != null:
		host.watch.tick()

func max_scroll() -> float:
	return maxf(0.0, content_height - size.y)

func can_scroll() -> bool:
	return max_scroll() > 0.0

func max_hscroll() -> float:
	return maxf(0.0, content_width - size.x)

func scroll_by(delta: float) -> void:
	if scroll_locked:
		return
	scroll_to(scroll + delta)

func scroll_to(at: float) -> void:
	var clamped := clampf(at, 0.0, max_scroll())
	if is_equal_approx(clamped, scroll):
		return
	scroll = clamped
	_sync_layer()
	layout_cue()

func hscroll_to(at: float) -> void:
	var clamped := clampf(at, 0.0, max_hscroll())
	if is_equal_approx(clamped, hscroll):
		return
	hscroll = clamped
	_sync_layer()
	layout_cue()


func pan_by(delta: Vector2) -> void:
	scroll_to(scroll + delta.y)
	hscroll_to(hscroll + delta.x)


func set_sheet(items: Array, vp: Vector2, reset: bool, bar: float = -1.0) -> Array:
	if bar >= 0.0:
		bottom_bar = bar
	position = Vector2(0.0, TOP)
	size = Vector2(vp.x, maxf(vp.y - TOP - bottom_bar, 1.0))


	content = []
	pinned = []
	if reset:
		scroll = 0.0
		hscroll = 0.0
	var bottom := TOP
	var right := 0.0
	for item in items:
		if bool(item.get("pinned", false)):
			pinned.append(item)
			continue
		content.append(item)
		var rect: Rect2 = item["rect"]
		bottom = maxf(bottom, rect.end.y)
		right = maxf(right, rect.end.x)
	content_height = bottom - TOP
	content_width = right + 24.0
	scroll_to(scroll)
	hscroll_to(hscroll)
	_sync_layer()
	layout_cue()
	_settle_doors()
	return content


func attach_layer(layer: Control) -> void:
	if content_layer == layer:
		return
	if content_layer != null:
		content_layer.visible = false
	content_layer = layer
	if layer == null:
		return
	layer.visible = true
	if layer.get_parent() != self:
		if layer.get_parent() != null:
			layer.get_parent().remove_child(layer)
		add_child(layer)
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_sync_layer()


func _sync_layer() -> void:
	if door_layer != null:
		door_layer.position = Vector2(-hscroll, -TOP - scroll)
	if content_layer == null:
		return
	content_layer.position = Vector2(-hscroll, -TOP - scroll)


func _ensure_doors() -> void:
	if door_layer != null:
		return
	door_layer = Control.new()
	door_layer.name = "Doors"
	door_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(door_layer)


func _settle_doors() -> void:
	_ensure_doors()
	var used := 0
	for item in content:
		var rect: Rect2 = item["rect"]
		_door_at(_door(used), Rect2(rect.position, rect.size), item)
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
		_door_at(_pinned_door(used), Rect2(rect.position - position, rect.size), pin)
		used += 1
	BoardPool.hide_tail(_pinned_doors, used)
	_sync_layer()


func _door_at(door: Control, rect: Rect2, item: Dictionary) -> void:
	door.position = rect.position
	door.size = rect.size
	door.visible = true
	door.set_meta(&"door", item)


func doors() -> Array:
	if door_layer == null:
		return []
	var out: Array = []
	for door in _doors:
		var node := door as Control
		if not node.visible:
			continue
		out.append(_door_entry(node,
			Rect2(node.position + door_layer.position + position, node.size)))
	for door in _pinned_doors:
		var node := door as Control
		if not node.visible:
			continue
		out.append(_door_entry(node, Rect2(node.position + position, node.size)))
	return out


static func _door_entry(node: Control, rect: Rect2) -> Dictionary:
	var entry: Dictionary = (node.get_meta(&"door") as Dictionary).duplicate()
	entry["rect"] = rect
	return entry


func hit(p: Vector2) -> String:
	if frozen:
		return ""
	var at := p - position
	for i in range(_pinned_doors.size() - 1, -1, -1):
		var door := _pinned_doors[i] as Control
		if not door.visible or not Rect2(door.position, door.size).has_point(at):
			continue
		var found := str((door.get_meta(&"door") as Dictionary).get("id", ""))
		if found != "":
			return found
	if not Rect2(Vector2.ZERO, size).has_point(at):
		return ""
	if door_layer == null:
		return ""
	var layer_at := at - door_layer.position
	for i in range(_doors.size() - 1, -1, -1):
		var door := _doors[i] as Control
		if not door.visible or not Rect2(door.position, door.size).has_point(layer_at):
			continue
		var found := str((door.get_meta(&"door") as Dictionary).get("id", ""))
		if found != "":
			return found
	return ""

func more_below() -> bool:
	return cue and can_scroll() and scroll < max_scroll() - 0.5

# gd-tools: no cover start


func layout_cue() -> void:
	if _cue_root == null:
		return
	var shown := more_below()
	_cue_root.visible = shown
	if not shown:
		return
	_cue_root.move_to_front()
	var h := CUE_H
	var top := size.y - h
	for i in range(_cue_fade.size()):
		var t := float(i) / 5.0
		var band := _cue_fade[i] as ColorRect
		band.position = Vector2(0.0, top + float(i) * h / 5.0)
		band.size = Vector2(size.x, h / 5.0 + 1.0)
		band.color = Color(UiTheme.color(&"bg"), 0.94 * t)
	var rule_w := 22.0
	_cue_rule.position = Vector2(size.x * 0.5 - rule_w * 0.5, size.y - 4.0)
	_cue_rule.size = Vector2(rule_w, 2.0)
	WikiText.fill(_cue_label, "MORE BELOW", Vector2(0.0, size.y - 8.0), size.x)

# gd-tools: no cover end


func _door(index: int) -> Control:
	while _doors.size() <= index:
		var door := Control.new()
		door.name = "Door%d" % _doors.size()
		door.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_ensure_doors()
		door_layer.add_child(door)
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
