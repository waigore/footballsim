class_name CustomClubsScreen
extends Control

const EDGE := 24.0
const ROW_H := 44.0
const GAP := 12.0
const PAD := 12.0
const CARD_MAX_W := 720.0
const CARD_H := 150.0
const BAD_H := 104.0
const BANNER_H := 48.0
const CREST := Vector2(56.0, 64.0)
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
	var vp: Vector2 = viewport if viewport.x > 0.0 and viewport.y > 0.0 else get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	var narrow: bool = vp.x < 560.0
	var top_w: float = 116.0 if not narrow else 104.0
	_back.position = Vector2(EDGE, 12.0)
	_back.size = Vector2(top_w, ROW_H)
	_new.text = new_short if narrow else new_text
	_new.size = Vector2(new_w if not narrow else new_narrow_w, ROW_H)
	_new.position = Vector2(vp.x - EDGE - _new.size.x, 12.0)
	var title_x: float = EDGE + top_w + 8.0
	_title.position = Vector2(title_x, 12.0)
	_title.size = Vector2(maxf(_new.position.x - 8.0 - title_x, 1.0), ROW_H)
	var top := 12.0 + ROW_H + GAP
	if not _fit_title(22 if narrow else 30):
		_title.position = Vector2(EDGE, top - 4.0)
		_title.size = Vector2(maxf(vp.x - 2.0 * EDGE, 1.0), 32.0)
		_fit_title(22)
		top += 32.0 + GAP * 0.5
	var content_w := minf(CARD_MAX_W, vp.x - 2.0 * EDGE)
	_banner.visible = banner_text != ""
	if _banner.visible:
		_banner.position = Vector2((vp.x - content_w) * 0.5, top)
		_banner.size = Vector2(content_w, BANNER_H)
		_banner_text.position = Vector2(PAD, 0.0)
		_banner_text.size = Vector2(maxf(content_w - ROW_H - 2.0 * PAD, 1.0), BANNER_H)
		_banner_close.position = Vector2(content_w - PAD - ROW_H, (BANNER_H - ROW_H) * 0.5)
		_banner_close.size = Vector2(ROW_H, ROW_H)
		top += BANNER_H + GAP
	_body.position = Vector2(0.0, top)
	_body.size = Vector2(vp.x, maxf(vp.y - top, 1.0))
	_lay_body(minf(CARD_MAX_W, vp.x - 2.0 * EDGE))
	scroll = clampf(scroll, 0.0, max_scroll())
	_shift()


func _fit_title(px: int) -> bool:
	var font := _title.get_theme_font("font")
	var text := title_text
	while font != null and px > 16 and font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > _title.size.x:
		if text != title_short:
			text = title_short
		else:
			px -= 2
	_title.text = text
	_title.add_theme_font_size_override("font_size", px)
	return font == null or font.get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x <= _title.size.x


func _lay_body(wide: float) -> void:
	var x := (size.x - wide) * 0.5
	var y := 0.0
	var bottom := 0.0
	for child in _body.get_children():
		var node := child as Control
		node.set_meta("rest_y", y)
		node.position = Vector2(x, y)
		var step := GAP
		if node.name.begins_with("Card_"):
			node.size = Vector2(wide, CARD_H)
			_lay_card(node, wide)
			bottom = maxf(bottom, y + CARD_H)
			step = CARD_H + GAP
		elif node.name.begins_with("Bad_"):
			node.size = Vector2(wide, BAD_H)
			_lay_bad(node, wide)
			bottom = maxf(bottom, y + BAD_H)
			step = BAD_H + GAP
		elif node is DoorButton:
			node.size = Vector2(minf(wide, 300.0), ROW_H)
			node.position.x = (size.x - node.size.x) * 0.5
			bottom = maxf(bottom, y + ROW_H)
			step = ROW_H + GAP * 2.0
		else:
			node.size = Vector2(wide, 32.0)
			bottom = maxf(bottom, y + 32.0)
			step = 32.0 + GAP * 0.5
		y += step
	_content_h = bottom


func _lay_card(card: Control, wide: float) -> void:
	var crest := card.get_child(0) as Control
	crest.position = Vector2(PAD, PAD)
	crest.size = CREST
	var text_x := PAD + CREST.x + PAD
	var name_label := card.get_node("Name") as Control
	name_label.position = Vector2(text_x, PAD + 4.0)
	name_label.size = Vector2(wide - text_x - PAD, 26.0)
	var detail := card.get_node("Detail") as Control
	detail.position = Vector2(text_x, PAD + 34.0)
	detail.size = Vector2(wide - text_x - PAD, 20.0)
	var row_doors := _doors_in(card)
	var each := (wide - 2.0 * PAD - GAP * float(row_doors.size() - 1)) / float(row_doors.size())
	for i in range(row_doors.size()):
		var door := row_doors[i] as Control
		door.position = Vector2(PAD + float(i) * (each + GAP), CARD_H - PAD - ROW_H)
		door.size = Vector2(each, ROW_H)


func _lay_bad(row: Control, wide: float) -> void:
	var door := _doors_in(row)[0] as Control
	door.size = Vector2(104.0, ROW_H)
	door.position = Vector2(wide - PAD - door.size.x, (BAD_H - ROW_H) * 0.5)
	var text_w := maxf(door.position.x - 2.0 * PAD, 1.0)
	var file := row.get_node("File") as Control
	file.position = Vector2(PAD, PAD)
	file.size = Vector2(text_w, 22.0)
	var why := row.get_node("Why") as Control
	why.position = Vector2(PAD, PAD + 26.0)
	why.size = Vector2(text_w, BAD_H - 2.0 * PAD - 26.0)
	why.clip_contents = true


static func _doors_in(node: Node) -> Array:
	var out: Array = []
	for child in node.get_children():
		if child is DoorButton:
			out.append(child)
	return out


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
