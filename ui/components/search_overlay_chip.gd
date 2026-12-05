class_name SearchOverlayChip
extends RefCounted


var panel: Panel = null
var label: Label = null
var kind := ""


func show(rect: Rect2, text: String, chosen: bool, hot: bool) -> void:
	panel.visible = true
	panel.position = rect.position
	panel.size = rect.size
	var fill: Color = UiTheme.color(&"gold") if chosen \
		else Color(1, 1, 1, 0.055 if hot else 0.035)
	panel.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(fill, 6,
		UiTheme.color(&"gold") if chosen else Color(1, 1, 1, 0.09), 1))
	label.position = Vector2.ZERO
	label.size = rect.size
	label.text = text
	label.add_theme_color_override("font_color",
		UiTheme.color(&"ink") if chosen else UiTheme.color(&"soft"))


func text() -> String:
	return label.text


func hide_all() -> void:
	panel.visible = false
