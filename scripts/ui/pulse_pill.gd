class_name PulsePill
extends Panel


const SIZE := 9

var label: Label = null


func _init() -> void:
	name = "Pill"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	label = Label.new()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", SIZE)
	add_child(label)


func show_pill(text: String, selected: bool, touch: bool = false) -> void:
	var box := StyleBoxFlat.new()
	box.set_corner_radius_all(6)
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	box.set_border_width_all(1)
	if selected:
		var accent := UiTheme.color(&"gold")
		box.bg_color = Color(accent, 0.16)
		box.border_color = Color(accent, 0.55)
		label.add_theme_color_override("font_color", accent)
	else:
		box.bg_color = UiTheme.color(&"panel_light")
		box.border_color = UiTheme.color(&"border")
		label.add_theme_color_override("font_color", UiTheme.color(&"soft"))
	add_theme_stylebox_override("panel", box)
	label.text = text
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SIZE))
	settle()


func settle() -> void:
	label.position = Vector2.ZERO
	label.size = size
