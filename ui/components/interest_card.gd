class_name InterestCard
extends Control


var _scrim: ColorRect = null
var _panel: Panel = null
var _edge: ColorRect = null
var _eyebrow: Label = null
var _name: Label = null
var _state: Label = null
var _door_panel: Panel = null
var _door_label: Label = null
var _close_panel: Panel = null
var _close_label: Label = null


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UiTheme.theme()
	_scrim = _rect(Color(0, 0, 0, 0.30))
	_panel = Panel.new()
	_panel.name = "Panel"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_edge = _rect(Color(0, 0, 0, 0))
	_eyebrow = _label("Eyebrow", InterestMenu.EYEBROW_ROLE)
	_name = _label("Name", InterestMenu.NAME_ROLE)
	_state = _label("State", InterestMenu.STATE_ROLE)
	_door_panel = Panel.new()
	_door_panel.name = "Door"
	_door_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_door_panel)
	_door_label = _label("DoorLabel", InterestMenu.DOOR_ROLE)
	_close_panel = Panel.new()
	_close_panel.name = "Close"
	_close_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_close_panel)
	_close_label = _label("CloseLabel", InterestMenu.CLOSE_ROLE)
	visible = false


func show_menu(menu: InterestMenu, vp: Vector2) -> void:
	visible = menu.is_open()
	if not visible:
		return
	var r := menu.rect(vp)
	_scrim.position = Vector2.ZERO
	_scrim.size = vp
	var fill := _flat(Color(0.025, 0.038, 0.048, 0.985), 12, Color(0.96, 0.78, 0.30, 0.45), 1)
	_panel.position = r.position
	_panel.size = r.size
	_panel.add_theme_stylebox_override("panel", fill)
	_edge.position = Vector2(r.position.x + 1.0, r.position.y + 1.0)
	_edge.size = Vector2(4.0, r.size.y - 2.0)
	_edge.color = UiChrome.C_GOLD
	var close := menu.close_rect(vp)
	var text_w: float = maxf(close.position.x - 12.0 - (r.position.x + 18.0), 1.0)
	var bases: Array = InterestMenu.baselines()
	var cap_font: Font = UiTypography.font(InterestMenu.EYEBROW_ROLE)
	var cap_px: int = UiTypography.size(InterestMenu.EYEBROW_ROLE)
	var name_font: Font = UiTypography.font(InterestMenu.NAME_ROLE)
	var name_px: int = UiTypography.size(InterestMenu.NAME_ROLE)
	_place(_eyebrow, Vector2(r.position.x + 18.0,
		r.position.y + float(bases[0]) - ChromeRhythm.ascent(cap_font, cap_px)),
		menu.eyebrow(), UiChrome.C_GOLD)
	_eyebrow.size.x = text_w
	_eyebrow.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place(_name, Vector2(r.position.x + 18.0,
		r.position.y + float(bases[1]) - ChromeRhythm.ascent(name_font, name_px)),
		menu.name.to_upper(), UiChrome.C_GOLD if menu.followed else UiChrome.C_TEXT)
	_name.size.x = text_w
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_place(_state, Vector2(r.position.x + 18.0,
		r.position.y + float(bases[2]) - ChromeRhythm.ascent(cap_font, cap_px)),
		menu.state_line(), UiChrome.C_DIM)
	_state.size.x = maxf(r.size.x - 36.0, 1.0)
	_state.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var door := menu.door_rect(vp)
	var over := door.has_point(menu.mouse)
	var door_fill: Color = UiChrome.C_PANEL_LIGHT if menu.followed \
		else UiChrome.C_GOLD.darkened(0.12 if over else 0.0)
	_door_panel.position = door.position
	_door_panel.size = door.size
	_door_panel.add_theme_stylebox_override("panel", _flat(door_fill, 7, UiChrome.C_GOLD, 1))
	var door_ink: Color = UiChrome.C_GOLD if menu.followed else Color(0.06, 0.06, 0.05)
	var door_font: Font = UiTypography.font(InterestMenu.DOOR_ROLE)
	var door_px: int = UiTypography.size(InterestMenu.DOOR_ROLE)
	_text_center(_door_label, door.get_center().x,
		door.position.y + ChromeRhythm.row_baseline(door.size.y, door_font, door_px),
		menu.door_label(), door_ink)
	_close_panel.visible = true
	_close_panel.position = close.position
	_close_panel.size = close.size
	_close_panel.add_theme_stylebox_override("panel", _flat(UiChrome.C_PANEL_LIGHT, 6))
	var close_font: Font = UiTypography.font(InterestMenu.CLOSE_ROLE)
	var close_px: int = UiTypography.size(InterestMenu.CLOSE_ROLE)
	_text_center(_close_label, close.get_center().x,
		close.position.y + ChromeRhythm.row_baseline(close.size.y, close_font, close_px),
		"✕", UiChrome.C_TEXT if close.has_point(menu.mouse) else UiChrome.C_DIM)


func _place(label: Label, at: Vector2, text: String, ink: Color) -> void:
	label.text = text
	label.position = at
	var px: int = label.get_theme_font_size("font_size")
	label.size = Vector2(1000.0, float(px) * 1.4)
	label.add_theme_color_override("font_color", ink)


func _text_center(label: Label, cx: float, y: float, text: String, ink: Color) -> void:
	var font: Font = label.get_theme_font("font")
	var px: int = label.get_theme_font_size("font_size")
	var w: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x
	var ascent: float = font.get_ascent(px)
	label.text = text
	label.position = Vector2(cx - w * 0.5, y - ascent)
	label.size = Vector2(maxf(w, 0.0), float(px) * 1.4)
	label.add_theme_color_override("font_color", ink)


func _label(node_name: String, role: StringName) -> Label:
	var label := Label.new()
	label.name = node_name
	label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	label.clip_text = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UiTypography.apply(label, role)
	add_child(label)
	return label


func _rect(colour: Color) -> ColorRect:
	var node := ColorRect.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.color = colour
	add_child(node)
	return node


func _flat(colour: Color, radius: int, border: Color = Color(0, 0, 0, 0),
		bw: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	if bw > 0:
		box.border_color = border
		box.set_border_width_all(bw)
	return box
