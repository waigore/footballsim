class_name PlanChip
extends Button

const AUTO := "AUTO"
const WATCH := "WATCH"
const FOLLOWED := "FOLLOWED"

var watching := false
var followed := false
var hover := false


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	add_theme_font_override("font", UiTheme.bold())
	add_theme_font_size_override("font_size", 10)
	_paint()


func setup(is_watching: bool, is_followed: bool = false) -> void:
	watching = is_watching
	followed = is_followed
	text = FOLLOWED if followed else (WATCH if watching else AUTO)
	_paint()


func set_hover(value: bool) -> void:
	if hover == value:
		return
	hover = value
	_paint()


func _paint() -> void:
	var gold := UiTheme.color(&"gold")
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(5)
	var on := followed or watching
	box.bg_color = gold.darkened(0.15) if on else UiTheme.color(&"panel_light")
	box.border_color = gold if on else Color(UiTheme.color(&"soft"), 0.78)
	box.set_border_width_all(1)
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("hover", box)
	add_theme_stylebox_override("pressed", box)
	add_theme_stylebox_override("focus", box)
	var ink: Color = UiTheme.color(&"ink") if on else UiTheme.color(&"text")
	add_theme_color_override("font_color", ink)
	add_theme_color_override("font_hover_color", ink)
	add_theme_color_override("font_pressed_color", ink)
