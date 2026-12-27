class_name CustomClubWizardPointer
extends RefCounted

const DRAG_SLOP := 6.0

var flow: CustomClubWizardFlow = null
var press := Vector2.ZERO
var pressed := false
var dragged := false
var slider := ""
var scroll_form: CustomClubForm = null
var slider_form: CustomClubForm = null
var colour_pad: Dictionary = {}


func _init(host: CustomClubWizardFlow) -> void:
	flow = host


func handle(event: InputEvent, p: Vector2) -> bool:
	if flow.draft != null and flow.draft.nation_open != "":
		return flow.wizard.nation_picker.handle(flow, event, p)
	if event is InputEventMouseButton:
		return _button(event as InputEventMouseButton, p)
	if event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		var pan_form := _form_at(p)
		if pan_form != null:
			pan_form.scroll_by(pan.delta.y * SheetPointer.PAN_STEP)
		return true
	if event is InputEventMouseMotion:
		if not colour_pad.is_empty():
			_sample_colour(p)
		elif slider != "":
			_track(p)
		elif pressed and (dragged or p.distance_to(press) > DRAG_SLOP):
			dragged = true
			var drag_form := scroll_form if scroll_form != null else flow.wizard.form
			drag_form.scroll_by(press.y - p.y)
			press = p
		flow.wizard.set_mouse(p)
		return true
	return false


func _form_at(p: Vector2) -> CustomClubForm:
	var wizard := flow.wizard
	for target in [wizard.inspector_form, wizard.form]:
		if target != null and target.visible and target.get_global_rect().has_point(p):
			return target
	return null


func _button(event: InputEventMouseButton, p: Vector2) -> bool:
	var wizard := flow.wizard
	var target := _form_at(p)
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		if target != null:
			target.scroll_by(48.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		if target != null:
			target.scroll_by(-48.0)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		scroll_form = target
		var pad := CustomClubFormParts.picker_at(target, p)
		if not pad.is_empty():
			colour_pad = pad
			_sample_colour(p)
			return true
		var hit: Array = target.slider_at(p) if target != null else []
		slider = str(hit[0]) if not hit.is_empty() else ""
		slider_form = target
		if slider != "":
			_track(p)
			return true
		pressed = true
		dragged = false
		press = p
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if not colour_pad.is_empty():
			colour_pad = {}
			flow.refresh()
			return true
		var was_drag: bool = dragged or slider != ""
		pressed = false
		dragged = false
		if slider != "":
			slider = ""
			flow.refresh()
		if not was_drag:
			flow.press(wizard.button_at(p))
	return true


func _track(p: Vector2) -> void:
	var target := slider_form if slider_form != null else flow.wizard.form
	var bar: VolumeSlider = target.sliders.get(slider, null)
	if bar == null:
		return
	var bounds := bar.bar_rect()
	var unit := clampf((p.x - bounds.position.x) / maxf(bounds.size.x, 1.0), 0.0, 1.0)
	CustomClubActions.track(flow.draft, CustomClubActions.find(target.rows, slider), unit)
	bar.set_value(unit)


func _sample_colour(p: Vector2) -> void:
	var picker := colour_pad.get("picker") as ColourPickerPanel
	if picker == null:
		return
	var hex := picker.sample(str(colour_pad.get("pad", "")), p)
	var target := str(colour_pad.get("path", ""))
	if target == "":
		return
	var draft := flow.draft
	draft.write(target, hex)
	draft.colour_hue = picker.hue
	picker.preview_hex(hex)
	flow.wizard._paint_pane()
