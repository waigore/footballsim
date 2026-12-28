class_name FloorSelect
extends Panel

signal picked(index: int)

const HEIGHT := 34.0
const RADIUS := 6
const PAD := 8.0
const LABEL_SIZE := 10
const CARET_W := 8.0
const CARET_H := 2.0

var options: Array = []
var index := 0
var opened := false
var disabled := false
var hover := false
var flag: Texture2D = null

var _label: Label = null
var _flag: TextureRect = null
var _caret: VBoxContainer = null
var _caret_rows: Array = []
var _row: HBoxContainer = null


func _init() -> void:
	name = "FloorSelect"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	custom_minimum_size = Vector2(0.0, HEIGHT)
	clip_contents = true
	_build()


func _build() -> void:
	_row = HBoxContainer.new()
	_row.name = "Row"
	_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_row.add_theme_constant_override("separation", 8)
	add_child(_row)
	_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	_row.offset_left = PAD
	_row.offset_right = -PAD
	_flag = TextureRect.new()
	_flag.name = "Flag"
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flag.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_flag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_flag.visible = false
	_row.add_child(_flag)
	_label = Label.new()
	_label.name = "Value"
	_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	_row.add_child(_label)
	_caret = VBoxContainer.new()
	_caret.name = "Caret"
	_caret.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_caret.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_caret.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_caret.add_theme_constant_override("separation", 0)
	_caret.custom_minimum_size = Vector2(CARET_W, CARET_H * 4.0)
	_row.add_child(_caret)
	for i in range(4):
		var seat := CenterContainer.new()
		seat.name = "Row%d" % i
		seat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bar := ColorRect.new()
		bar.name = "Bar%d" % i
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.color = UiTheme.color(&"soft")
		seat.add_child(bar)
		_caret.add_child(seat)
		_caret_rows.append(bar)


func set_options(labels: Array, chosen: int, chosen_flag: Texture2D = null) -> void:
	options = labels.duplicate()
	index = clampi(chosen, 0, maxi(options.size() - 1, 0))
	flag = chosen_flag
	_paint()


func set_flag(value: Texture2D) -> void:
	flag = value
	_paint()


func label_text() -> String:
	if options.is_empty():
		return ""
	return str(options[clampi(index, 0, options.size() - 1)])


func value() -> String:
	return label_text()


func set_open(value: bool) -> void:
	opened = value
	_paint()


func set_disabled(value: bool) -> void:
	disabled = value
	_paint()


func set_hover(value: bool) -> void:
	if hover == value:
		return
	hover = value
	_paint()


func settle(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true
	_paint()


func _paint() -> void:
	var fill := UiTheme.color(&"panel")
	var edge := UiTheme.color(&"border")
	var ink := UiTheme.color(&"text")
	if disabled:
		ink = Color(UiTheme.color(&"dim"), 0.55)
	elif opened:
		fill = Color(UiTheme.color(&"gold"), 0.16)
		edge = UiTheme.color(&"gold")
		ink = UiTheme.color(&"gold")
	elif hover:
		fill = UiTheme.color(&"panel_light")
		edge = Color(UiTheme.color(&"gold"), 0.45)
	add_theme_stylebox_override("panel", BoardPool.plate(fill, RADIUS, edge, 1))
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	_label.text = label_text()
	_label.add_theme_color_override("font_color", ink)
	_flag.visible = flag != null
	if flag != null:
		var row_h := size.y if size.y > 0.0 else HEIGHT
		var flag_h := clampf(row_h * 0.34, 9.0, 14.0)
		var box := Vector2(flag_h * 4.0 / 3.0, flag_h)
		_flag.texture = flag
		_flag.custom_minimum_size = box
	_paint_caret(ink)


func _paint_caret(ink: Color) -> void:
	for i in range(_caret_rows.size()):
		var bar := _caret_rows[i] as ColorRect
		var step := i if not opened else _caret_rows.size() - 1 - i
		bar.custom_minimum_size = Vector2(CARET_W - float(step) * 2.0, CARET_H)
		bar.size = bar.custom_minimum_size
		bar.color = ink
