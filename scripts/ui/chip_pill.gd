class_name ChipPill
extends Panel

const SIZE := &"label"
const READ_SIZE := &"body"
const PAD := 6.0


static func height(design_h: float = 0.0) -> float:
	return maxf(design_h, ChromeRhythm.box_h(UiTypography.font(SIZE), SIZE) + PAD)


var label: Label = null


func _init() -> void:
	name = "Chip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	var box := StyleBoxFlat.new()
	box.bg_color = UiTheme.color(&"gold").darkened(0.15)
	box.border_color = UiTheme.color(&"gold")
	box.set_border_width_all(1)
	box.set_corner_radius_all(5)
	box.content_margin_left = 0.0
	box.content_margin_right = 0.0
	box.content_margin_top = 0.0
	box.content_margin_bottom = 0.0
	add_theme_stylebox_override("panel", box)
	label = Label.new()
	label.name = "Text"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.clip_text = true
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UiTypography.apply(label, SIZE)
	label.add_theme_color_override("font_color", UiTheme.color(&"ink"))
	add_child(label)


func show_text(text: String, text_size: Variant = SIZE) -> void:
	label.text = text
	if text_size is StringName or text_size is String:
		UiTypography.apply(label, StringName(text_size))
	else:
		label.add_theme_font_size_override("font_size", UiTypography.resolve(text_size))
	settle()


func settle() -> void:
	label.position = Vector2.ZERO
	label.size = size
