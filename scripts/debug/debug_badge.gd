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
	UiTypography.apply(label, &"caption")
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


func rect_for(vp: Vector2) -> Rect2:
	var safe := DisplayCaps.safe_area_margins(vp)
	var font: Font = UiTypography.font(&"caption")
	var px: int = UiTypography.size(&"caption")
	if px <= 0:
		px = 10
	var text := label.text if label != null else ""
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x \
		if font != null else 0.0
	var text_h: float = font.get_height(px) if font != null else float(px) * 1.4
	var chip_w: float = text_w + 28.0
	var chip_h: float = text_h + 8.0
	var width: float = chip_w + INSET * 2.0 + safe.x + safe.z
	var height: float = chip_h + INSET * 2.0 + safe.y + safe.w
	return Rect2(vp.x - width, vp.y - height, width, height)
