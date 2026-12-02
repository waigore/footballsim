class_name PinnedStrip
extends Control

const BUTTON_SIZE := 15
const SWITCH_SIZE := 12
const CHIP_SIZE := 13

var _ground: ColorRect = null
var _ground_edge: ColorRect = null
var _doors: Array = []


func _init() -> void:
	name = "PinnedStrip"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_ground = _rect("Ground", Color(UiTheme.color(&"bg"), 0.96))
	_ground_edge = _rect("GroundEdge", _band_edge())


func settle(items: Array, vp: Vector2) -> void:
	size = vp
	var ground := Rect2()
	for item in items:
		var bar := float(item.get("bar", 0.0))
		if bar > 0.0:
			ground = Rect2(0.0, vp.y - bar, vp.x, bar)
			break
	_ground.visible = ground.size.y > 0.0
	_ground.position = ground.position
	_ground.size = ground.size
	_ground_edge.visible = ground.size.y > 0.0
	_ground_edge.position = ground.position
	_ground_edge.size = Vector2(ground.size.x, 1.0)
	var used := 0
	for item in items:
		_door_at(used, item["rect"] as Rect2, item)
		used += 1
	for i in range(used, _doors.size()):
		(_doors[i] as Control).visible = false


func _door_at(index: int, rect: Rect2, item: Dictionary) -> void:
	var panel := _door(index)
	panel.position = rect.position
	panel.size = rect.size
	var label := panel.get_node("Text") as Label
	var kind := str(item.get("kind", ""))
	if kind == "band":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(Color(UiTheme.color(&"bg"), 0.97), 0,
			Color(0, 0, 0, 0), 1))
		label.visible = false
		panel.visible = true
		return
	if kind == "choice":
		var on := bool(item.get("selected", false))
		panel.add_theme_stylebox_override("panel", BoardPool.plate(
			UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel_light"), 6,
			UiTheme.color(&"gold") if on else UiTheme.color(&"border"), 1))
		label.add_theme_color_override("font_color",
			UiTheme.color(&"ink") if on else UiTheme.color(&"soft"))
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(SWITCH_SIZE))
		WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
			SWITCH_SIZE, rect), rect.size.x * 0.5,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), SWITCH_SIZE))
	elif kind == "chip":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel_light"), 5,
			Color(0, 0, 0, 0), 0))
		label.add_theme_color_override("font_color", UiTheme.color(&"text"))
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHIP_SIZE))
		WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
			CHIP_SIZE, rect), rect.size.x * 0.5,
			ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), CHIP_SIZE))
	elif kind == "inline":
		panel.add_theme_stylebox_override("panel", BoardPool.plate(Color(0, 0, 0, 0), 0,
			Color(0, 0, 0, 0), 0))
		label.add_theme_color_override("font_color", UiTheme.color(&"dim"))
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(CHIP_SIZE - 3))
		WikiText.fill(label, str(item.get("label", "")),
			Vector2(0.0, ChromeRhythm.ascent(UiTheme.bold(), CHIP_SIZE - 3)), rect.size.x)
	else:
		_paint_button(panel, rect, item, label)
	label.visible = true
	panel.visible = true


func _paint_button(panel: Panel, rect: Rect2, item: Dictionary, label: Label) -> void:
	var primary := bool(item.get("primary", false))
	var enabled := not bool(item.get("disabled", false))
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(BUTTON_SIZE))
	if not enabled:
		panel.add_theme_stylebox_override("panel", BoardPool.plate(UiTheme.color(&"panel"), 7,
			UiTheme.color(&"border"), 1))
		label.add_theme_color_override("font_color",
			Color(UiTheme.color(&"dim"), 0.55))
	else:
		panel.add_theme_stylebox_override("panel", BoardPool.plate(
			UiTheme.color(&"gold") if primary else UiTheme.color(&"panel_light"), 7,
			Color(UiTheme.color(&"gold"), 0.85) if primary else Color(0, 0, 0, 0),
			1 if primary else 0))
		label.add_theme_color_override("font_color",
			UiTheme.color(&"ink") if primary else UiTheme.color(&"text"))
	WikiText.center(label, ChromeRhythm.chip(str(item.get("label", "")), UiTheme.bold(),
		BUTTON_SIZE, rect), rect.size.x * 0.5,
		ChromeRhythm.row_baseline(rect.size.y, UiTheme.bold(), BUTTON_SIZE))


func _door(index: int) -> Panel:
	while _doors.size() <= index:
		var panel := Panel.new()
		panel.name = "Door%d" % _doors.size()
		panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var label := WikiText.label(panel, "Text", ChromeDensity.read_size(BUTTON_SIZE), true,
			UiTheme.color(&"text"))
		label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		add_child(panel)
		_doors.append(panel)
	return _doors[index] as Panel


func _rect(node_name: String, colour: Color) -> ColorRect:
	var out := ColorRect.new()
	out.name = node_name
	out.color = colour
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.visible = false
	add_child(out)
	return out


static func _band_edge() -> Color:
	return Color(UiTheme.color(&"text"), 0.08)
