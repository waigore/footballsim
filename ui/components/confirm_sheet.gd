class_name ConfirmSheet
extends Control

signal confirmed
signal cancelled

const WIDE := 480.0
const EDGE := 24.0
const PAD_TOP := 18.0
const PAD_BOTTOM := 14.0
const ACCENT_H := 3.0
const GAP := 12.0
const DOOR_H := 44.0
const TITLE_SIZE := 26
const BODY_SIZE := 11
const TITLE_ROLE := &"Band"
const BODY_ROLE := &"Dim"

var title := ""
var body := ""
var touch := false

var _scrim: ColorRect = null
var _center: CenterContainer = null
var _panel: PanelContainer = null
var _title_label: Label = null
var _body_label: Label = null
var _ok: DoorButton = null
var _no: DoorButton = null
var _hover := ""
var _focus := "confirm"


func _init() -> void:
	name = "Confirm"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_build()
	visible = false


func _build() -> void:
	_scrim = ColorRect.new()
	_scrim.name = "Scrim"
	_scrim.color = UiTheme.color(&"scrim")
	_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_scrim)
	_scrim.set_anchors_preset(Control.PRESET_TOP_LEFT)

	_center = CenterContainer.new()
	_center.name = "Center"
	_center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_center)
	_center.set_anchors_preset(Control.PRESET_TOP_LEFT)

	_panel = PanelContainer.new()
	_panel.name = "Sheet"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_center.add_child(_panel)
	var sheet_box := UiTheme.box(&"Panel", &"sheet")
	if sheet_box != null:
		sheet_box.content_margin_left = 0.0
		sheet_box.content_margin_top = 0.0
		sheet_box.content_margin_right = 0.0
		sheet_box.content_margin_bottom = 0.0
		_panel.add_theme_stylebox_override("panel", sheet_box)

	var stack := VBoxContainer.new()
	stack.name = "Stack"
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 0)
	_panel.add_child(stack)

	var accent := ColorRect.new()
	accent.name = "Accent"
	accent.color = UiTheme.color(&"gold")
	accent.custom_minimum_size = Vector2(0.0, ACCENT_H)
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_child(accent)

	var pad := MarginContainer.new()
	pad.name = "Pad"
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pad.add_theme_constant_override("margin_left", int(EDGE))
	pad.add_theme_constant_override("margin_right", int(EDGE))
	pad.add_theme_constant_override("margin_top", int(PAD_TOP))
	pad.add_theme_constant_override("margin_bottom", int(PAD_BOTTOM))
	stack.add_child(pad)

	var rows := VBoxContainer.new()
	rows.name = "Rows"
	rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rows.add_theme_constant_override("separation", int(GAP))
	pad.add_child(rows)

	_title_label = _label("Title", TITLE_ROLE, TITLE_SIZE)
	rows.add_child(_title_label)
	_body_label = _label("Body", BODY_ROLE, BODY_SIZE)
	rows.add_child(_body_label)

	var doors := HBoxContainer.new()
	doors.name = "Doors"
	doors.mouse_filter = Control.MOUSE_FILTER_IGNORE
	doors.add_theme_constant_override("separation", int(GAP))
	rows.add_child(doors)

	_ok = _door()
	_no = _door()
	doors.add_child(_ok)
	doors.add_child(_no)


func _label(node_name: String, role: StringName, px: int) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", px)
	return label


func _door() -> DoorButton:
	var door := DoorButton.new()
	door.custom_minimum_size = Vector2(0.0, DOOR_H)
	return door


func open(next_title: String, next_body: String, ok_text: String, no_text: String,
		viewport: Vector2, is_touch: bool = false) -> void:
	title = next_title
	body = next_body
	touch = is_touch
	_title_label.text = title
	_body_label.text = body
	_ok.setup(ok_text, DoorButton.DANGER)
	_no.setup(no_text, DoorButton.PLAIN)
	_hover = ""
	_focus = "confirm"
	_ok.set_hover(false)
	_no.set_hover(false)
	_sync_focus()
	visible = true
	settle(viewport)


func close() -> void:
	visible = false
	_hover = ""
	_ok.set_hover(false)
	_no.set_hover(false)
	_ok.set_focused(false)
	_no.set_focused(false)


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp := viewport
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = size
	if vp.x <= 0.0 or vp.y <= 0.0:
		vp = get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	_scrim.position = Vector2.ZERO
	_scrim.size = vp
	_center.position = Vector2.ZERO
	_center.size = vp
	var wide: float = minf(WIDE, maxf(vp.x - 2.0 * EDGE, 1.0))
	var inner: float = maxf(wide - 2.0 * EDGE, 1.0)
	var title_h: float = _text_height(title, TITLE_ROLE, TITLE_SIZE, inner)
	var body_h: float = _text_height(body, BODY_ROLE, BODY_SIZE, inner)
	_title_label.custom_minimum_size = Vector2(inner, title_h)
	_body_label.custom_minimum_size = Vector2(inner, body_h)
	_title_label.size.x = inner
	_body_label.size.x = inner
	var height: float = ACCENT_H + PAD_TOP + PAD_BOTTOM + title_h + body_h + DOOR_H \
		+ 2.0 * GAP
	_panel.custom_minimum_size = Vector2(wide, height)
	_title_label.update_minimum_size()
	_body_label.update_minimum_size()
	_panel.update_minimum_size()
	_center.update_minimum_size()
	_ok.custom_minimum_size = Vector2(0.0, DOOR_H)
	_no.custom_minimum_size = Vector2(0.0, DOOR_H)
	_sort(self)


static func _text_height(text: String, role: StringName, px: int, width: float) -> float:
	var font := UiTheme.font(role)
	if text == "" or font == null:
		return float(px) * 1.25
	var measured := font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_CENTER,
		maxf(width, 1.0), px)
	return maxf(ceilf(measured.y), float(px) * 1.25)


func _sort(node: Node) -> void:
	if node is Container:
		(node as Container).notification(Container.NOTIFICATION_SORT_CHILDREN)
	for child in node.get_children():
		_sort(child)


func set_mouse(p: Vector2) -> void:
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	_ok.set_hover(_hover == "confirm")
	_no.set_hover(_hover == "cancel")


func rect_for(id: String) -> Rect2:
	if not visible:
		return Rect2()
	var door: DoorButton = _ok if id == "confirm" else _no
	return door.get_global_rect()


func button_at(p: Vector2) -> String:
	if not visible:
		return ""
	if rect_for("confirm").has_point(p):
		return "confirm"
	if rect_for("cancel").has_point(p):
		return "cancel"
	return ""


func press(id: String) -> void:
	if id == "confirm":
		confirmed.emit()
	elif id == "cancel":
		cancelled.emit()


func focused() -> String:
	return _focus


func set_focus(id: String) -> void:
	if id != "confirm" and id != "cancel":
		return
	if _focus == id:
		return
	_focus = id
	_sync_focus()


func toggle_focus() -> void:
	set_focus("cancel" if _focus == "confirm" else "confirm")


func _sync_focus() -> void:
	_ok.set_focused(_focus == "confirm")
	_no.set_focused(_focus == "cancel")
