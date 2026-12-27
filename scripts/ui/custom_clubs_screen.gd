class_name CustomClubsScreen
extends Control

const ACTIONS := ["edit", "dup", "del"]
const ACTION_TEXT := {"edit": "EDIT", "dup": "DUPLICATE", "del": "DELETE"}

var touch := false
var scroll := 0.0
var clubs: Array = []
var invalid: Array = []
var doors: Dictionary = {}
var actions: Array = ACTIONS
var title_text := "CUSTOM CLUBS"
var title_short := "CUSTOM CLUBS"
var banner_text := ""
var new_text := "+  NEW CLUB"
var new_short := "+  NEW CLUB"
var new_w := 150.0
var new_narrow_w := 132.0
var empty_lead := "No custom clubs yet."
var empty_cta := "+  CREATE YOUR FIRST CLUB"
var layout: CustomClubsScreenLayout = null

var _back: DoorButton = null
var _new: DoorButton = null
var _title: Label = null
var _body: Control = null
var _banner: Panel = null
var _banner_text: Label = null
var _banner_close: DoorButton = null
var _content_h := 0.0

var content_height: float:
	get:
		return ChromeRhythm.scroll_extent(_content_h, _body.size.y, ChromeRhythm.band_reserve(size))

var scroll_metrics: Dictionary:
	get:
		return {
			"name": str(name),
			"axes": {
				"v": {"raw": _content_h, "view": _body.size.y,
					"extent": content_height, "max": max_scroll(),
					"reserve": ChromeRhythm.band_reserve(size)},
			},
		}
var _hover := ""
var _closed := true


func _init() -> void:
	name = "CustomClubs"
	layout = CustomClubsScreenLayout.new(self)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_back = _door("‹  BACK", self, "Back")
	_new = _door(new_text, self, "New")
	_title = _label(self, "Title", &"Band", 30, title_text)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_body = Control.new()
	_body.name = "Body"
	_body.clip_contents = true
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_body)
	_banner = Panel.new()
	_banner.name = "Banner"
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var saved_box := StyleBoxFlat.new()
	saved_box.bg_color = Color(0.08, 0.18, 0.10, 0.96)
	saved_box.border_color = UiTheme.color(&"live")
	saved_box.set_corner_radius_all(8)
	saved_box.set_border_width_all(1)
	_banner.add_theme_stylebox_override("panel", saved_box)
	add_child(_banner)
	_banner_text = _label(_banner, "Text", &"Body", 14, "")
	_banner_text.add_theme_color_override("font_color", UiTheme.color(&"live"))
	_banner_close = _door("×", _banner, "Close")
	_banner.visible = false
	visible = false


func _door(text: String, parent: Node = null, node_name: String = "Door") -> DoorButton:
	var door := DoorButton.new()
	door.name = node_name
	door.setup(text)
	door.add_theme_font_size_override("font_size", 13)
	(parent if parent != null else self).add_child(door)
	return door


func _label(parent: Node, node_name: String, role: StringName, px: int, text: String) -> Label:
	var label := Label.new()
	label.name = node_name
	label.theme_type_variation = role
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", px)
	parent.add_child(label)
	return label


func open(rows: Array, bad: Array, is_touch: bool, viewport: Vector2, saved: String = "") -> void:
	clubs = rows
	invalid = bad
	touch = is_touch
	banner_text = saved
	_banner_text.text = saved
	_closed = false
	visible = true
	_rebuild()
	settle(viewport)


func close() -> void:
	_closed = true
	visible = false


func is_open() -> bool:
	return not _closed


func _rebuild() -> void:
	for child in _body.get_children():
		_body.remove_child(child)
		child.queue_free()
	doors.clear()
	for row in clubs:
		_card(row as Dictionary)
	if clubs.is_empty():
		var lead := _label(_body, "EmptyLead", &"Body", 15, empty_lead)
		lead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		doors["new"] = _door(empty_cta, _body, "Create")
	if not invalid.is_empty():
		var head := _label(_body, "BadHead", &"Caption", 13, "!  UNREADABLE FILES")
		head.add_theme_color_override("font_color", UiTheme.color(&"danger"))
	for bad in invalid:
		_bad_row(bad as Dictionary)


func _card(row: Dictionary) -> void:
	var panel := _panel("Card_" + str(row.get("id", "")))
	var crest := CustomClubCrest.new()
	crest.name = "Crest"
	crest.show_club(row.get("club", {}))
	panel.add_child(crest)
	_card_text(panel, row)


func _card_text(panel: Panel, row: Dictionary) -> void:
	var id := str(row.get("id", ""))
	_label(panel, "Name", &"Band", 18, str(row.get("name", "")))
	_label(panel, "Detail", &"Dim", 12, str(row.get("detail", "")))
	for action in actions:
		var door := _door(str(ACTION_TEXT[action]), panel, str(action).capitalize())
		if action == "del":
			door.setup(str(ACTION_TEXT[action]), DoorButton.DANGER)
		doors["%s:%s" % [action, id]] = door


func _panel(node_name: String) -> Panel:
	var panel := Panel.new()
	panel.name = node_name.validate_node_name()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := UiTheme.box(&"Panel", &"panel")
	if box != null:
		panel.add_theme_stylebox_override("panel", box)
	_body.add_child(panel)
	return panel


func _bad_row(bad: Dictionary) -> void:
	var file := str(bad.get("file", ""))
	var panel := _panel("Bad_" + file.get_basename())
	_label(panel, "File", &"Band", 14, file)
	var why := _label(panel, "Why", &"Dim", 11, str(bad.get("error", "")))
	why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	why.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	var door := _door("DELETE", panel, "Delete")
	door.setup("DELETE", DoorButton.DANGER)
	doors["bad:" + file] = door


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	layout.settle(viewport)


func max_scroll() -> float:
	return maxf(content_height - _body.size.y, 0.0)


func scroll_by(dy: float) -> void:
	scroll = clampf(scroll + dy, 0.0, max_scroll())
	_shift()


func _shift() -> void:
	for child in _body.get_children():
		var node := child as Control
		node.position.y = float(node.get_meta("rest_y", 0.0)) - scroll


func body_rect() -> Rect2:
	return _body.get_global_rect()


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	if _back.get_global_rect().has_point(p):
		return "back"
	if _new.get_global_rect().has_point(p):
		return "new"
	if _banner.visible and _banner_close.get_global_rect().has_point(p):
		return "banner:dismiss"
	if not body_rect().has_point(p):
		return ""
	for id in doors.keys():
		if (doors[id] as Control).get_global_rect().has_point(p):
			return str(id)
	return ""


func rect_for(id: String) -> Rect2:
	if id == "back":
		return _back.get_global_rect()
	if id == "new" and not doors.has("new"):
		return _new.get_global_rect()
	if id == "banner:dismiss" and _banner.visible:
		return _banner_close.get_global_rect()
	if doors.has(id):
		return (doors[id] as Control).get_global_rect()
	return Rect2()


func all_doors() -> Array:
	var out: Array = [{"id": "back", "node": _back}, {"id": "new", "node": _new}]
	if _banner.visible:
		out.append({"id": "banner:dismiss", "node": _banner_close})
	for id in doors.keys():
		var node := doors[id] as Control
		if body_rect().encloses(node.get_global_rect()):
			out.append({"id": str(id), "node": node})
	return out


func set_mouse(p: Vector2) -> void:
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	_back.set_hover(next == "back")
	_new.set_hover(next == "new")
	_banner_close.set_hover(next == "banner:dismiss")
	for id in doors.keys():
		(doors[id] as DoorButton).set_hover(str(id) == next)
