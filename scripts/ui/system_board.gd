class_name SystemBoard
extends Control

const ROW_RADIUS := 7
const DOOR_RADIUS := 7
const FIELD_RADIUS := 6
const ROW_LABEL_SIZE := 14
const ROW_HINT_SIZE := 10
const DOOR_SIZE := 15
const FIELD_SIZE := 15
const FIELD_INSET := 10.0
const FIELD_BASELINE := 25.0
const CARET_INSET := 12.0
const CARET_TOP := 9.0
const CARET_W := 2.0
const FIELD_CAPTION_SIZE := 10
const FIELD_CAPTION_DROP := 8.0

var _rows: Array = []
var _doors: Array = []
var _field: Panel = null
var _value: Label = null
var _caption: Label = null
var _caret: ColorRect = null


func _init() -> void:
	name = "SystemBoard"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_field = Panel.new()
	_field.name = "Field"
	_field.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_field.visible = false
	add_child(_field)
	_value = WikiText.label(_field, "Value", ChromeDensity.read_size(FIELD_SIZE), true,
		UiTheme.color(&"text"))
	_caption = WikiText.label(self, "Caption", ChromeDensity.read_size(FIELD_CAPTION_SIZE), true,
		UiTheme.color(&"dim"))
	_caret = WikiText.block(_field, "Caret", UiTheme.color(&"gold"), Vector2.ZERO,
		Vector2(CARET_W, 1.0))
	_caret.visible = false


func settle(items: Array, live: bool) -> void:
	var rows := 0
	var doors := 0
	var fielded := false
	for item in items:
		if bool(item.get("pinned", false)):
			continue
		var rect: Rect2 = item["rect"]
		match str(item.get("kind", "")):
			"row":
				_row_at(_row(rows), rect, item)
				rows += 1
			"field":
				fielded = true
				_field_at(rect, item, live)
				_caption.visible = true
				_caption.add_theme_font_size_override("font_size",
					ChromeDensity.read_size(FIELD_CAPTION_SIZE))
				_caption.text = str(item.get("label", ""))
				WikiText.place(_caption, Vector2(rect.position.x, rect.position.y
					- FIELD_CAPTION_DROP), maxf(rect.size.x, 0.0))
			"button":
				_door_at(_door(doors), rect, item)
				doors += 1
	_field.visible = fielded
	_caption.visible = fielded
	BoardPool.hide_tail(_rows, rows)
	BoardPool.hide_tail(_doors, doors)


func _row_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	panel.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), ROW_RADIUS, UiTheme.color(&"border")))
	var bold := UiTheme.bold()
	var label := panel.get_node("Label") as Label
	var hint := panel.get_node("Hint") as Label
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(ROW_LABEL_SIZE))
	hint.add_theme_font_size_override("font_size", ChromeDensity.read_size(ROW_HINT_SIZE))
	var bases: Array = ChromeRhythm.stack_baselines(rect.size.y, ChromeRhythm.INSET_Y, bold,
		ROW_LABEL_SIZE, ROW_HINT_SIZE)
	var inset: float = ChromeRhythm.INSET_X
	WikiText.fill(label, str(item.get("label", "")),
		Vector2(inset, float(bases[0])), maxf(rect.size.x - inset * 2.0, 0.0))
	WikiText.fill(hint, str(item.get("hint", "")),
		Vector2(inset, float(bases[1])), maxf(rect.size.x - inset * 2.0, 0.0))


func _door_at(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var primary := bool(item.get("primary", false))
	panel.add_theme_stylebox_override("panel", BoardPool.plate(
		UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), DOOR_RADIUS,
		UiTheme.color(&"gold") if primary else UiTheme.color(&"border")))
	var label := panel.get_node("Text") as Label
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(DOOR_SIZE))
	WikiText.fill_color(label, UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
	label.text = str(item.get("label", ""))
	label.position = Vector2.ZERO
	label.size = rect.size


func _field_at(rect: Rect2, item: Dictionary, live: bool) -> void:
	_field.position = rect.position
	_field.size = rect.size
	_field.add_theme_stylebox_override("panel",
		BoardPool.plate(UiTheme.color(&"panel"), FIELD_RADIUS, UiTheme.color(&"gold")))
	var typed := str(item.get("value", ""))
	var px: int = ChromeDensity.read_size(FIELD_SIZE)
	_value.add_theme_font_size_override("font_size", px)
	var base: float = ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), FIELD_SIZE)
	WikiText.fill(_value, typed, Vector2(FIELD_INSET, base),
		maxf(rect.size.x - FIELD_INSET * 2.0, 0.0))
	_caret.visible = live
	if live:
		var typed_w: float = UiTheme.bold().get_string_size(typed, HORIZONTAL_ALIGNMENT_LEFT,
			-1, px).x
		_caret.position = Vector2(minf(CARET_INSET + typed_w, maxf(rect.size.x - 8.0, 0.0)),
			CARET_TOP)
		_caret.size = Vector2(CARET_W, maxf(rect.size.y - CARET_TOP * 2.0, 0.0))


func _row(index: int) -> Panel:
	while _rows.size() <= index:
		var panel := Panel.new()
		panel.name = "Row%d" % _rows.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		WikiText.label(panel, "Label", ChromeDensity.read_size(ROW_LABEL_SIZE), true,
			UiTheme.color(&"text"))
		WikiText.label(panel, "Hint", ChromeDensity.read_size(ROW_HINT_SIZE), false,
			UiTheme.color(&"dim"))
		add_child(panel)
		_rows.append(panel)
	return _rows[index] as Panel


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var panel := Panel.new()
		panel.name = "Door%d" % _doors.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(DOOR_SIZE), true,
			UiTheme.color(&"text"))
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		add_child(panel)
		_doors.append(panel)
	return _doors[index] as Panel
