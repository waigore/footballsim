class_name CustomClubWizard
extends Control

const EDGE := 24.0
const ROW_H := 44.0
const GAP := 8.0
const WIDE := 960.0
const PANE_W := 300.0
const RAIL_MIN := 104.0
const FORM_MAX := 680.0
const NARROW_H := 560.0
const PANE_MIN_H := 312.0
const PANE_KITS_MIN_H := 354.0
const PANE_STATUS_H := 48.0
const SHEET_MIN_H := 82.0

var save_text := "SAVE CLUB"
var strip_h := CustomClubPreviewPane.STRIP_H
var draft: CustomClubDraft = null
var touch := false
var rail_scroll := 0.0
var form: CustomClubForm = null
var inspector_form: CustomClubForm = null
var nation_picker: NationPicker = null
var rail: Array = []

var _back: CompactDoorButton = null
var _save: CompactDoorButton = null
var _prev: CompactDoorButton = null
var _next: CompactDoorButton = null
var _title: Label = null
var _status: Label = null
var _rail_box: Control = null
var _pane: CustomClubPreviewPane = null
var _sheet: Panel = null
var _closed := true
var _hover := ""
var _squad_wide := false
var _shown_player := -2


func _init() -> void:
	name = "ClubWizard"
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_back = _door("‹  BACK", "Back")
	_save = _door(save_text, "Save")
	_prev = _door("‹  PREV STEP", "Prev")
	_next = _door("NEXT STEP  ›", "Next")
	_title = _label(self, "Title", 20)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_rail_box = Control.new()
	_rail_box.clip_contents = true
	_rail_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_rail_box)
	_sheet = Panel.new()
	_sheet.name = "Sheet"
	CustomClubPreviewPane.skin(_sheet)
	add_child(_sheet)
	form = CustomClubForm.new()
	add_child(form)
	_pane = CustomClubPreviewPane.new()
	add_child(_pane)
	_status = _pane.status
	_build_pane()
	inspector_form = CustomClubForm.new()
	inspector_form.name = "Inspector"
	inspector_form.visible = false
	add_child(inspector_form)
	nation_picker = NationPicker.new()
	nation_picker.name = "NationPicker"
	nation_picker.z_index = 40
	add_child(nation_picker)
	visible = false


func _build_rail(count: int) -> void:
	if rail.size() == count:
		return
	for seg in rail:
		_rail_box.remove_child(seg)
		(seg as Node).queue_free()
	rail.clear()
	for i in range(count):
		var seg := SegmentButton.new()
		seg.name = "Step%d" % (i + 1)
		_rail_box.add_child(seg)
		rail.append(seg)


func _door(text: String, node_name: String) -> CompactDoorButton:
	var door := CompactDoorButton.new()
	door.name = node_name
	door.setup(text)
	door.add_theme_font_size_override("font_size", 13)
	add_child(door)
	return door


func _label(parent: Node, node_name: String, px: int) -> Label:
	return CustomClubPreviewPane.label_in(parent, node_name, px)


func _build_pane() -> void:
	_pane.build()


func open(next: CustomClubDraft, is_touch: bool, viewport: Vector2) -> void:
	draft = next
	touch = is_touch
	_closed = false
	visible = true
	form.scroll = 0.0
	inspector_form.scroll = 0.0
	_shown_player = -2
	_squad_wide = false
	refresh(viewport)


func close() -> void:
	_closed = true
	visible = false


func is_open() -> bool:
	return not _closed


func refresh(viewport: Vector2 = Vector2.ZERO) -> void:
	if draft == null:
		return
	var names := draft.steps()
	_build_rail(names.size())
	var count: int = draft.check()["errors"].size()
	var last: bool = draft.step == names.size() - 1
	_save.disabled = count > 0
	_save.modulate.a = 1.0 if count == 0 else 0.45
	_prev.disabled = draft.step == 0
	_next.setup(save_text if last else "NEXT STEP  ›")
	_next.disabled = count > 0 if last else false
	_next.modulate.a = (1.0 if count == 0 else 0.45) if last else 1.0
	for i in range(rail.size()):
		var issues: int = draft.errors_for(i).size() if i < rail.size() - 1 else 0
		(rail[i] as SegmentButton).setup("%d %s%s" % [i + 1, names[i],
			" !" if issues > 0 else ""], i == draft.step)
	_status.text = draft.save_error if draft.save_error != "" else \
		("OK — ready to save" if count == 0 else "%d to fix before saving" % count)
	_status.add_theme_color_override("font_color", UiTheme.color(
		&"danger" if draft.save_error != "" or count > 0 else &"live"))
	_paint_pane()
	_squad_wide = (viewport.x if viewport.x > 0.0 and viewport.y > 0.0 else get_viewport_rect().size.x) >= WIDE
	if _is_squad_step():
		_refresh_squad(_squad_wide)
	form.show_rows(_rows())
	settle(viewport)


func _rows() -> Array:
	return CustomClubSteps.rows(draft)


