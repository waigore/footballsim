class_name SwitchButton
extends Button

const WIDTH := 96.0
const HEIGHT := 44.0
const RADIUS := 8

var on := false
var hover := false


func _init() -> void:
	custom_minimum_size = Vector2(WIDTH, HEIGHT)
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = HORIZONTAL_ALIGNMENT_CENTER
	theme = UiTheme.theme()


func set_on(value: bool) -> void:
	on = value
	text = "ON" if on else "OFF"
	_paint()


func set_hover(value: bool) -> void:
	if hover == value:
		return
	hover = value
	_paint()


func _paint() -> void:
	var gold := UiTheme.color(&"gold")
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(RADIUS)
	box.bg_color = Color(0.16, 0.13, 0.05, 0.96) if on else Color(0.05, 0.075, 0.09, 0.96)
	var edge: float = 0.45 if on else (0.16 if hover else 0.07)
	box.border_color = Color(gold.r, gold.g, gold.b, edge)
	box.set_border_width_all(1)
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("hover", box)
	add_theme_stylebox_override("pressed", box)
	add_theme_stylebox_override("focus", box)
	var ink: Color = gold if on else UiTheme.color(&"dim")
	add_theme_color_override("font_color", ink)
	add_theme_color_override("font_hover_color", ink)
	add_theme_color_override("font_pressed_color", ink)
	add_theme_font_override("font", UiTheme.bold())
	add_theme_font_size_override("font_size", 13)
