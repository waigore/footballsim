class_name EuropeStagePillView
extends RefCounted


static func paint_chip(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	_paint(panel, rect, item,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel"),
		&"gold" if on else &"border", &"ink" if on else &"soft", 0)


static func paint_door(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	_paint(panel, rect, item, UiTheme.color(&"gold"), &"gold", &"ink", 0)


static func paint_tab(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	_paint(panel, rect, item,
		UiTheme.color(&"panel_light") if on else UiTheme.color(&"panel"),
		&"gold" if on else &"border", &"text" if on else &"dim",
		EuropeChromeParts.TAB_ON_SIZE if on else EuropeChromeParts.TAB_OFF_SIZE)


static func _paint(panel: Panel, rect: Rect2, item: Dictionary, fill: Color,
		border: StringName, ink: StringName, px: int) -> void:
	panel.position = rect.position
	panel.size = rect.size
	WikiText.style_panel(panel, fill, 5, UiTheme.color(border), 1)
	var label := panel.get_node("Text") as Label
	label.add_theme_color_override("font_color", UiTheme.color(ink))
	if px > 0:
		label.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	var fsize := label.get_theme_font_size("font_size")
	var font := label.get_theme_font("font")
	var asc: float = font.get_ascent(fsize) if font != null else float(fsize)
	var desc: float = font.get_descent(fsize) if font != null else float(fsize) * 0.2
	var high := maxf(rect.size.y - desc, asc)
	var base := clampf(rect.size.y * 0.5 + EuropeChromeParts.RISE, asc, high)
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5, base)
	panel.visible = true
