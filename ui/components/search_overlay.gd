class_name SearchOverlay
extends Control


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


static func hint_text(touch_in: bool) -> String:
	if touch_in:
		return "Search the world"
	return "Search the world   /   %s" % DisplayCaps.primary_shortcut("K")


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


func _hide_all() -> void:
	for node in [_panel, _edge, _glass, _glass_stem, _hint, _text, _caret, _clear,
			_collapse, _skin, _rule, _note, _door]:
		(node as CanvasItem).visible = false
	for bar in _collapse_bars:
		(bar as CanvasItem).visible = false
	for chip in _chips:
		(chip as SearchOverlayChip).hide_all()
	for row in _rows:
		(row as SearchOverlayRow).hide_all()


func _hide_field() -> void:
	for node in [_panel, _edge, _glass, _glass_stem, _hint, _text, _caret, _clear, _collapse]:
		(node as CanvasItem).visible = false
	for bar in _collapse_bars:
		(bar as CanvasItem).visible = false
	for chip in _chips:
		(chip as SearchOverlayChip).hide_all()
	for row in _rows:
		(row as SearchOverlayRow).hide_all()
	_skin.visible = false
	_rule.visible = false
	_note.visible = false


func _settle_door(door: Rect2) -> void:
	_door.visible = door != Rect2()
	if not _door.visible:
		return
	_door.position = door.position
	_door.size = door.size
	_door.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(0.045, 0.070, 0.085, 0.92), 8,
		Color(UiTheme.color(&"dim"), 0.55), 1))
	var cx: float = door.size.x * 0.5
	var cy: float = door.size.y * 0.5
	var ink: Color = UiTheme.color(&"soft")
	_door_ring.position = Vector2(cx - 7.0, cy - 8.0)
	_door_ring.size = Vector2(12.0, 12.0)
	_door_ring.add_theme_stylebox_override("panel", SearchOverlaySkin.ring(ink, 2, 6))
	_door_stem.position = Vector2(cx + 3.0, cy + 3.0)
	_door_stem.size = Vector2(6.0, 2.0)
	_door_stem.add_theme_stylebox_override("panel", SearchOverlaySkin.fill_style(ink, 1))


func _settle_field() -> void:
	var live: bool = state.open
	var active: bool = live or state.expanded
	var mid: float = field.position.y + field.size.y * 0.5
	_panel.visible = true
	_panel.position = field.position
	_panel.size = field.size
	var fill: Color = Color(0.048, 0.072, 0.088, 0.98) if active \
		else Color(0.035, 0.055, 0.070, 0.86)
	_panel.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(fill, 8,
		Color(accent, 0.85) if active else Color(1, 1, 1, 0.10), 1))
	_edge.visible = active
	_edge.color = accent
	_edge.position = Vector2(field.position.x + 1.5, mid - 8.0)
	_edge.size = Vector2(2.0, 16.0)
	var ink: Color = UiTheme.color(&"soft") if active else UiTheme.color(&"dim")
	_glass.visible = true
	_glass.position = Vector2(field.position.x + 12.0, mid - 5.5)
	_glass.size = Vector2(11.0, 11.0)
	_glass.add_theme_stylebox_override("panel", SearchOverlaySkin.ring(ink, 2))
	_glass_stem.visible = true
	_glass_stem.position = Vector2(field.position.x + 21.0, mid + 3.5)
	_glass_stem.size = Vector2(5.0, 2.0)
	_glass_stem.add_theme_stylebox_override("panel", SearchOverlaySkin.fill_style(ink, 1))
	var text_x: float = field.position.x + 32.0
	var trail: float = field.end.x - 12.0
	if touch:
		trail = SearchBand.collapse_door(field).position.x - 6.0
	var clear_w: float = 24.0 if state.query != "" and not touch else 0.0
	var room: float = maxf(trail - text_x - clear_w, 20.0)
	_hint.visible = state.query == ""
	_hint.position = Vector2(text_x, mid - 8.0)
	_hint.size = Vector2(room, 16.0)
	_hint.text = hint_text(touch)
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
		_clear.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(1, 1, 1, 0.08), 9))
		_clear_label.text = "×"
		_clear_label.position = Vector2.ZERO
		_clear_label.size = Vector2(18.0, 18.0)
	_collapse.visible = touch
	if touch:
		var door: Rect2 = SearchBand.collapse_door(field)
		_collapse.position = door.position
		_collapse.size = door.size
		_collapse.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(1, 1, 1, 0.05), 6))
		for i in range(_collapse_bars.size()):
			var bar := _collapse_bars[i] as CanvasItem
			bar.visible = true
			bar.position = Vector2(door.position.x + 14.0,
				door.position.y + door.size.y * 0.5 - 6.0 + float(i) * 5.0)
			bar.size = Vector2(16.0, 2.0)


func _settle_list() -> void:
	for chip in _chips:
		(chip as SearchOverlayChip).hide_all()
	for row in _rows:
		(row as SearchOverlayRow).hide_all()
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
	_skin.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(0.020, 0.032, 0.040, 0.995), 10,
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


func _chip(index: int) -> SearchOverlayChip:
	while _chips.size() <= index:
		var chip := SearchOverlayChip.new()
		chip.panel = Panel.new()
		chip.panel.name = "Chip%d" % _chips.size()
		chip.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(chip.panel)
		chip.label = WikiText.label(chip.panel, "Text", 10, true, UiTheme.color(&"dim"))
		chip.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_chips.append(chip)
	return _chips[index] as SearchOverlayChip


func _row(index: int) -> SearchOverlayRow:
	while _rows.size() <= index:
		var row := SearchOverlayRow.new()
		row.build(self, "Row%d" % _rows.size())
		_rows.append(row)
	return _rows[index] as SearchOverlayRow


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
		var item := chip as SearchOverlayChip
		if item.panel == null or not item.panel.visible:
			continue
		out.append({"id": "search:chip:" + item.kind, "kind": "search",
			"rect": Rect2(item.panel.position, item.panel.size)})
	for i in range(_rows.size()):
		var row := _rows[i] as SearchOverlayRow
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
		var row := _rows[i] as SearchOverlayRow
		if row.skin == null or not row.skin.visible:
			continue
		if Rect2(row.skin.position, row.skin.size).has_point(p):
			return i
	return -1


func chip_at(p: Vector2) -> String:
	for i in range(_chips.size() - 1, -1, -1):
		var chip := _chips[i] as SearchOverlayChip
		if chip.panel == null or not chip.panel.visible:
			continue
		if Rect2(chip.panel.position, chip.panel.size).has_point(p):
			return chip.kind
	return ""


func list_rect() -> Rect2:
	if _skin == null or not _skin.visible:
		return Rect2()
	return Rect2(_skin.position, _skin.size)

