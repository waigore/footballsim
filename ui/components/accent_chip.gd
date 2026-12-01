class_name AccentChip
extends Panel


const SIZE := 10
const RADIUS := 6

var text := ""

var _label: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()


func _build() -> void:
	_label = Label.new()
	_label.name = "Label"
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SIZE))
	_label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	add_child(_label)


func show_chip(rect: Rect2, label: String) -> void:
	position = rect.position
	size = rect.size
	visible = true
	text = label
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"panel_light")
	box.set_corner_radius_all(RADIUS)
	box.border_color = UiTheme.color(&"gold")
	box.set_border_width_all(1)
	add_theme_stylebox_override("panel", box)
	_label.text = label
	_label.position = Vector2(10.0, 0.0)
	_label.size = Vector2(maxf(size.x - 20.0, 0.0), size.y)
