class_name CustomClubLockToggle
extends Control

const SIZE := 44.0
const BODY := Rect2(12.0, 22.0, 20.0, 16.0)
const TOP := Rect2(15.0, 10.0, 14.0, 4.0)
const LEFT := Rect2(15.0, 10.0, 4.0, 14.0)
const RIGHT := Rect2(25.0, 10.0, 4.0, 14.0)

var locked := false
var hover := false

var _bg: Panel = null
var _body: Panel = null
var _top: ColorRect = null
var _left: ColorRect = null
var _right: ColorRect = null


func _init() -> void:
	name = "LockToggle"
	custom_minimum_size = Vector2(SIZE, SIZE)
	size = Vector2(SIZE, SIZE)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.theme()
	_bg = Panel.new()
	_bg.name = "Bg"
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_body = Panel.new()
	_body.name = "Body"
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_top = _bar("ShackleTop", TOP)
	_left = _bar("ShackleLeft", LEFT)
	_right = _bar("ShackleRight", RIGHT)
	_paint()


func setup(is_locked: bool) -> void:
	locked = is_locked
	_paint()


func set_hover(on: bool) -> void:
	if hover == on:
		return
	hover = on
	_paint()


func _bar(node_name: String, rect: Rect2) -> ColorRect:
	var bar := ColorRect.new()
	bar.name = node_name
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.position = rect.position
	bar.size = rect.size
	add_child(bar)
	return bar


func _paint() -> void:
	_bg.position = Vector2.ZERO
	_bg.size = Vector2(SIZE, SIZE)
	var bg := StyleBoxFlat.new()
	bg.bg_color = UiTheme.color(&"panel_light") if hover else UiTheme.color(&"panel")
	bg.border_color = UiTheme.color(&"border")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(6)
	_bg.add_theme_stylebox_override("panel", bg)
	var ink := UiTheme.color(&"gold") if locked else UiTheme.color(&"soft")
	_body.position = BODY.position
	_body.size = BODY.size
	var box := StyleBoxFlat.new()
	box.bg_color = ink
	box.set_corner_radius_all(3)
	_body.add_theme_stylebox_override("panel", box)
	_top.color = ink
	_left.color = ink
	_right.color = ink
	_left.visible = locked
