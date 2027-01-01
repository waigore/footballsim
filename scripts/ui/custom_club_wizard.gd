class_name CustomClubWizard
extends Control

const WIDE := CustomClubWizardLayout.WIDE
const FORM_MAX := CustomClubWizardLayout.FORM_MAX
const SHEET_MIN_H := CustomClubWizardLayout.SHEET_MIN_H
const NARROW_H := CustomClubWizardLayout.NARROW_H

var save_text := "SAVE CLUB"
var strip_h := CustomClubPreviewPane.STRIP_H
var draft: CustomClubDraft = null
var touch := false
var rail_scroll := 0.0
var form: CustomClubForm = null
var inspector_form: CustomClubForm = null
var nation_picker: NationPicker = null
var rail: Array = []
var layout: CustomClubWizardLayout = null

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
	layout = CustomClubWizardLayout.new(self)
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UiTheme.theme()
	_back = _door("‹  BACK", "Back")
	_save = _door(save_text, "Save")
	_prev = _door("‹  PREV STEP", "Prev")
	_next = _door("NEXT STEP  ›", "Next")
	_title = _label(self, "Title", &"section")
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
	UiTypography.apply(door, &"body")
	add_child(door)
	return door


func _label(parent: Node, node_name: String, role: StringName) -> Label:
	return CustomClubPreviewPane.label_in(parent, node_name, role)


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
	_next.visible = not last
	_next.disabled = last
	if last:
		_next.set_hover(false)
		if _hover == "next":
			_hover = ""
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
	return CustomClubStepPages.rows(draft)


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
	layout.settle(viewport)


func _strip_shown() -> bool:
	return layout.strip_shown()


func _strip_height(width: float) -> float:
	return layout.strip_height(width)


func _lay_pane(wide: bool) -> void:
	layout.lay_pane(wide)


func _paint_pane() -> void:
	layout.paint_pane()


func button_at(p: Vector2) -> String:
	if _closed:
		return ""
	if draft != null and draft.nation_open != "":
		return nation_picker.hit(p)
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"], [_next, "next"]]:
		var door := pair[0] as DoorButton
		if door.visible and not door.disabled and door.get_global_rect().has_point(p):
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
	for pair in [[_back, "back"], [_save, "save"], [_prev, "prev"], [_next, "next"]]:
		var door := pair[0] as DoorButton
		if door.visible and not door.disabled:
			out.append({"id": str(pair[1]), "node": door})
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
	_next.set_hover(_next.visible and next == "next")
	for i in range(rail.size()):
		(rail[i] as SegmentButton).set_hover(next == "step:%d" % i)
	if form.visible:
		form.set_mouse(p)
	if inspector_form.visible:
		inspector_form.set_mouse(p)
