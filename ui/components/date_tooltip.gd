class_name DateTooltip
extends Control


var _panel: Panel = null
var _label: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_label = Label.new()
	_label.name = "Label"
	_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", UiTheme.bold())
	_label.add_theme_font_size_override("font_size", ChromeDensity.MIN_READ)
	_label.add_theme_color_override("font_color", UiChrome.C_GOLD)
	add_child(_label)
	visible = false


func show_zone(zone: Dictionary, vp: Vector2) -> void:
	var text: String = FixtureCalendar.weekday_label(str(zone["date"]))
	if text == "":
		visible = false
		return
	visible = true
	var bold: Font = UiTheme.bold()
	var size := ChromeDensity.MIN_READ
	var w: float = bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x \
		+ DateHints.PAD * 2.0
	var rect: Rect2 = zone["rect"]
	var x: float = clampf(rect.position.x, 4.0, maxf(vp.x - w - 4.0, 4.0))
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = rect.end.y + 2.0
	if y + DateHints.BUBBLE_H > floor_y - 2.0:
		y = rect.position.y - DateHints.BUBBLE_H - 3.0
	y = clampf(y, 2.0, maxf(floor_y - DateHints.BUBBLE_H - 2.0, 2.0))
	var box := StyleBoxFlat.new()
	box.bg_color = UiChrome.C_PANEL_LIGHT
	box.set_corner_radius_all(4)
	box.border_color = UiChrome.C_GOLD
	box.set_border_width_all(1)
	_panel.position = Vector2(x, y)
	_panel.size = Vector2(w, DateHints.BUBBLE_H)
	_panel.add_theme_stylebox_override("panel", box)
	var font: Font = _label.get_theme_font("font")
	var ascent: float = font.get_ascent(size)
	_label.text = text
	_label.position = Vector2(x + w * 0.5 - bold.get_string_size(text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, y + 12.0 - ascent)
	_label.size = Vector2(w, float(size) * 1.4)