func _is_squad_step() -> bool:
	return draft != null and draft.step == 4


func _refresh_squad(wide: bool) -> void:
	if not _is_squad_step():
		inspector_form.visible = false
		return
	var current := draft.player
	if current >= 0 and current != _shown_player:
		inspector_form.scroll = 0.0
	_shown_player = current
	inspector_form.show_rows(CustomClubPlayerInspector.rows(draft, wide))


func _title_text(names: Array) -> String:
	return "%s  ·  STEP %d/%d" % [draft.title(), draft.step + 1, names.size()]


func wide_layout() -> bool:
	return size.x >= WIDE


func settle(viewport: Vector2 = Vector2.ZERO) -> void:
	var vp: Vector2 = viewport if viewport.x > 0.0 and viewport.y > 0.0 else get_viewport_rect().size
	size = vp
	position = Vector2.ZERO
	var wide_now := vp.x >= WIDE
	if _is_squad_step() and wide_now != _squad_wide:
		_squad_wide = wide_now
		_refresh_squad(wide_now)
	var narrow: bool = vp.x < NARROW_H
	_back.set_compact(narrow)
	_save.set_compact(narrow)
	_back.add_theme_font_size_override("font_size", 12 if narrow else 13)
	_save.add_theme_font_size_override("font_size", 12 if narrow else 13)
	var top_w: float = maxf(44.0 if narrow else 116.0, _back.get_combined_minimum_size().x)
	var save_w: float = maxf(44.0 if narrow else 150.0, _save.get_combined_minimum_size().x)
	_place(_back, Vector2(EDGE, 12.0), Vector2(top_w, ROW_H))
	_place(_save, Vector2(vp.x - EDGE - save_w, 12.0), Vector2(save_w, ROW_H))
	_title.add_theme_font_size_override("font_size", 12 if narrow else 20)
	_title.text = _title_text(draft.steps())
	_place(_title, Vector2(EDGE + top_w + GAP, 12.0), Vector2(maxf(vp.x - 2.0 * EDGE - top_w
		- save_w - 2.0 * GAP, 1.0), ROW_H))
	var rail_y := 12.0 + ROW_H + GAP
	_place(_rail_box, Vector2(EDGE, rail_y), Vector2(vp.x - 2.0 * EDGE, ROW_H))
	_lay_rail()
	var foot_y: float = ChromeRhythm.usable_bottom(vp, DisplayCaps.safe_bottom(vp)) - 12.0 - ROW_H
	var nav_w: float = minf(140.0 if narrow else 170.0, maxf((vp.x - 2.0 * EDGE - GAP) * 0.5, 1.0))
	_place(_prev, Vector2(EDGE, foot_y), Vector2(nav_w, ROW_H))
	_place(_next, Vector2(vp.x - EDGE - nav_w, foot_y), Vector2(nav_w, ROW_H))
	var top := rail_y + ROW_H + 12.0; var bottom := foot_y - 12.0
	strip_h = _strip_height(vp.x - 2.0 * EDGE)
	_lay_content(vp, top, bottom)
	var nation_form: CustomClubForm = form
	if _is_squad_step() and draft.player >= 0 and inspector_form.visible:
		nation_form = inspector_form
	nation_picker.settle(draft, nation_form, vp, touch)


func _lay_content(vp: Vector2, top: float, bottom: float) -> void:
	var wide := wide_layout()
	var squad := _is_squad_step()
	var pad := 12.0 if wide else 8.0
	var avail := vp.x - 2.0 * EDGE
	var sheet_top := top
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {})) if draft != null else []
	var pane_min: float = PANE_KITS_MIN_H if not kits.is_empty() else PANE_MIN_H
	if wide and squad:
		_pane.visible = true
		_lay_pane(true)
		var pane_w := clampf((vp.x - 2.0 * EDGE - 16.0) * 0.38, 360.0, 460.0)
		var sw := minf(maxf(vp.x - 2.0 * EDGE - 16.0 - pane_w, 1.0), 860.0)
		var x0 := EDGE + (vp.x - 2.0 * EDGE - sw - 16.0 - pane_w) * 0.5
		var h := maxf(bottom - top, 1.0)
		_place(_sheet, Vector2(x0, top), Vector2(sw, h))
		_place(_pane, Vector2(x0 + sw + 16.0, top), Vector2(pane_w, h))
		_place(form, Vector2(x0 + 12.0, top + 12.0),
			Vector2(maxf(sw - 24.0, 1.0), maxf(h - 24.0, 1.0)))
		_place(inspector_form, Vector2(x0 + sw + 28.0, top + 12.0),
			Vector2(maxf(pane_w - 24.0, 1.0), maxf(h - 24.0, 1.0)))
		for target in [form, inspector_form]:
			target.visible = true
			target.settle()
		return
	if wide and bottom - top >= pane_min:
		_pane.visible = true
		var pane_x := vp.x - EDGE - PANE_W
		_place(_pane, Vector2(pane_x, top), Vector2(PANE_W, maxf(bottom - top, 1.0)))
		avail = pane_x - 2.0 * EDGE
		_lay_pane(true)
	else:
		_pane.visible = false
		if not wide:
			var strip := _strip_shown() and bottom - top - strip_h - 12.0 >= SHEET_MIN_H
			_pane.visible = strip
			_place(_pane, Vector2(EDGE, top), Vector2(vp.x - 2.0 * EDGE, strip_h))
			_lay_pane(false)
			if strip:
				sheet_top = top + strip_h + 12.0
	var sheet_w := minf(avail, FORM_MAX + 2.0 * pad); var sheet_x := EDGE + (avail - sheet_w) * 0.5
	var sheet_h := maxf(bottom - sheet_top, 1.0)
	_place(_sheet, Vector2(sheet_x, sheet_top), Vector2(sheet_w, sheet_h))
	_place(form, Vector2(sheet_x + pad, sheet_top + pad),
		Vector2(maxf(sheet_w - 2.0 * pad, 1.0), maxf(sheet_h - 2.0 * pad, 1.0)))
	if squad:
		for target in [form, inspector_form]:
			_place(target, Vector2(sheet_x + pad, sheet_top + pad),
				Vector2(maxf(sheet_w - 2.0 * pad, 1.0), maxf(sheet_h - 2.0 * pad, 1.0)))
			target.settle()
		form.visible = draft.player < 0
		inspector_form.visible = draft.player >= 0
		return
	form.visible = true
	inspector_form.visible = false
	form.settle()


