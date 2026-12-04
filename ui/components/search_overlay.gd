class_name SearchOverlay
extends Control


const VISIBLE_CAP := EntitySearch.CAP

const TYPE_TAGS := {
	EntitySearch.CLUB: "CL", EntitySearch.PLAYER: "PL", EntitySearch.MANAGER: "MG",
	EntitySearch.LEAGUE: "LG", EntitySearch.CUP: "CU",
}

var state: EntitySearchState = null
var touch := false
var vp := Vector2(1600, 900)
var fold := -1.0
var accent := Color(0.96, 0.78, 0.30)
var followed: Dictionary = {}
var mouse := Vector2(-1000, -1000)
var field := Rect2()
var show_search := true

var _panel: Panel = null
var _edge: ColorRect = null
var _glass: Panel = null
var _glass_stem: Panel = null
var _hint: Label = null
var _text: Label = null
var _caret: ColorRect = null
var _clear: Panel = null
var _clear_label: Label = null
var _collapse: Panel = null
var _collapse_bars: Array = []
var _skin: Panel = null
var _rule: ColorRect = null
var _note: Label = null
var _door: Panel = null
var _door_ring: Panel = null
var _door_stem: Panel = null
var _chips: Array = []
var _rows: Array = []


func _init() -> void:
	name = "SearchOverlay"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	_build()


func _build() -> void:
	_panel = Panel.new()
	_panel.name = "Field"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel)
	_edge = WikiText.block(self, "Edge", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 16.0))
	_glass = Panel.new()
	_glass.name = "Glass"
	_glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glass)
	_glass_stem = Panel.new()
	_glass_stem.name = "GlassStem"
	_glass_stem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_glass_stem)
	_hint = WikiText.label(self, "Hint", 11, false, UiTheme.color(&"dim"))
	_text = WikiText.label(self, "Query", 12, false, UiTheme.color(&"text"))
	_caret = WikiText.block(self, "Caret", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(1.5, 17.0))
	_clear = Panel.new()
	_clear.name = "Clear"
	_clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_clear)
	_clear_label = WikiText.label(_clear, "Glyph", 11, true, UiTheme.color(&"dim"))
	_clear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_clear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_collapse = Panel.new()
	_collapse.name = "Collapse"
	_collapse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_collapse)
	for i in range(3):
		_collapse_bars.append(WikiText.block(self, "CollapseBar%d" % i,
			UiTheme.color(&"soft"), Vector2.ZERO, Vector2(16.0, 2.0)))
	_skin = Panel.new()
	_skin.name = "Skin"
	_skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_skin)
	_rule = WikiText.block(_skin, "Rule", Color(1, 1, 1, 0.08), Vector2.ZERO, Vector2(1.0, 1.0))
	_note = WikiText.label(_skin, "Note", 11, false, UiTheme.color(&"dim"))
	_note.visible = false
	_door = Panel.new()
	_door.name = "Door"
	_door.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_door)
	_door_ring = Panel.new()
	_door_ring.name = "DoorRing"
	_door_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door.add_child(_door_ring)
	_door_stem = Panel.new()
	_door_stem.name = "DoorStem"
	_door_stem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_door.add_child(_door_stem)


static func fill_style(colour: Color, radius: int) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = colour
	box.set_corner_radius_all(radius)
	return box


static func plate(fill: Color, radius: int, edge: Color = Color(0, 0, 0, 0),
		weight: int = 0) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = fill
	box.set_corner_radius_all(radius)
	if weight > 0:
		box.border_color = edge
		box.set_border_width_all(weight)
	return box


static func ring(colour: Color, weight: int, radius: int = 7) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0, 0, 0, 0)
	box.set_corner_radius_all(radius)
	box.border_color = colour
	box.set_border_width_all(weight)
	return box


static func row_h(touch_rows: bool) -> float:
	return SearchBand.row_h(touch_rows)


