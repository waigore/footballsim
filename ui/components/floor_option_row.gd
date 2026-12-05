class_name FloorOptionRow
extends Panel

const PAD := 5.0
const MARK_W := 3.0
const LABEL_SIZE := 11
const ROW_RADIUS := 5

var _mark: ColorRect = null
var _label: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
	_mark = ColorRect.new()
	_mark.name = "Mark"
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	_mark.color = UiTheme.color(&"gold")
	add_child(_mark)
	_label = Label.new()
	_label.name = "Text"
	_label.clip_text = true
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	add_child(_label)


func paint(text: String, on: bool, lit: bool) -> void:
	var fill := Color(0, 0, 0, 0)
	var edge := Color(0, 0, 0, 0)
	var ink := UiTheme.color(&"text")
	if on:
		fill = Color(UiTheme.color(&"gold"), 0.16)
		edge = Color(UiTheme.color(&"gold"), 0.55)
		ink = UiTheme.color(&"gold")
	elif lit:
		fill = UiTheme.color(&"panel_light")
		edge = UiTheme.color(&"border")
	_plate(fill, edge, 1 if edge.a > 0.0 else 0)
	_mark.visible = lit
	_mark.position = Vector2(2.0, PAD)
	_mark.size = Vector2(MARK_W, maxf(size.y - PAD * 2.0, 0.0))
	_label.text = text
	_label.add_theme_color_override("font_color", ink)
	_label.position = Vector2(MARK_W + 8.0, 0.0)
	_label.size = Vector2(maxf(size.x - MARK_W - 12.0, 0.0), size.y)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _plate(fill: Color, edge: Color, width: int) -> void:
	add_theme_stylebox_override("panel", BoardPool.plate(fill, ROW_RADIUS, edge, width))