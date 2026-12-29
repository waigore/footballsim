class_name LeagueBody
extends Control


const TOP := LeagueChrome.HEADER

const BAR := LeagueChrome.BAR_H

const STICKY_KINDS := ["head", "eu_head", "rules_head"]

var scroll := 0.0

var hscroll := 0.0

var top := TOP


var bottom_bar := BAR
var content_height := 0.0

var content_width := 0.0

var _raw_height := 0.0

var _raw_width := 0.0

var content_layer: Control = null

var _pool := LeagueDoorPool.new()

var _cue: LeagueScrollCue = null
var _edge_cues: LeagueEdgeCues = null


var frozen := false

var scroll_locked := false

var _band_reserve := 0.0


var content: Array = []
var pinned: Array = []


var host: LeagueHost = null

var cue := false

var has_heads := false


var scroll_metrics: Dictionary:
	get:
		return {
			"name": "LeagueBody",
			"axes": {
				"v": {"raw": _raw_height, "view": size.y, "extent": content_height,
					"max": max_scroll(), "reserve": _band_reserve},
				"h": {"raw": _raw_width, "view": size.x, "extent": content_width,
					"max": max_hscroll()},
			},
		}


func _init() -> void:
	add_child(_pool)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_cue = LeagueScrollCue.new()
	_cue.name = "ScrollCue"
	add_child(_cue)
	_edge_cues = LeagueEdgeCues.new()
	_edge_cues.name = "EdgeCues"
	add_child(_edge_cues)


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


func set_sheet(items: Array, vp: Vector2, reset: bool, bar: float = -1.0,
		top_override: float = -1.0) -> Array:
	if bar >= 0.0:
		bottom_bar = bar
	top = TOP if top_override < 0.0 else top_override
	position = Vector2(0.0, top)
	if bottom_bar > 0.0:
		var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
		size = Vector2(vp.x, maxf(floor_y - top - bottom_bar, 1.0))
		_band_reserve = 0.0
	else:
		size = Vector2(vp.x, maxf(vp.y - top, 1.0))
		_band_reserve = ChromeRhythm.band_reserve(vp)


	content = []
	pinned = []
	has_heads = false
	if reset:
		scroll = 0.0
		hscroll = 0.0
	var bottom := top
	var right := 0.0
	for item in items:
		if pins(item):
			pinned.append(item)
			if STICKY_KINDS.has(str(item.get("kind", ""))):
				has_heads = true
			continue
		content.append(item)
		var rect: Rect2 = item["rect"]
		bottom = maxf(bottom, rect.end.y)
		right = maxf(right, rect.end.x)
	var raw := bottom - top
	_raw_height = raw
	_raw_width = right
	content_height = ChromeRhythm.scroll_extent(raw, size.y, _band_reserve)
	content_width = ChromeRhythm.scroll_extent(right, size.x)
	scroll_to(scroll)
	hscroll_to(hscroll)
	_pool.settle(content, pinned, position)
	_sync_layer()
	layout_cue()
	return content


func add_doors(items: Array) -> void:
	if items.is_empty():
		return
	content.append_array(items)
	_pool.settle(content, pinned, position)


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
	_pool.sync(scroll, hscroll, top)
	if content_layer == null:
		return
	content_layer.position = Vector2(-hscroll, -top - scroll)
	if content_layer.has_method("sync_sticky"):
		content_layer.call("sync_sticky", scroll, hscroll)


static func pins(item: Dictionary) -> bool:
	return bool(item.get("pinned", false)) or bool(item.get("sticky", false)) \
		or STICKY_KINDS.has(str(item.get("kind", "")))


func doors() -> Array:
	return _pool.entries(position)


func hit(p: Vector2) -> String:
	if frozen:
		return ""
	return _pool.hit(p - position, Rect2(Vector2.ZERO, size))


func pinned_hit(p: Vector2) -> String:
	return _pool.pinned_hit(p - position, true)

func more_below() -> bool:
	return (cue or has_heads) and can_scroll() and scroll < max_scroll() - 0.5


func layout_cue() -> void:
	if _cue == null:
		return
	_cue.paint(more_below(), Vector2(size.x, maxf(size.y - _band_reserve, 0.0)))
	if _edge_cues != null:
		_edge_cues.settle(hscroll, max_hscroll(), size)
