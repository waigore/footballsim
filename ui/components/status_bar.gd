class_name StatusBar
extends Control


var _background: ColorRect = null
var _line: ColorRect = null
var _context_label: Label = null
var _tip_label: Label = null
var _date_rect := Rect2()
var _date_code := ""
var _signature := ""


func _init() -> void:
	name = "StatusBar"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	focus_mode = Control.FOCUS_NONE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_background = ColorRect.new()
	_background.name = "Background"
	_background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.focus_mode = Control.FOCUS_NONE
	add_child(_background)
	_line = ColorRect.new()
	_line.name = "Line"
	_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_line.focus_mode = Control.FOCUS_NONE
	add_child(_line)
	_context_label = _make_label("Context", UiTheme.color(&"soft"))
	_tip_label = _make_label("Tip", UiTheme.color(&"dim"))
	visible = false


func refresh(values: Dictionary, vp: Vector2, options: Dictionary = {}) -> void:
	var font: Font = UiTheme.medium()
	var margins: Vector4 = options.get("margins", DisplayCaps.safe_area_margins(vp))
	var column: Rect2 = options.get("column", Rect2())
	var header_has_context := bool(options.get("header_has_context", false))
	var signature := _make_signature(values, vp, margins, column,
		header_has_context, font)
	if signature == _signature:
		return
	_signature = signature
	var info := StatusBarLayout.layout(values, vp, font, margins, column, header_has_context)
	if not bool(info["visible"]):
		visible = false
		position = Vector2.ZERO
		size = Vector2.ZERO
		_date_rect = Rect2()
		_date_code = ""
		return
	var rect: Rect2 = info["bar"]
	position = rect.position
	size = rect.size
	visible = true
	_paint_theme()
	_place_label(_context_label, str(info["context"]), info["context_rect"] as Rect2,
		float(info["baseline"]), font)
	_place_label(_tip_label, str(info["tip"]), info["tip_rect"] as Rect2,
		float(info["baseline"]), font)
	_date_rect = info["date_rect"] as Rect2
	_date_code = str(info["date"])


func date_zone() -> Dictionary:
	if not visible or _date_code == "" or _date_rect.size.x <= 0.0:
		return {}
	return {"rect": _date_rect, "date": _date_code}


func add_date_hint(hints: DateHints) -> void:
	if hints == null:
		return
	var zone := date_zone()
	if zone.is_empty():
		return
	var rect: Rect2 = zone["rect"]
	hints.add(rect, str(zone["date"]))


func _make_label(node_name: String, ink: Color) -> Label:
	var label := Label.new()
	label.name = node_name
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.focus_mode = Control.FOCUS_NONE
	label.clip_text = true
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.add_theme_font_override("font", UiTheme.medium())
	label.add_theme_color_override("font_color", ink)
	add_child(label)
	return label


func _paint_theme() -> void:
	var fill: Color = UiTheme.color(&"panel")
	fill.a = 1.0
	_background.color = fill
	_background.position = Vector2.ZERO
	_background.size = size
	_line.color = UiTheme.color(&"border")
	_line.position = Vector2.ZERO
	_line.size = Vector2(size.x, 1.0)


func _place_label(label: Label, text: String, rect: Rect2, baseline: float,
		font: Font) -> void:
	label.visible = text != ""
	if text == "":
		return
	label.text = text
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(StatusBarLayout.SIZE))
	label.position = Vector2(rect.position.x - position.x,
		baseline - ChromeRhythm.ascent(font, StatusBarLayout.SIZE) - position.y)
	label.size = Vector2(rect.size.x, ChromeRhythm.box_h(font, StatusBarLayout.SIZE))


func _make_signature(values: Dictionary, vp: Vector2, margins: Vector4,
		column: Rect2, header_has_context: bool, font: Font) -> String:
	var raw: Array = [
		bool(values.get("save_open", false)),
		str(values.get("save_name", "")),
		str(values.get("season", "")),
		str(values.get("date", "")),
		str(values.get("snapshot_date", "")),
		str(values.get("tip_full", "")),
		str(values.get("tip_short", "")),
		vp.x, vp.y,
		margins.x, margins.y, margins.z, margins.w,
		column.position.x, column.position.y, column.size.x, column.size.y,
		header_has_context,
		ChromeDensity.read_size(StatusBarLayout.SIZE),
		font.get_instance_id() if font != null else 0,
	]
	return str(raw)
