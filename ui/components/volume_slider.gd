class_name VolumeSlider
extends Control

const BAR_H := 10.0
const KNOB := 18.0
const GRAB := 20.0
const HEIGHT := 44.0

var value := 0.0

var _track: ColorRect = null
var _fill: ColorRect = null
var _knob: Panel = null


func _init() -> void:
	custom_minimum_size = Vector2(60.0, HEIGHT)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_track = ColorRect.new()
	_track.name = "Track"
	_track.color = Color(1.0, 1.0, 1.0, 0.18)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_track)

	_fill = ColorRect.new()
	_fill.name = "Fill"
	_fill.color = UiTheme.color(&"gold")
	_fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fill)

	_knob = Panel.new()
	_knob.name = "Knob"
	_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring := StyleBoxFlat.new()
	ring.set_corner_radius_all(int(KNOB * 0.5))
	ring.bg_color = UiTheme.color(&"text")
	_knob.add_theme_stylebox_override("panel", ring)
	add_child(_knob)


func set_value(next: float) -> void:
	value = clampf(next, 0.0, 1.0)
	_lay_out()


func bar_rect() -> Rect2:
	if _track == null:
		return Rect2()
	return _track.get_global_rect()


func grab_rect() -> Rect2:
	return bar_rect().grow_individual(0.0, GRAB, 0.0, GRAB)


func value_at(p: Vector2) -> float:
	var bar := bar_rect()
	if not grab_rect().has_point(p):
		return -1.0
	return clampf((p.x - bar.position.x) / maxf(bar.size.x, 1.0), 0.0, 1.0)


func _lay_out() -> void:
	if _track == null:
		return
	var w := size.x
	var y := (size.y - BAR_H) * 0.5
	_track.position = Vector2(0.0, y)
	_track.size = Vector2(w, BAR_H)
	var filled := w * value
	_fill.position = Vector2(0.0, y)
	_fill.size = Vector2(filled, BAR_H)
	_knob.size = Vector2(KNOB, KNOB)
	_knob.position = Vector2(filled - KNOB * 0.5, size.y * 0.5 - KNOB * 0.5)


func settle() -> void:
	_lay_out()