static func list_height(count: int, touch_rows: bool) -> float:
	var shown: int = mini(maxi(count, 1), VISIBLE_CAP)
	return SearchBand.PAD * 2.0 + SearchBand.chips_h(touch_rows) \
		+ float(shown) * row_h(touch_rows) + float(maxi(shown - 1, 0)) * SearchBand.GAP


func settle(state_in: EntitySearchState, viewport: Vector2, touch_in: bool,
		field_rect: Rect2, fold_y: float, door: Rect2 = Rect2()) -> void:
	state = state_in
	vp = viewport
	touch = touch_in
	field = field_rect
	fold = fold_y
	visible = state != null and show_search
	if not visible:
		_hide_all()
		return
	_settle_door(door)
	if field == Rect2():
		_hide_field()
		return
	_settle_field()
	_settle_list()


static func type_ink(kind: String) -> Color:
	if kind == EntitySearch.CLUB:
		return UiTheme.color(&"gold")
	if kind == EntitySearch.PLAYER:
		return Color(0.82, 0.88, 0.92)
	if kind == EntitySearch.MANAGER:
		return UiTheme.color(&"live")
	if kind == EntitySearch.LEAGUE:
		return Color(0.55, 0.72, 0.92)
	return Color(0.93, 0.68, 0.34)


func _hide_all() -> void:
	for node in [_panel, _edge, _glass, _glass_stem, _hint, _text, _caret, _clear,
			_collapse, _skin, _rule, _note, _door]:
		(node as CanvasItem).visible = false
	for bar in _collapse_bars:
		(bar as CanvasItem).visible = false
	for chip in _chips:
		(chip as Chip).hide_all()
	for row in _rows:
		(row as Row).hide_all()


func _hide_field() -> void:
	for node in [_panel, _edge, _glass, _glass_stem, _hint, _text, _caret, _clear, _collapse]:
		(node as CanvasItem).visible = false
	for bar in _collapse_bars:
		(bar as CanvasItem).visible = false
	for chip in _chips:
		(chip as Chip).hide_all()
	for row in _rows:
		(row as Row).hide_all()
	_skin.visible = false
	_rule.visible = false
	_note.visible = false


func _settle_door(door: Rect2) -> void:
	_door.visible = door != Rect2()
	if not _door.visible:
		return
	_door.position = door.position
	_door.size = door.size
	_door.add_theme_stylebox_override("panel", plate(Color(0.045, 0.070, 0.085, 0.92), 8,
		Color(UiTheme.color(&"dim"), 0.55), 1))
	var cx: float = door.size.x * 0.5
	var cy: float = door.size.y * 0.5
	var ink: Color = UiTheme.color(&"soft")
	_door_ring.position = Vector2(cx - 7.0, cy - 8.0)
	_door_ring.size = Vector2(12.0, 12.0)
	_door_ring.add_theme_stylebox_override("panel", ring(ink, 2, 6))
	_door_stem.position = Vector2(cx + 3.0, cy + 3.0)
	_door_stem.size = Vector2(6.0, 2.0)
	_door_stem.add_theme_stylebox_override("panel", fill_style(ink, 1))


