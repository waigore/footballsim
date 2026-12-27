class_name FloorOptionRow
extends Panel

const PAD := 5.0
const MARK_W := 3.0
const LABEL_SIZE := 11
const ROW_RADIUS := 5
const FLAG_GAP := 6.0
const INSET := 4.0

var _mark: ColorRect = null
var _label: Label = null
var _flag: TextureRect = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plate(Color(0, 0, 0, 0), Color(0, 0, 0, 0), 0)
	_mark = ColorRect.new()
	_mark.name = "Mark"
	_mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mark.visible = false
	_mark.color = UiTheme.color(&"gold")
	add_child(_mark)
	_flag = TextureRect.new()
	_flag.name = "Flag"
	_flag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_flag.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_flag.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_flag.visible = false
	add_child(_flag)
	_label = Label.new()
	_label.name = "Text"
	_label.clip_text = true
	_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	add_child(_label)


func paint(text: String, on: bool, lit: bool, flag: Texture2D = null,
		heading: bool = false, indent: float = 0.0) -> void:
	var fill := Color(0, 0, 0, 0)
	var edge := Color(0, 0, 0, 0)
	var ink := UiTheme.color(&"text")
	if heading:
		ink = UiTheme.color(&"dim")
		on = false
		lit = false
	elif on:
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
	var left: float = MARK_W + 8.0 + indent
	_flag.visible = flag != null
	if flag != null:
		var box := Vector2(clampf(size.y * 0.34, 9.0, 13.0) * 4.0 / 3.0,
			clampf(size.y * 0.34, 9.0, 13.0))
		_flag.texture = flag
		_flag.position = Vector2(left, (size.y - box.y) * 0.5)
		_flag.size = box
		left += box.x + FLAG_GAP
	_label.text = text
	_label.add_theme_color_override("font_color", ink)
	_label.position = Vector2(left, 0.0)
	_label.size = Vector2(maxf(size.x - left - INSET, 0.0), size.y)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _plate(fill: Color, edge: Color, width: int) -> void:
	add_theme_stylebox_override("panel", BoardPool.plate(fill, ROW_RADIUS, edge, width))