class_name StoryPill
extends Panel

const PX := 10
const PAD_X := 8.0
const PAD_Y := 4.0

var _text: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_text = LeafText.label("Text", PX, HORIZONTAL_ALIGNMENT_CENTER, true)
	_text.clip_text = true
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.add_theme_font_override("font", UiTheme.bold())
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(PX))
	add_child(_text)


static func tone(tag: String) -> StringName:
	match tag:
		"RELEGATION", "HOT SEAT", "10-MAN WIN":
			return &"danger"
		"GIANT-KILLING", "COMEBACK", "STREAK", "STREAK SNAPPED":
			return &"live"
	return &"gold"


static func height_for() -> float:
	return ChromeRhythm.box_h(UiTheme.bold(), PX) + PAD_Y * 2.0


static func width_for(tag: String) -> float:
	return InterestNames.width(UiTheme.bold(), tag.to_upper(), PX) + PAD_X * 2.0


func show_tag(tag: String) -> void:
	var text := tag.to_upper()
	_text.text = text
	_text.add_theme_font_override("font", UiTheme.bold())
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(PX))
	size = Vector2(width_for(tag), height_for())
	var ink := UiTheme.color(tone(tag))
	_text.add_theme_color_override("font_color", ink)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_text.position = Vector2(PAD_X, PAD_Y)
	_text.size = Vector2(maxf(size.x - PAD_X * 2.0, 0.0), maxf(size.y - PAD_Y * 2.0, 0.0))
	var box := StyleBoxFlat.new()
	box.bg_color = Color(ink, 0.16)
	box.border_color = Color(ink, 0.75)
	box.set_border_width_all(1)
	box.set_corner_radius_all(4)
	add_theme_stylebox_override("panel", box)
	visible = true