func _settle_field() -> void:
	var live: bool = state.open
	var active: bool = live or state.expanded
	var mid: float = field.position.y + field.size.y * 0.5
	_panel.visible = true
	_panel.position = field.position
	_panel.size = field.size
	var fill: Color = Color(0.048, 0.072, 0.088, 0.98) if active \
		else Color(0.035, 0.055, 0.070, 0.86)
	_panel.add_theme_stylebox_override("panel", plate(fill, 8,
		Color(accent, 0.85) if active else Color(1, 1, 1, 0.10), 1))
	_edge.visible = active
	_edge.color = accent
	_edge.position = Vector2(field.position.x + 1.5, mid - 8.0)
	_edge.size = Vector2(2.0, 16.0)
	var ink: Color = UiTheme.color(&"soft") if active else UiTheme.color(&"dim")
	_glass.visible = true
	_glass.position = Vector2(field.position.x + 12.0, mid - 5.5)
	_glass.size = Vector2(11.0, 11.0)
	_glass.add_theme_stylebox_override("panel", ring(ink, 2))
	_glass_stem.visible = true
	_glass_stem.position = Vector2(field.position.x + 21.0, mid + 3.5)
	_glass_stem.size = Vector2(5.0, 2.0)
	_glass_stem.add_theme_stylebox_override("panel", fill_style(ink, 1))
	var text_x: float = field.position.x + 32.0
	var trail: float = field.end.x - 12.0
	if touch:
		trail = SearchBand.collapse_door(field).position.x - 6.0
	var clear_w: float = 24.0 if state.query != "" and not touch else 0.0
	var room: float = maxf(trail - text_x - clear_w, 20.0)
	_hint.visible = state.query == ""
	_hint.position = Vector2(text_x, mid - 8.0)
	_hint.size = Vector2(room, 16.0)
	_hint.text = "Search the world" if touch else "Search the world   /   ⌘K"
	_text.visible = state.query != ""
	_text.position = Vector2(text_x, mid - 9.0)
	_text.size = Vector2(room, 18.0)
	_text.text = state.query
	_caret.visible = state.query != "" and state.expanded
	if _caret.visible:
		var px: float = WikiText.width(UiTheme.medium(), state.query, 12)
		_caret.color = accent
		_caret.position = Vector2(text_x + minf(px, room) + 1.0, mid - 8.0)
		_caret.size = Vector2(1.5, 17.0)
	_clear.visible = clear_w > 0.0
	if _clear.visible:
		_clear.position = Vector2(trail - clear_w, mid - 9.0)
		_clear.size = Vector2(18.0, 18.0)
		_clear.add_theme_stylebox_override("panel", plate(Color(1, 1, 1, 0.08), 9))
		_clear_label.text = "×"
		_clear_label.position = Vector2.ZERO
		_clear_label.size = Vector2(18.0, 18.0)
	_collapse.visible = touch
	if touch:
		var door: Rect2 = SearchBand.collapse_door(field)
		_collapse.position = door.position
		_collapse.size = door.size
		_collapse.add_theme_stylebox_override("panel", plate(Color(1, 1, 1, 0.05), 6))
		for i in range(_collapse_bars.size()):
			var bar := _collapse_bars[i] as CanvasItem
			bar.visible = true
			bar.position = Vector2(door.position.x + 14.0,
				door.position.y + door.size.y * 0.5 - 6.0 + float(i) * 5.0)
			bar.size = Vector2(16.0, 2.0)


func _settle_list() -> void:
	for chip in _chips:
		(chip as Chip).hide_all()
	for row in _rows:
		(row as Row).hide_all()
	_rule.visible = false
	_note.visible = false
	_skin.visible = state.open
	if not state.open:
		return
	var rows: Array = state.rows
	var empty: bool = state.query != "" and rows.is_empty()
	var count: int = maxi(rows.size(), 1)
	var list: Rect2 = SearchBand.list_rect(field, vp, count, touch, fold)
	if empty:
		list.size.y = SearchBand.note_height(touch)
	_skin.position = list.position
	_skin.size = list.size
	_skin.add_theme_stylebox_override("panel", plate(Color(0.020, 0.032, 0.040, 0.995), 10,
		Color(accent, 0.24), 1))
	_rule.visible = true
	_rule.position = Vector2(list.position.x + 12.0, list.position.y + 4.0)
	_rule.size = Vector2(maxf(list.size.x - 24.0, 8.0), 1.0)
	var kinds: Array = [EntitySearch.ALL] + EntitySearch.TYPES
	var rects: Array = SearchBand.chip_rects(list, kinds, touch)
	for i in range(kinds.size()):
		var kind := str(kinds[i])
		var rect: Rect2 = rects[i]
		var chip := _chip(i)
		var label: String = "ALL" if kind == EntitySearch.ALL \
			else str(EntitySearch.TYPE_LABELS[kind])
		chip.kind = kind
		chip.show(rect, label, state.type_filter == kind, rect.has_point(mouse) and not touch)
	if empty:
		_note.visible = true
		_note.position = SearchBand.note_rect(list, touch).position
		_note.size = SearchBand.note_rect(list, touch).size
		_note.text = "No matches for \u201c%s\u201d" % state.query.strip_edges()
		return
	var row_rects: Array = SearchBand.row_rects(list, rows.size(), touch)
	for i in range(rows.size()):
		var hit: Dictionary = rows[i]
		var rect: Rect2 = row_rects[i]
		var club: bool = str(hit.get("type", "")) == EntitySearch.CLUB
		var row := _row(i)
		row.show(hit, rect, i == state.highlight, rect.has_point(mouse) and not touch,
			club and followed.has(str(hit.get("id", ""))), accent)


