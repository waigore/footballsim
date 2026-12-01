class_name SheetRow
extends Panel

const RISE := 5.0

var _lead: Label = null
var _tail: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_lead = _label("Lead", HORIZONTAL_ALIGNMENT_LEFT)
	_tail = _label("Tail", HORIZONTAL_ALIGNMENT_RIGHT)


func panel_pair(rect: Rect2, lead: String, tail: String, lead_ink: StringName,
		tail_ink: StringName, fill: StringName, border: StringName, radius: int = 6,
		lead_px: int = 11, tail_px: int = 9, lead_bold: bool = true) -> void:
	_place(rect)
	WikiText.style_panel(self, UiTheme.color(fill), radius, UiTheme.color(border), 1)
	_pair(rect, lead, tail, lead_ink, tail_ink, lead_px, tail_px, lead_bold)


func plain_pair(rect: Rect2, lead: String, tail: String, lead_ink: StringName,
		tail_ink: StringName, lead_px: int = 10, tail_px: int = 10,
		lead_bold: bool = true) -> void:
	_place(rect)
	WikiText.style_panel(self, Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0)
	_pair(rect, lead, tail, lead_ink, tail_ink, lead_px, tail_px, lead_bold)


func single(rect: Rect2, text: String, px: int, bold: bool, ink: StringName,
		drop: float, inset: float = 0.0, room: float = -1.0) -> void:
	_place(rect)
	WikiText.style_panel(self, Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0)
	_lead.add_theme_font_override("font", UiTheme.bold() if bold else UiTheme.medium())
	_lead.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	_lead.add_theme_color_override("font_color", UiTheme.color(ink))
	_lead.text = text
	_lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lead.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tail.visible = false
	WikiText.fill(_lead, text, Vector2(inset, drop),
		room if room >= 0.0 else maxf(rect.size.x - inset, 0.0))


func pill(rect: Rect2, text: String, px: int, primary: bool, enabled: bool = true) -> void:
	_place(rect)
	var fill: StringName = &"panel"
	var border: StringName = &"border"
	if enabled:
		fill = &"gold" if primary else &"panel_light"
		border = &"gold" if primary else &"border"
	WikiText.style_panel(self, UiTheme.color(fill), 7, UiTheme.color(border), 1)
	_lead.add_theme_font_override("font", UiTheme.bold())
	_lead.add_theme_font_size_override("font_size", ChromeDensity.read_size(px))
	if not enabled:
		_lead.add_theme_color_override("font_color", Color(UiTheme.color(&"dim"), 0.55))
	elif primary:
		_lead.add_theme_color_override("font_color", UiTheme.color(&"ink"))
	else:
		_lead.add_theme_color_override("font_color", UiTheme.color(&"text"))
	_lead.text = text
	_lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lead.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_lead.position = Vector2.ZERO
	_lead.size = rect.size
	_tail.visible = false


func _pair(rect: Rect2, lead: String, tail: String, lead_ink: StringName,
		tail_ink: StringName, lead_px: int, tail_px: int, lead_bold: bool) -> void:
	_lead.add_theme_font_override("font", UiTheme.bold() if lead_bold else UiTheme.medium())
	_lead.add_theme_font_size_override("font_size", ChromeDensity.read_size(lead_px))
	_lead.add_theme_color_override("font_color", UiTheme.color(lead_ink))
	_lead.text = lead
	_lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	_lead.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_tail.add_theme_font_override("font", UiTheme.bold())
	_tail.add_theme_font_size_override("font_size", ChromeDensity.read_size(tail_px))
	_tail.add_theme_color_override("font_color", UiTheme.color(tail_ink))
	_tail.text = tail
	_tail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_tail.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var base := rect.size.y * 0.5 + RISE
	WikiText.place(_lead, Vector2(12.0, base), maxf(rect.size.x - 24.0, 0.0))
	_tail.visible = tail != ""
	if _tail.visible:
		var w: float = InterestNames.width(UiTheme.bold(), tail, tail_px)
		WikiText.place(_tail, Vector2(maxf(rect.size.x - 12.0 - w, 0.0), base), w + 4.0)


func _place(rect: Rect2) -> void:
	position = rect.position
	size = rect.size
	visible = true


func _label(node_name: String, align: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.horizontal_alignment = align
	label.add_theme_font_override("font", UiTheme.bold())
	label.add_theme_font_size_override("font_size", ChromeDensity.read_size(12))
	label.add_theme_color_override("font_color", UiTheme.color(&"text"))
	add_child(label)
	return label
