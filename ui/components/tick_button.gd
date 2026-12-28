class_name TickButton
extends Panel

const HEIGHT := 34.0
const RADIUS := 6
const PAD := 8.0
const BOX := 15.0
const TICK_W := 1.8
const LABEL_SIZE := 10
const REASON_SIZE := 8

var checked := false
var disabled := false
var hover := false
var focused := false
var label := ""
var reason := ""
var sub := ""

var _box: Panel = null
var _tick: Array = []
var _text: Label = null
var _hint: Label = null


func _init() -> void:
	name = "TickButton"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	custom_minimum_size = Vector2(0.0, HEIGHT)
	clip_contents = true
	_build()
	_paint()


func _build() -> void:
	_box = Panel.new()
	_box.name = "Box"
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_box)
	for i in range(2):
		var bar := ColorRect.new()
		bar.name = "Tick%d" % i
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.pivot_offset = Vector2.ZERO
		_box.add_child(bar)
		_tick.append(bar)
	_text = Label.new()
	_text.name = "Text"
	_text.clip_text = true
	_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("font", UiTheme.bold())
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	add_child(_text)
	_hint = Label.new()
	_hint.name = "Reason"
	_hint.clip_text = true
	_hint.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint.add_theme_font_override("font", UiTheme.bold())
	_hint.add_theme_font_size_override("font_size", ChromeDensity.read_size(REASON_SIZE))
	add_child(_hint)


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED and _box != null and _text != null and _hint != null:
		_layout()


func setup(next_label: String, is_checked: bool, is_disabled: bool = false,
		next_reason: String = "") -> void:
	label = next_label
	checked = is_checked
	disabled = is_disabled
	reason = next_reason
	_paint()


func set_checked(value: bool) -> void:
	checked = value
	_paint()


func toggle() -> bool:
	if disabled:
		return false
	checked = not checked
	_paint()
	return true


func set_disabled(value: bool, next_reason: String = "") -> void:
	disabled = value
	reason = next_reason
	_paint()


func set_sub(value: String) -> void:
	sub = value
	_layout()
	_paint_sub()


func set_hover(value: bool) -> void:
	if hover == value:
		return
	hover = value
	_paint()


func set_focused(value: bool) -> void:
	if focused == value:
		return
	focused = value
	_paint()


func settle(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true
	_layout()


func _layout() -> void:
	var box_y: float = (size.y - BOX) * 0.5
	_box.position = Vector2(PAD, box_y)
	_box.size = Vector2(BOX, BOX)
	for i in range(_tick.size()):
		var bar := _tick[i] as ColorRect
		bar.size = Vector2(BOX - 5.0, TICK_W)
		bar.pivot_offset = bar.size * 0.5
		bar.position = Vector2(2.5, BOX * 0.5) if i == 0 else Vector2(4.5, BOX * 0.5)
		bar.rotation = -0.7 if i == 0 else 0.8
	var text_x: float = PAD + BOX + 8.0
	var room: float = maxf(size.x - text_x - PAD, 0.0)
	var caption := reason if reason != "" else sub
	var label_h: float = _line_height(LABEL_SIZE)
	var hint_h: float = _line_height(REASON_SIZE)
	if caption == "" or label_h + hint_h > size.y:
		_text.position = Vector2(text_x, 0.0)
		_text.size = Vector2(room, size.y)
		_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_hint.visible = false
		return
	_text.position = Vector2(text_x, 0.0)
	_text.size = Vector2(room, label_h)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_hint.visible = true
	_hint.position = Vector2(text_x, label_h)
	_hint.size = Vector2(room, maxf(size.y - label_h, 0.0))
	_hint.vertical_alignment = VERTICAL_ALIGNMENT_TOP


static func _line_height(size: int) -> float:
	return UiTheme.bold().get_height(ChromeDensity.read_size(size))


static func caption_height() -> float:
	return _line_height(LABEL_SIZE) + _line_height(REASON_SIZE)


func _paint_sub() -> void:
	_hint.text = reason if reason != "" else sub


func _paint() -> void:
	var fill := UiTheme.color(&"panel")
	var edge := UiTheme.color(&"border")
	var width := 1
	var ink := UiTheme.color(&"text")
	if disabled:
		ink = Color(UiTheme.color(&"dim"), 0.55)
	elif focused:
		edge = UiTheme.color(&"gold")
		width = 2
	elif hover:
		fill = UiTheme.color(&"panel_light")
		edge = Color(UiTheme.color(&"gold"), 0.45)
	add_theme_stylebox_override("panel", BoardPool.plate(fill, RADIUS, edge, width))
	var gold := UiTheme.color(&"gold")
	var box_fill := Color(0, 0, 0, 0)
	var box_edge := Color(UiTheme.color(&"dim"), 0.65)
	var tick_ink := Color(0, 0, 0, 0)
	if disabled:
		box_edge = Color(UiTheme.color(&"dim"), 0.3)
		if checked:
			box_fill = Color(UiTheme.color(&"dim"), 0.25)
			tick_ink = Color(UiTheme.color(&"dim"), 0.55)
	elif checked:
		box_fill = gold
		box_edge = gold
		tick_ink = UiTheme.color(&"ink")
	else:
		box_edge = Color(gold, 0.55)
	_box.add_theme_stylebox_override("panel", BoardPool.plate(box_fill, 4, box_edge, 1))
	for bar in _tick:
		(bar as ColorRect).color = tick_ink
		(bar as ColorRect).visible = checked
	_text.text = label
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	_text.add_theme_color_override("font_color", ink)
	_paint_sub()
	_hint.add_theme_font_size_override("font_size", ChromeDensity.read_size(REASON_SIZE))
	_hint.add_theme_color_override("font_color", Color(UiTheme.color(&"dim"), 0.85))
	_layout()
