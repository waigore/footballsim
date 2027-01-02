class_name SearchOverlayField
extends RefCounted


var panel: Panel = null
var edge: ColorRect = null
var glass: Panel = null
var glass_stem: Panel = null
var hint: Label = null
var text: Label = null
var caret: ColorRect = null
var clear: Panel = null
var clear_label: Label = null
var collapse: Panel = null
var collapse_bars: Array = []
var touch := false
var accent := Color(0.96, 0.78, 0.30)


static func _mark_role(label: Label) -> void:
	var px: int = label.get_theme_font_size("font_size")
	var role := UiTypography.role_at(px)
	if role == &"":
		label.remove_meta(&"typography_role")
	else:
		label.set_meta(&"typography_role", role)


static func hint_text(touch_in: bool) -> String:
	if touch_in:
		return "Search the world"
	return "Search the world   /   %s" % DisplayCaps.primary_shortcut("K")


func build(parent: Node, node_name: String) -> void:
	panel = Panel.new()
	panel.name = node_name
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(panel)
	edge = WikiText.block(parent, "Edge", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(2.0, 16.0))
	glass = Panel.new()
	glass.name = "Glass"
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(glass)
	glass_stem = Panel.new()
	glass_stem.name = "GlassStem"
	glass_stem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(glass_stem)
	hint = WikiText.label(parent, "Hint", 11, false, UiTheme.color(&"dim"))
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text = WikiText.label(parent, "Query", 12, false, UiTheme.color(&"text"))
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caret = WikiText.block(parent, "Caret", UiTheme.color(&"gold"), Vector2.ZERO, Vector2(1.5, 17.0))
	clear = Panel.new()
	clear.name = "Clear"
	clear.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(clear)
	clear_label = WikiText.label(clear, "Glyph", 11, true, UiTheme.color(&"dim"))
	clear_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clear_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_mark_role(hint)
	_mark_role(text)
	_mark_role(clear_label)
	collapse = Panel.new()
	collapse.name = "Collapse"
	collapse.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(collapse)
	for i in range(3):
		collapse_bars.append(WikiText.block(parent, "CollapseBar%d" % i,
			UiTheme.color(&"soft"), Vector2.ZERO, Vector2(16.0, 2.0)))


func doors(field: Rect2) -> Array:
	var out: Array = []
	if field != Rect2() and panel != null and panel.visible:
		out.append({"id": "search:field", "kind": "search", "rect": field})
	for entry in [[clear, "search:clear"], [collapse, "search:collapse"]]:
		var node := entry[0] as Panel
		if node != null and node.visible:
			out.append({"id": str(entry[1]), "kind": "search",
				"rect": Rect2(node.position, node.size)})
	return out


func _nodes() -> Array:
	return [panel, edge, glass, glass_stem, hint, text, caret, clear, collapse]


func hide_all() -> void:
	for node in _nodes():
		(node as CanvasItem).visible = false
	_vanish()


func _vanish() -> void:
	collapse.visible = false
	for bar in collapse_bars:
		(bar as CanvasItem).visible = false


func settle(state: EntitySearchState, field: Rect2) -> void:
	if state == null or field == Rect2():
		hide_all()
		_vanish()
		return
	var active: bool = state.open or state.expanded
	var mid: float = field.position.y + field.size.y * 0.5
	_settle_frame(field, mid, active)
	var trail: float = field.end.x - 12.0
	if touch:
		trail = SearchBand.collapse_door(field).position.x - 6.0
	var clear_w: float = 24.0 if state.query != "" and not touch else 0.0
	_settle_query(state, field, field.position.x + 32.0, trail, mid, clear_w)
	_settle_collapse(field)


func _settle_frame(field: Rect2, mid: float, active: bool) -> void:
	panel.visible = true
	panel.position = field.position
	panel.size = field.size
	var fill: Color = Color(0.048, 0.072, 0.088, 0.98) if active \
		else Color(0.035, 0.055, 0.070, 0.86)
	panel.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(fill, 8,
		Color(accent, 0.85) if active else Color(1, 1, 1, 0.10), 1))
	edge.visible = active
	edge.color = accent
	edge.position = Vector2(field.position.x + 1.5, mid - 8.0)
	edge.size = Vector2(2.0, 16.0)
	var ink: Color = UiTheme.color(&"soft") if active else UiTheme.color(&"dim")
	glass.visible = true
	glass.position = Vector2(field.position.x + 12.0, mid - 5.5)
	glass.size = Vector2(11.0, 11.0)
	glass.add_theme_stylebox_override("panel", SearchOverlaySkin.ring(ink, 2))
	glass_stem.visible = true
	glass_stem.position = Vector2(field.position.x + 21.0, mid + 3.5)
	glass_stem.size = Vector2(5.0, 2.0)
	glass_stem.add_theme_stylebox_override("panel", SearchOverlaySkin.fill_style(ink, 1))


func _settle_query(state: EntitySearchState, field: Rect2, text_x: float, trail: float,
		mid: float, clear_w: float) -> void:
	var room: float = maxf(trail - text_x - clear_w, 20.0)
	var query_px: int = ChromeDensity.read_size(12)
	WikiText.style(hint, ChromeDensity.read_size(11), false, UiTheme.color(&"dim"))
	WikiText.style(text, query_px, false, UiTheme.color(&"text"))
	_mark_role(hint)
	_mark_role(text)
	hint.visible = state.query == ""
	hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hint.position = Vector2(text_x, field.position.y)
	hint.size = Vector2(room, field.size.y)
	hint.text = hint_text(touch)
	text.visible = state.query != ""
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.position = Vector2(text_x, field.position.y)
	text.size = Vector2(room, field.size.y)
	text.text = state.query
	_settle_caret(state, text_x, mid, room, field.size.y)
	_settle_clear(trail, mid, clear_w)


func _settle_caret(state: EntitySearchState, text_x: float, mid: float, room: float,
		band_h: float) -> void:
	caret.visible = state.query != "" and state.expanded
	if not caret.visible:
		return
	var typed_w: float = UiTheme.medium().get_string_size(state.query,
		HORIZONTAL_ALIGNMENT_LEFT, -1, ChromeDensity.read_size(12)).x
	var caret_h: float = clampf(ChromeRhythm.box_h(UiTheme.medium(), 12), 1.0,
		maxf(band_h - 8.0, 1.0))
	caret.color = accent
	caret.position = Vector2(text_x + minf(typed_w, room) + 1.0, mid - caret_h * 0.5)
	caret.size = Vector2(1.5, caret_h)


func _settle_clear(trail: float, mid: float, clear_w: float) -> void:
	clear.visible = clear_w > 0.0
	if not clear.visible:
		return
	clear.position = Vector2(trail - clear_w, mid - 9.0)
	clear.size = Vector2(18.0, 18.0)
	clear.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(1, 1, 1, 0.08), 9))
	clear_label.text = "×"
	clear_label.position = Vector2.ZERO
	clear_label.size = Vector2(18.0, 18.0)


func _settle_collapse(field: Rect2) -> void:
	collapse.visible = touch
	if not touch:
		for bar in collapse_bars:
			(bar as CanvasItem).visible = false
		return
	var door: Rect2 = SearchBand.collapse_door(field)
	collapse.position = door.position
	collapse.size = door.size
	collapse.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(1, 1, 1, 0.05), 6))
	for i in range(collapse_bars.size()):
		var bar := collapse_bars[i] as CanvasItem
		bar.visible = true
		bar.position = Vector2(door.position.x + 14.0,
			door.position.y + door.size.y * 0.5 - 6.0 + float(i) * 5.0)
		bar.size = Vector2(16.0, 2.0)
