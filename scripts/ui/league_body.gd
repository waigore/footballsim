class_name LeagueBody
extends Control


const TOP := LeagueChrome.HEADER

const BAR := LeagueChrome.BAR_H

var scroll := 0.0

var hscroll := 0.0


var bottom_bar := BAR
var content_height := 0.0

var content_width := 0.0

var frozen := false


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
var _doors := DoorZone.new()

func _init() -> void:
	add_child(_doors)

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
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
	scroll_to(scroll + delta)

func scroll_to(at: float) -> void:
	var clamped := clampf(at, 0.0, max_scroll())
	if is_equal_approx(clamped, scroll):
		return
	scroll = clamped
	_sync_layer()
	layout_cue()
	queue_redraw()

func hscroll_to(at: float) -> void:
	var clamped := clampf(at, 0.0, max_hscroll())
	if is_equal_approx(clamped, hscroll):
		return
	hscroll = clamped
	_sync_layer()
	layout_cue()
	queue_redraw()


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
	_doors.settle(content)
	layout_cue()
	queue_redraw()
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
	if content_layer == null:
		return
	content_layer.position = Vector2(-hscroll, -TOP - scroll)


func doors() -> Array:
	var out: Array = _doors.rects(Vector2(hscroll, scroll))
	out.append_array(pinned)
	return out


func hit(p: Vector2) -> String:
	if frozen:
		return ""
	for i in range(pinned.size() - 1, -1, -1):
		if (pinned[i]["rect"] as Rect2).has_point(p):
			return str(pinned[i]["id"])
	if not Rect2(position, size).has_point(p):
		return ""
	return _doors.door_at(p + Vector2(hscroll, scroll))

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
