class_name DebugBadge
extends MarginContainer


const INSET := 8

var label: Label = null


func _init() -> void:
	name = "DebugBadge"
	theme = UiTheme.theme()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	grow_horizontal = Control.GROW_DIRECTION_BEGIN
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	for side in ["left", "top", "right", "bottom"]:
		add_theme_constant_override("margin_" + side, INSET)
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.add_theme_stylebox_override("panel", UiTheme.style(&"Panel", &"chip"))
	add_child(chip)
	label = Label.new()
	label.theme_type_variation = &"Caption"
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_color_override("font_color", UiTheme.color(&"gold"))
	chip.add_child(label)


static func text_for(port: int, bridge_ok: bool) -> String:
	if not bridge_ok:
		return "DEBUG (bridge off)"
	return "DEBUG :%d" % port


func show_status(port: int, bridge_ok: bool) -> void:
	label.text = text_for(port, bridge_ok)


func apply_margins(extra: Vector4) -> void:
	add_theme_constant_override("margin_left", INSET + int(round(extra.x)))
	add_theme_constant_override("margin_top", INSET + int(round(extra.y)))
	add_theme_constant_override("margin_right", INSET + int(round(extra.z)))
	add_theme_constant_override("margin_bottom", INSET + int(round(extra.w)))


func apply_safe(vp: Vector2) -> void:
	apply_margins(DisplayCaps.safe_area_margins(vp))
