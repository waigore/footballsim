class_name LeagueRegionTick
extends Panel


const HEIGHT := 34.0
const RADIUS := 6
const PAD := 8.0
const BOX := 15.0
const MARK_W := 1.8
const LABEL_SIZE := 10

var checked := false
var partial := false
var label := ""

var _box: Panel = null
var _tick: Array = []
var _dash: ColorRect = null
var _text: Label = null


func _init() -> void:
	name = "RegionTick"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	custom_minimum_size = Vector2(0.0, HEIGHT)
	clip_contents = true
	_build()
	_paint()


func setup(next_label: String, is_checked: bool, is_partial: bool) -> void:
	label = next_label
	checked = is_checked
	partial = is_partial
	_paint()


func settle(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true
	_layout()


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
	_dash = ColorRect.new()
	_dash.name = "Dash"
	_dash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.add_child(_dash)
	_text = Label.new()
	_text.name = "Text"
	_text.clip_text = true
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_override("font", UiTheme.bold())
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	add_child(_text)


func _layout() -> void:
	var box_y: float = (size.y - BOX) * 0.5
	_box.position = Vector2(PAD, box_y)
	_box.size = Vector2(BOX, BOX)
	for i in range(_tick.size()):
		var bar := _tick[i] as ColorRect
		bar.size = Vector2(BOX - 5.0, MARK_W)
		bar.pivot_offset = bar.size * 0.5
		bar.position = Vector2(2.5, BOX * 0.5) if i == 0 else Vector2(4.5, BOX * 0.5)
		bar.rotation = -0.7 if i == 0 else 0.8
	_dash.size = Vector2(BOX - 6.0, MARK_W)
	_dash.position = Vector2(3.0, (BOX - MARK_W) * 0.5)
	var text_x: float = PAD + BOX + 8.0
	_text.add_theme_font_size_override("font_size", ChromeDensity.read_size(LABEL_SIZE))
	_text.position = Vector2(text_x, 0.0)
	_text.size = Vector2(maxf(size.x - text_x - PAD, 0.0), size.y)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _paint() -> void:
	add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel"), RADIUS,
		UiTheme.color(&"border"), 1))
	var gold := UiTheme.color(&"gold")
	var box_fill := Color(0, 0, 0, 0)
	var box_edge := Color(gold, 0.55)
	var tick_ink := Color(0, 0, 0, 0)
	var dash_ink := Color(0, 0, 0, 0)
	if checked:
		box_fill = gold
		box_edge = gold
		tick_ink = UiTheme.color(&"ink")
	elif partial:
		box_edge = gold
		dash_ink = gold
	_box.add_theme_stylebox_override("panel", BoardPool.plate(box_fill, 4, box_edge, 1))
	for bar in _tick:
		(bar as ColorRect).color = tick_ink
		(bar as ColorRect).visible = checked
	_dash.color = dash_ink
	_dash.visible = partial and not checked
	_text.text = label
	_text.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_layout()