func _chip(index: int) -> Chip:
	while _chips.size() <= index:
		var chip := Chip.new()
		chip.panel = Panel.new()
		chip.panel.name = "Chip%d" % _chips.size()
		chip.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(chip.panel)
		chip.label = WikiText.label(chip.panel, "Text", 10, true, UiTheme.color(&"dim"))
		chip.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_chips.append(chip)
	return _chips[index] as Chip


func _row(index: int) -> Row:
	while _rows.size() <= index:
		var row := Row.new()
		row.build(self, "Row%d" % _rows.size())
		_rows.append(row)
	return _rows[index] as Row


func set_mouse(p: Vector2) -> void:
	mouse = p


func thumb_at(p: Vector2) -> bool:
	return field != Rect2() and field.has_point(p)


func owns(p: Vector2) -> bool:
	if not visible or state == null or not state.open:
		return false
	if field != Rect2() and field.has_point(p):
		return true
	return _skin.visible and Rect2(_skin.position, _skin.size).has_point(p)


func doors() -> Array:
	var out: Array = []
	if not visible or state == null:
		return out
	if _door != null and _door.visible:
		out.append({"id": "search:door", "kind": "search",
			"rect": Rect2(_door.position, _door.size)})
	if _clear != null and _clear.visible:
		out.append({"id": "search:clear", "kind": "search",
			"rect": Rect2(_clear.position, _clear.size)})
	if _collapse != null and _collapse.visible:
		out.append({"id": "search:collapse", "kind": "search",
			"rect": Rect2(_collapse.position, _collapse.size)})
	if field != Rect2() and _panel != null and _panel.visible:
		out.append({"id": "search:field", "kind": "search", "rect": field})
	for chip in _chips:
		var item := chip as Chip
		if item.panel == null or not item.panel.visible:
			continue
		out.append({"id": "search:chip:" + item.kind, "kind": "search",
			"rect": Rect2(item.panel.position, item.panel.size)})
	for i in range(_rows.size()):
		var row := _rows[i] as Row
		if row.skin == null or not row.skin.visible:
			continue
		out.append({"id": "search:row:%d" % i, "kind": "search",
			"rect": Rect2(row.skin.position, row.skin.size)})
	return out


func button_at(p: Vector2) -> String:
	var items: Array = doors()
	for i in range(items.size() - 1, -1, -1):
		var entry: Dictionary = items[i]
		if (entry["rect"] as Rect2).has_point(p):
			return str(entry["id"])
	return ""


func row_index_at(p: Vector2) -> int:
	for i in range(_rows.size() - 1, -1, -1):
		var row := _rows[i] as Row
		if row.skin == null or not row.skin.visible:
			continue
		if Rect2(row.skin.position, row.skin.size).has_point(p):
			return i
	return -1


func chip_at(p: Vector2) -> String:
	for i in range(_chips.size() - 1, -1, -1):
		var chip := _chips[i] as Chip
		if chip.panel == null or not chip.panel.visible:
			continue
		if Rect2(chip.panel.position, chip.panel.size).has_point(p):
			return chip.kind
	return ""


func list_rect() -> Rect2:
	if _skin == null or not _skin.visible:
		return Rect2()
	return Rect2(_skin.position, _skin.size)


