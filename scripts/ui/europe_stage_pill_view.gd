class_name EuropeStagePillView
extends RefCounted


static func paint_chip(panel: Panel, rect: Rect2, item: Dictionary) -> void:
	var on := bool(item.get("selected", false))
	_paint(panel, rect, item,
		UiTheme.color(&"gold").darkened(0.1) if on else UiTheme.color(&"panel"),
		&"gold" if on else &"border", &"ink" if on else &"soft", 0)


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
	var base := _baseline(label, rect)
	WikiText.center(label, str(item.get("label", "")), rect.size.x * 0.5, base)
	panel.visible = true


static func _baseline(label: Label, rect: Rect2) -> float:
	var base: float = rect.size.y * 0.5 + EuropeChromeParts.RISE
	var font := label.get_theme_font("font")
	if font == null:
		return base
	var px := label.get_theme_font_size("font_size")
	var asc := font.get_ascent(px)
	var desc := font.get_descent(px)
	if asc + desc >= rect.size.y:
		return rect.size.y * 0.5 + (asc - desc) * 0.5
	return clampf(base, asc, rect.size.y - desc)
