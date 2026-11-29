class_name MenuDoor
extends Button

const PRIMARY := "primary"
const PLAIN := "plain"
const HINT_EDGE := 20.0

var role := PLAIN
var hover := false
var hint := ""

var _hint: Label = null


func _init() -> void:
	alignment = HORIZONTAL_ALIGNMENT_LEFT
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	add_theme_font_size_override("font_size", 20)
	_hint = Label.new()
	_hint.name = "Hint"
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_hint.clip_text = true
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", UiTheme.medium())
	_hint.add_theme_font_size_override("font_size", 10)
	add_child(_hint)


func setup(label: String, key_hint: String, is_primary: bool) -> void:
	text = label
	hint = key_hint
	role = PRIMARY if is_primary else PLAIN
	_hint.text = hint
	_paint()


func set_hover(on: bool) -> void:
	if hover == on:
		return
	hover = on
	_paint()


func settle() -> void:
	if _hint == null:
		return
	_hint.position = Vector2.ZERO
	_hint.size = Vector2(maxf(size.x - HINT_EDGE, 0.0), size.y)


func _paint() -> void:
	if role == PRIMARY:
		var base := UiTheme.box(&"Button", &"primary")
		var lit := UiTheme.box(&"Button", &"primary_hover")
		_override(lit if hover and lit != null else base)
		_ink(UiTheme.color(&"ink"))
		_hint.add_theme_color_override("font_color", Color(0.20, 0.17, 0.08))
	else:
		var base := UiTheme.box(&"Button", &"normal")
		var lit := UiTheme.box(&"Button", &"hover")
		_override(lit if hover and lit != null else base)
		_ink(UiTheme.color(&"text"))
		_hint.add_theme_color_override("font_color", UiTheme.color(&"dim"))


func _ink(color: Color) -> void:
	add_theme_color_override("font_color", color)
	add_theme_color_override("font_hover_color", color)
	add_theme_color_override("font_pressed_color", color)


func _override(box: StyleBox) -> void:
	if box == null:
		return
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("hover", box)
	add_theme_stylebox_override("pressed", box)
	add_theme_stylebox_override("focus", box)