func _strip_shown() -> bool:
	return draft != null and draft.step <= 1


func _strip_height(width: float) -> float:
	return CustomClubPreviewPane.strip_height(width, draft.club.get("colours", {}))


func _paint_pane() -> void:
	_pane.paint(draft.club)


func _lay_pane(wide: bool) -> void:
	var kits := CustomClubAwayKits.list(draft.club.get("colours", {}))
	_pane.lay(wide, _is_squad_step(), kits)
	if wide and not _is_squad_step():
		_pane.status.visible = _pane.size.y >= (354.0 if kits.size() > 0 else 250.0) + PANE_STATUS_H


func _lay_rail() -> void:
	var avail := _rail_box.size.x
	var count := float(rail.size())
	var each := maxf((avail - GAP * (count - 1.0)) / count, RAIL_MIN)
	var total := each * count + GAP * (count - 1.0)
	var at: float = float(draft.step) if draft != null else 0.0
	var want := at * (each + GAP) - (avail - each) * 0.5
	rail_scroll = clampf(want, 0.0, maxf(total - avail, 0.0))
	for i in range(rail.size()):
		_place(rail[i] as Control, Vector2(float(i) * (each + GAP) - rail_scroll, 0.0),
			Vector2(each, ROW_H))


static func _place(node: Control, at: Vector2, extent: Vector2) -> void:
	node.position = at
	node.size = extent


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	if draft != null and draft.nation_open != "":
		return nation_picker.hit(p)
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"],
			[_next, "save_foot" if _next.text == save_text else "next"]]:
		var door := pair[0] as DoorButton
		if not door.disabled and door.get_global_rect().has_point(p):
			return str(pair[1])
	if _rail_box.get_global_rect().has_point(p):
		for i in range(rail.size()):
			if (rail[i] as Control).get_global_rect().has_point(p):
				return "step:%d" % i
		return ""
	if _is_squad_step():
		if inspector_form.visible and inspector_form.get_global_rect().has_point(p):
			return inspector_form.button_at(p)
		if form.visible and form.get_global_rect().has_point(p):
			return form.button_at(p)
		return ""
	return form.button_at(p)


func all_doors() -> Array:
	var out: Array = []
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"],
			[_next, "save_foot" if _next.text == save_text else "next"]]:
		if not (pair[0] as DoorButton).disabled:
			out.append({"id": str(pair[1]), "node": pair[0]})
	for i in range(rail.size()):
		if _rail_box.get_global_rect().encloses((rail[i] as Control).get_global_rect()):
			out.append({"id": "step:%d" % i, "node": rail[i]})
	for target in [form, inspector_form]:
		if target != null and target.visible:
			out.append_array(target.visible_doors())
	if draft != null and draft.nation_open != "":
		out.append_array(nation_picker.doors())
	return out


func set_mouse(p: Vector2) -> void:
	if draft != null and draft.nation_open != "":
		return
	var next := button_at(p)
	if next == _hover:
		return
	_hover = next
	_back.set_hover(next == "back")
	_save.set_hover(next == "save")
	_prev.set_hover(next == "prev")
	_next.set_hover(next == "next" or next == "save_foot")
	for i in range(rail.size()):
		(rail[i] as SegmentButton).set_hover(next == "step:%d" % i)
	if form.visible:
		form.set_mouse(p)
	if inspector_form.visible:
		inspector_form.set_mouse(p)
