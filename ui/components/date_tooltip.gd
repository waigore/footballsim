class_name DateTooltip
extends Control


const ROLE := &"caption"
const MAX_W := 360.0
const EDGE := 8.0
const BUBBLE_PAD := 5.0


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
	UiTypography.apply(_label, ROLE)
	_label.add_theme_color_override("font_color", UiChrome.C_GOLD)
	add_child(_label)
	visible = false


func show_zone(zone: Dictionary, vp: Vector2) -> void:
	var text: String = FixtureCalendar.weekday_label(str(zone["date"]))
	if text == "":
		visible = false
		return
	visible = true
	UiTypography.apply(_label, ROLE)
	var font: Font = UiTypography.font(ROLE)
	var size: int = UiTypography.size(ROLE)
	var box_h: float = ChromeRhythm.box_h(font, ROLE)
	var bubble_h: float = maxf(DateHints.BUBBLE_H, box_h + BUBBLE_PAD)
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x \
		+ DateHints.PAD * 2.0
	var rect: Rect2 = zone["rect"]
	var x: float = clampf(rect.position.x, 4.0, maxf(vp.x - w - 4.0, 4.0))
	var floor_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var y: float = rect.end.y + 2.0
	if y + bubble_h > floor_y - 2.0:
		y = rect.position.y - bubble_h - 3.0
	y = clampf(y, 2.0, maxf(floor_y - bubble_h - 2.0, 2.0))
	_panel.position = Vector2(x, y)
	_panel.size = Vector2(w, bubble_h)
	_panel.add_theme_stylebox_override("panel", _bubble())
	var top: float = maxf((bubble_h - box_h) * 0.5, 0.0)
	var text_w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	_label.text = text
	_label.position = Vector2(x + w * 0.5 - text_w * 0.5, y + top)
	_label.size = Vector2(maxf(w, 1.0), maxf(bubble_h - top - 2.0, 1.0))


func show_text(text: String, anchor: Rect2, vp: Vector2, floor_y: float = -1.0) -> void:
	if _panel == null or _label == null or text == "":
		return
	UiTypography.apply(_label, ROLE)
	var font: Font = UiTypography.font(ROLE)
	var size: int = UiTypography.size(ROLE)
	var box_h: float = ChromeRhythm.box_h(font, ROLE)
	var bubble_h: float = maxf(DateHints.BUBBLE_H, box_h + BUBBLE_PAD)
	var max_w := minf(MAX_W, maxf(vp.x - EDGE * 2.0, 1.0))
	var inner := maxf(max_w - DateHints.PAD * 2.0, 1.0)
	var natural: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var w: float = minf(natural + DateHints.PAD * 2.0, max_w)
	var lines := wrap_lines(text, font, inner, size)
	var line_h: float = box_h
	var h: float = bubble_h + float(maxi(lines.size(), 1) - 1) * line_h
	if floor_y < 0.0:
		floor_y = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp))
	var x: float = clampf(anchor.position.x, EDGE, maxf(vp.x - w - EDGE, EDGE))
	var y: float = anchor.end.y + 2.0
	if y + h > floor_y - 2.0:
		y = anchor.position.y - h - 3.0
	y = clampf(y, 2.0, maxf(floor_y - h - 2.0, 2.0))
	_panel.position = Vector2(x, y)
	_panel.size = Vector2(w, h)
	_panel.add_theme_stylebox_override("panel", _bubble())
	var top: float = maxf((bubble_h - box_h) * 0.5, 0.0)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.text = text
	_label.position = Vector2(x + DateHints.PAD, y + top)
	_label.size = Vector2(maxf(w - DateHints.PAD * 2.0, 1.0), maxf(h - top - 2.0, 1.0))
	visible = true


static func wrap_lines(text: String, font: Font, width: float, size: int) -> Array:
	var out: Array = []
	if font == null or width <= 0.0:
		return [text] if text != "" else []
	var line := ""
	for word in text.split(" ", false):
		var trial := word if line == "" else line + " " + word
		if font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
			line = trial
			continue
		if line != "":
			out.append(line)
		line = word
	if line != "":
		out.append(line)
	return out


static func _bubble() -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = UiChrome.C_PANEL_LIGHT
	box.set_corner_radius_all(4)
	box.border_color = UiChrome.C_GOLD
	box.set_border_width_all(1)
	return box
