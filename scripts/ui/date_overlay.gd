class_name DateOverlay
extends Control


var screen = null

var body = null


var rows_local := false
var cache := {}

var tooltip: DateTooltip = null


static func attach(sheet, window, local_rows: bool) -> DateOverlay:
	var out := DateOverlay.new()
	out.screen = sheet
	out.body = window
	out.rows_local = local_rows
	sheet.add_child(out)
	return out

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	tooltip = DateTooltip.new()
	tooltip.name = "Tooltip"
	add_child(tooltip)


func showing() -> bool:
	return screen != null and (not bool(screen.touch) or bool(screen.holding))


func zone_at() -> Dictionary:
	if screen == null:
		return {}
	var p: Vector2 = screen.mouse
	var zone: Dictionary = screen.hints.at(p)
	if not zone.is_empty() or body == null or screen.rows_hints == null:
		return zone
	if not Rect2(body.position, body.size).has_point(p):
		return zone
	var origin: Vector2 = body.position if rows_local else Vector2.ZERO
	var offset := Vector2(0.0, body.scroll)
	if not rows_local:
		offset = Vector2(body.hscroll, body.scroll)
	return screen.rows_hints.at(p - origin + offset)


func _process(_delta: float) -> void:
	_settle()


func _settle() -> void:
	if tooltip == null:
		return
	if not showing():
		tooltip.visible = false
		return
	var zone := zone_at()
	if zone.is_empty():
		tooltip.visible = false
		return
	var vp: Vector2 = screen.design_vp()
	tooltip.show_zone(zone, vp)
	show_text(zone, vp)


func show_text(zone: Dictionary, vp: Vector2) -> void:
	var text := str(zone.get("text", ""))
	if text == "":
		return
	var label := tooltip.get_node_or_null("Label") as Label
	var panel := tooltip.get_node_or_null("Panel") as Panel
	if label == null or panel == null:
		return
	tooltip.visible = true
	var bold: Font = UiTheme.bold()
	var size := ChromeDensity.MIN_READ
	var width: float = bold.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x \
		+ DateHints.PAD * 2.0
	var rect: Rect2 = zone["rect"]
	var x: float = clampf(rect.position.x, 4.0, maxf(vp.x - width - 4.0, 4.0))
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
	panel.position = Vector2(x, y)
	panel.size = Vector2(width, DateHints.BUBBLE_H)
	panel.add_theme_stylebox_override("panel", box)
	var font: Font = label.get_theme_font("font")
	label.text = text
	label.position = Vector2(x + width * 0.5 - bold.get_string_size(text,
		HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * 0.5, y + 12.0 - font.get_ascent(size))
	label.size = Vector2(width, float(size) * 1.4)
