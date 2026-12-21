class_name DebugChromeKit
extends RefCounted


const EDGE := 20
const GAP := 10
const WIDE := 460.0


static func sheet(node_name: String) -> Array:
	var panel := PanelContainer.new()
	panel.name = node_name
	panel.theme = UiTheme.theme()
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	panel.custom_minimum_size = Vector2(WIDE, 0.0)
	var box := UiTheme.style(&"Panel", &"sheet")
	if box != null:
		panel.add_theme_stylebox_override("panel", box)
	var pad := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		pad.add_theme_constant_override("margin_" + side, EDGE)
	panel.add_child(pad)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", GAP)
	pad.add_child(rows)
	return [panel, rows]


static func label(text: String, role: StringName = &"Body", wrap: bool = true) -> Label:
	var out := Label.new()
	out.text = text
	out.theme_type_variation = role
	out.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wrap else TextServer.AUTOWRAP_OFF
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return out


static func door(text: String, on_press: Callable, role: String = DoorButton.PLAIN) -> DoorButton:
	var out := DoorButton.new()
	out.setup(text, role)
	out.name = text.replace(" ", "")
	out.mouse_filter = Control.MOUSE_FILTER_STOP
	out.pressed.connect(on_press)
	return out


static func row(children: Array) -> HBoxContainer:
	var out := HBoxContainer.new()
	out.add_theme_constant_override("separation", GAP)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in children:
		out.add_child(child)
	return out


static func centered(child: Control) -> CenterContainer:
	var out := CenterContainer.new()
	out.set_anchors_preset(Control.PRESET_FULL_RECT)
	out.mouse_filter = Control.MOUSE_FILTER_IGNORE
	out.add_child(child)
	return out