class Chip extends RefCounted:
	var panel: Panel = null
	var label: Label = null
	var kind := ""

	func show(rect: Rect2, text: String, chosen: bool, hot: bool) -> void:
		panel.visible = true
		panel.position = rect.position
		panel.size = rect.size
		var fill: Color = UiTheme.color(&"gold") if chosen \
			else Color(1, 1, 1, 0.055 if hot else 0.035)
		panel.add_theme_stylebox_override("panel", SearchOverlay.plate(fill, 6,
			UiTheme.color(&"gold") if chosen else Color(1, 1, 1, 0.09), 1))
		label.position = Vector2.ZERO
		label.size = rect.size
		label.text = text
		label.add_theme_color_override("font_color",
			UiTheme.color(&"ink") if chosen else UiTheme.color(&"soft"))

	func text() -> String:
		return label.text

	func hide_all() -> void:
		panel.visible = false


class Row extends RefCounted:
	var skin: Panel = null
	var edge: ColorRect = null
	var tag: Panel = null
	var tag_label: Label = null
	var name: Label = null
	var caption: Label = null

	func build(parent: Node, node_name: String) -> void:
		skin = Panel.new()
		skin.name = node_name
		skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		parent.add_child(skin)
		edge = WikiText.block(skin, "Edge", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 1.0))
		tag = Panel.new()
		tag.name = "Tag"
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skin.add_child(tag)
		tag_label = WikiText.label(tag, "Tag", 9, true, UiTheme.color(&"soft"))
		tag_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		name = WikiText.label(skin, "Name", 12, true, UiTheme.color(&"text"))
		caption = WikiText.label(skin, "Caption", 10, false, UiTheme.color(&"dim"))
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT

	func hide_all() -> void:
		skin.visible = false

	func show(hit: Dictionary, rect: Rect2, marked: bool, hot: bool, gold: bool,
			accent: Color) -> void:
		skin.visible = true
		skin.position = rect.position
		skin.size = rect.size
		var fill: Color = Color(1, 1, 1, 0.10) if marked \
			else Color(1, 1, 1, 0.045 if hot else 0.022)
		skin.add_theme_stylebox_override("panel", SearchOverlay.plate(fill, 7,
			Color(accent, 0.32) if marked else Color(0, 0, 0, 0), 1 if marked else 0))
		edge.visible = marked
		edge.color = accent
		edge.position = Vector2(1.5, 7.0)
		edge.size = Vector2(2.0, maxf(rect.size.y - 14.0, 4.0))
		var kind := str(hit.get("type", ""))
		var ink: Color = SearchOverlay.type_ink(kind)
		var tag_w := 26.0
		tag.visible = true
		tag.position = Vector2(10.0, (rect.size.y - 17.0) * 0.5)
		tag.size = Vector2(tag_w, 17.0)
		tag.add_theme_stylebox_override("panel", SearchOverlay.plate(
			Color(ink, 0.15), 5, Color(ink, 0.45), 1))
		tag_label.position = Vector2.ZERO
		tag_label.size = Vector2(tag_w, 17.0)
		tag_label.text = str(SearchOverlay.TYPE_TAGS.get(kind, "?"))
		tag_label.add_theme_color_override("font_color", ink)
		var text_x: float = 10.0 + tag_w + 10.0
		var cap_text := str(hit.get("caption", ""))
		var cap_w: float = minf(WikiText.width(caption.get_theme_font("font"), cap_text, 10),
			108.0)
		var name_room: float = maxf(rect.size.x - text_x - cap_w - 12.0, 30.0)
		name.visible = true
		name.position = Vector2(text_x, (rect.size.y - 16.0) * 0.5)
		name.size = Vector2(name_room, 16.0)
		name.text = WikiChrome.fit(name.get_theme_font("font"), str(hit.get("label", "")),
			12, name_room)
		name.add_theme_color_override("font_color",
			UiTheme.color(&"gold") if gold else UiTheme.color(&"text"))
		caption.visible = cap_text != ""
		caption.position = Vector2(rect.size.x - 10.0 - cap_w, (rect.size.y - 14.0) * 0.5)
		caption.size = Vector2(cap_w, 14.0)
		caption.text = cap_text
