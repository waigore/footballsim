class_name PickerDoor
extends Button

const PLAIN := "plain"
const PRIMARY := "primary"
const SELECTED := "selected"

var mode := PLAIN
var hover := false

var _label: Label = null
var _hint: Label = null


func _init() -> void:
	focus_mode = Control.FOCUS_NONE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_label = _make_label()
	add_child(_label)
	_hint = _make_label()
	add_child(_hint)


func _make_label() -> Label:
	var label := Label.new()
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func setup(label: String, next_mode: String = PLAIN, size: Variant = &"body",
		hint: String = "") -> void:
	mode = next_mode
	_label.text = label
	_hint.text = hint
	_hint.visible = hint != ""
	if size is StringName or size is String:
		if hint != "":
			UiTypography.apply_pair(_label, _hint, StringName(size), &"caption")
		else:
			UiTypography.apply(_label, StringName(size))
			UiTypography.apply(_hint, &"caption")
	else:
		_label.add_theme_font_override("font", UiTheme.bold())
		_label.add_theme_font_size_override("font_size", UiTypography.resolve(size))
		UiTypography.apply(_hint, &"caption")
	_paint()
	settle()


func set_hover(on: bool) -> void:
	if hover == on:
		return
	hover = on
	_paint()


func settle() -> void:
	var w := size.x
	var h := size.y
	var raised := _hint.visible
	if not raised:
		_label.position = Vector2.ZERO
		_label.size = Vector2(w, h)
		return
	var label_h := _line_h(_label)
	var hint_h := _line_h(_hint)
	var top := maxf((h - (label_h + ChromeRhythm.ROW_PAD + hint_h)) * 0.5, 0.0)
	_label.position = Vector2(0.0, top)
	_label.size = Vector2(w, label_h)
	_hint.position = Vector2(0.0, top + label_h + ChromeRhythm.ROW_PAD)
	_hint.size = Vector2(w, hint_h)


static func _line_h(label: Label) -> float:
	return ChromeRhythm.box_h(label.get_theme_font("font"),
		label.get_theme_font_size("font_size"))


func _paint() -> void:
	if mode == PRIMARY:
		var base := UiTheme.box(&"Button", &"primary")
		var lit := UiTheme.box(&"Button", &"primary_hover")
		_override(lit if hover and lit != null else base)
		_ink(UiTheme.color(&"ink"), Color(0.20, 0.17, 0.08))
	elif mode == SELECTED:
		var gold := UiTheme.color(&"gold")
		var box := StyleBoxFlat.new()
		box.set_corner_radius_all(6)
		box.bg_color = gold.darkened(0.1)
		box.border_color = gold
		box.set_border_width_all(1)
		_override(box)
		_ink(UiTheme.color(&"ink"), UiTheme.color(&"ink"))
	else:
		var base := UiTheme.box(&"Button", &"normal")
		var lit := UiTheme.box(&"Button", &"hover")
		var box: StyleBox = lit if hover and lit != null else base
		_override(box)
		var ink: Color = UiTheme.color(&"text") if hover else UiTheme.color(&"dim")
		_ink(ink, ink)


func _ink(main: Color, hint: Color) -> void:
	_label.add_theme_color_override("font_color", main)
	_hint.add_theme_color_override("font_color", hint)


func _override(box: StyleBox) -> void:
	if box == null:
		return
	add_theme_stylebox_override("normal", box)
	add_theme_stylebox_override("hover", box)
	add_theme_stylebox_override("pressed", box)
	add_theme_stylebox_override("focus", box)
