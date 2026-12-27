class_name SearchOverlayList
extends RefCounted


var skin: Panel = null
var rule: ColorRect = null
var note: Label = null
var touch := false
var mouse := Vector2(-1000, -1000)
var accent := Color(0.96, 0.78, 0.30)
var followed: Dictionary = {}
var chips: Array = []
var rows: Array = []


func build(parent: Node) -> void:
	skin = Panel.new()
	skin.name = "Skin"
	skin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(skin)
	rule = WikiText.block(skin, "Rule", Color(1, 1, 1, 0.08), Vector2.ZERO, Vector2(1.0, 1.0))
	note = WikiText.label(skin, "Note", 11, false, UiTheme.color(&"dim"))
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.visible = false


func hide_all() -> void:
	for chip in chips:
		(chip as SearchOverlayChip).hide_all()
	for row in rows:
		(row as SearchOverlayRow).hide_all()
	rule.visible = false
	note.visible = false
	skin.visible = false


func settle(state: EntitySearchState, field: Rect2, vp: Vector2, fold_y: float) -> void:
	hide_all()
	skin.visible = state.open
	if not state.open:
		return
	_settle_skin(state, field, vp, fold_y)
	_settle_chips(state)
	if _is_empty(state):
		_settle_note(state)
		return
	_settle_rows(state)


func _is_empty(state: EntitySearchState) -> bool:
	return state.query != "" and state.rows.is_empty()


func _settle_skin(state: EntitySearchState, field: Rect2, vp: Vector2, fold_y: float) -> void:
	var count: int = maxi(state.rows.size(), 1)
	var list: Rect2 = SearchBand.list_rect(field, vp, count, touch, fold_y)
	if _is_empty(state):
		list.size.y = SearchBand.note_height(touch)
	skin.position = list.position
	skin.size = list.size
	skin.add_theme_stylebox_override("panel", SearchOverlaySkin.plate(Color(0.020, 0.032, 0.040, 0.995), 10,
		Color(accent, 0.24), 1))
	rule.visible = true
	rule.position = Vector2(12.0, 4.0)
	rule.size = Vector2(maxf(list.size.x - 24.0, 8.0), 1.0)


func _settle_chips(state: EntitySearchState) -> void:
	var kinds: Array = [EntitySearch.ALL] + EntitySearch.TYPES
	var list := list_rect()
	var rects: Array = SearchBand.chip_rects(list, kinds, touch)
	for i in range(kinds.size()):
		var kind := str(kinds[i])
		var rect: Rect2 = rects[i]
		var chip := _chip(i)
		var label: String = "ALL" if kind == EntitySearch.ALL \
			else str(EntitySearch.TYPE_LABELS[kind])
		chip.kind = kind
		chip.show(rect, label, state.type_filter == kind, rect.has_point(mouse) and not touch)


func _settle_note(state: EntitySearchState) -> void:
	var box: Rect2 = SearchBand.note_rect(list_rect(), touch)
	note.visible = true
	note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	note.add_theme_font_size_override("font_size", ChromeDensity.read_size(11))
	note.position = box.position
	note.size = box.size
	note.text = "No matches for \u201c%s\u201d" % state.query.strip_edges()


func _settle_rows(state: EntitySearchState) -> void:
	var rows_in: Array = state.rows
	var row_rects: Array = SearchBand.row_rects(list_rect(), rows_in.size(), touch)
	for i in range(rows_in.size()):
		var hit: Dictionary = rows_in[i]
		var rect: Rect2 = row_rects[i]
		var club: bool = str(hit.get("type", "")) == EntitySearch.CLUB
		var row := _row(i)
		row.show(hit, rect, i == state.highlight, rect.has_point(mouse) and not touch,
			club and followed.has(str(hit.get("id", ""))), accent)


func _chip(index: int) -> SearchOverlayChip:
	while chips.size() <= index:
		var chip := SearchOverlayChip.new()
		chip.panel = Panel.new()
		chip.panel.name = "Chip%d" % chips.size()
		chip.panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		skin.get_parent().add_child(chip.panel)
		chip.label = WikiText.label(chip.panel, "Text", 10, true, UiTheme.color(&"dim"))
		chip.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		chip.label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		chips.append(chip)
	return chips[index] as SearchOverlayChip


func _row(index: int) -> SearchOverlayRow:
	while rows.size() <= index:
		var row := SearchOverlayRow.new()
		row.build(skin.get_parent(), "Row%d" % rows.size())
		rows.append(row)
	return rows[index] as SearchOverlayRow


func field_y() -> float:
	if skin == null or not skin.visible:
		return 0.0
	return skin.position.y


func list_rect() -> Rect2:
	if skin == null or not skin.visible:
		return Rect2()
	return Rect2(skin.position, skin.size)


func row_index_at(p: Vector2) -> int:
	for i in range(rows.size() - 1, -1, -1):
		var row := rows[i] as SearchOverlayRow
		if row.skin == null or not row.shown:
			continue
		if Rect2(row.skin.position, row.skin.size).has_point(p):
			return i
	return -1


func chip_at(p: Vector2) -> String:
	for i in range(chips.size() - 1, -1, -1):
		var chip := chips[i] as SearchOverlayChip
		if chip.panel == null or not chip.panel.visible:
			continue
		if Rect2(chip.panel.position, chip.panel.size).has_point(p):
			return chip.kind
	return ""


func doors() -> Array:
	var out: Array = []
	if not skin.visible:
		return out
	for chip in chips:
		var item := chip as SearchOverlayChip
		if item.panel == null or not item.panel.visible:
			continue
		out.append({"id": "search:chip:" + item.kind, "kind": "search",
			"rect": Rect2(item.panel.position, item.panel.size)})
	for i in range(rows.size()):
		var row := rows[i] as SearchOverlayRow
		if row.skin == null or not row.shown:
			continue
		out.append({"id": "search:row:%d" % i, "kind": "search",
			"rect": Rect2(row.skin.position, row.skin.size)})
	return out
