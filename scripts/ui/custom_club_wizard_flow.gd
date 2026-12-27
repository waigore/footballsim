class_name CustomClubWizardFlow
extends RefCounted

const DRAG_SLOP := 6.0

var shell = null
var wizard: CustomClubWizard = null
var screen_id := AppShell.SCREEN_CLUB_EDIT
var draft: CustomClubDraft = null
var _press := Vector2.ZERO
var _pressed := false
var _dragged := false
var _slider := ""
var _scroll_form: CustomClubForm = null
var _slider_form: CustomClubForm = null
var _colour_pad: Dictionary = {}
var _error_fp := ""


func _init(host: Control) -> void:
	shell = host
	wizard = host.get("wizard")


func shelf() -> CustomClubsFlow:
	return shell.clubs_flow


func open_new() -> void:
	var club := CustomClubDefaults.build(shell.clubs_flow.next_name(),
		CustomClubStature.DEFAULT_STATURE, CustomClubDefaults.NATION, randi() % 100000)
	_show(CustomClubDraft.new(club, true))


func open_edit(id: String) -> void:
	var loaded := CustomClubStore.read(id)
	if not bool(loaded.get("ok", false)):
		shell.clubs_flow.refresh()
		return
	var draft := CustomClubDraft.new(loaded["club"], false)
	draft.legacy_overrides_cleared = bool(loaded.get("legacy_finance_overrides", false))
	_show(draft)


func _show(next: CustomClubDraft) -> void:
	var surface := "shell:" + screen_id
	QueryMeter.begin(surface)
	draft = next
	shell.screen = screen_id
	shell.prev_screen = AppShell.SCREEN_NONE
	shelf().view.close()
	if shell.menu != null:
		shell.menu.hide_menu()
	shell.visible = true
	wizard.open(draft, shell.touch, shell.design_vp())
	QueryMeter.end(surface)
	shell.queue_redraw()
	shell.screen_changed.emit()


func refresh() -> void:
	if draft != null and draft.save_error != "" \
			and _error_fp != CustomClubSchema.fingerprint(draft.club):
		draft.save_error = ""
		_error_fp = ""
	wizard.refresh(shell.design_vp())
	_sync_keyboard()


func _sync_keyboard() -> void:
	if draft.nation_open != "":
		if shell.touch:
			SoftKeyboard.show_field(draft.nation_query, SoftKeyboard.frame_of(wizard.nation_picker.band_rect(), float(shell.ui_scale)), CustomClubDraft.MAX_TEXT)
		else:
			SoftKeyboard.hide()
		return
	if draft.focus == "" and draft.date_year_focus and shell.touch:
		var panel: Control = wizard.form.doors.get("date:year_focus", null)
		var at: Rect2 = panel.get_global_rect() if panel != null else Rect2()
		SoftKeyboard.show_field(draft.date_year_text, SoftKeyboard.frame_of(at,
			float(shell.ui_scale)), 4)
		return
	if draft.focus == "" and draft.colour_hex_path != "" and shell.touch:
		var hex_door: Control = wizard.form.doors.get("colour:hex:" + draft.colour_hex_path, null)
		var hex_rect: Rect2 = hex_door.get_global_rect() if hex_door != null else Rect2()
		SoftKeyboard.show_field(draft.colour_hex_text, SoftKeyboard.frame_of(hex_rect,
			float(shell.ui_scale)), 7)
		return
	if draft.focus == "":
		SoftKeyboard.hide()
		return
	if not shell.touch:
		return
	var door: Control = wizard.inspector_form.doors.get("edit:" + draft.focus, null)
	if door == null:
		door = wizard.form.doors.get("edit:" + draft.focus, null)
	var rect: Rect2 = door.get_global_rect() if door != null else Rect2()
	SoftKeyboard.show_field(draft.text_of(draft.focus), SoftKeyboard.frame_of(rect, float(shell.ui_scale)), CustomClubDraft.MAX_TEXT)


func press(id: String) -> bool:
	if id == "back":
		leave()
		return true
	if id == "save" or id == "save_foot":
		return save()
	if not _move(id) and not _apply(id):
		return false
	refresh()
	if id == "act:add" and draft.player >= 0:
		wizard.form.reveal_door("player:%d" % draft.player)
	return true


func _move(id: String) -> bool:
	var target := -1
	if id == "prev" or id == "next":
		target = maxi(draft.step + (1 if id == "next" else -1), 0)
	elif id.begins_with("step:"):
		target = int(id.substr(5))
	if target < 0:
		return false
	var was := draft.step
	CustomClubActions.go(draft, target)
	if draft.step != was:
		draft.save_error = ""
		_error_fp = ""
	wizard.form.scroll = 0.0
	wizard.inspector_form.scroll = 0.0
	return true


func _apply(id: String) -> bool:
	return CustomClubActions.apply(draft, wizard.form.rows + wizard.inspector_form.rows, id)


func _form_at(p: Vector2) -> CustomClubForm:
	for target in [wizard.inspector_form, wizard.form]:
		if target != null and target.visible and target.get_global_rect().has_point(p):
			return target
	return null


func _write() -> Dictionary:
	return CustomClubStore.write(draft.club)


func save() -> bool:
	if draft.date_open:
		CustomClubDatePickerActions.commit_year(draft)
		CustomClubDatePickerActions.close(draft)
	ColourPickerPanel.close(draft)
	draft.focus = ""
	draft.nation_open = ""
	draft.nation_query = ""
	if not bool(draft.check()["ok"]):
		return false
	var wrote := _write()
	if not bool(wrote.get("ok", false)):
		var errors: Array = wrote.get("errors", [])
		draft.save_error = "Could not save: " + (str(errors[0]) if not errors.is_empty() \
			else "unknown error")
		_error_fp = CustomClubSchema.fingerprint(draft.club)
		wizard.form.scroll = 0.0
		wizard.inspector_form.scroll = 0.0
		refresh()
		return false
	var name := str(draft.read("identity/name"))
	draft.mark_saved()
	wizard.close()
	draft = null
	shelf().open(name)
	return true


func leave() -> void:
	if draft.date_open:
		CustomClubDatePickerActions.commit_year(draft)
		CustomClubDatePickerActions.close(draft)
	ColourPickerPanel.close(draft)
	draft.focus = ""
	draft.nation_open = ""
	draft.nation_query = ""
	SoftKeyboard.hide()
	if draft.dirty():
		shelf().ask_discard()
		return
	discard()


func discard() -> void:
	wizard.close()
	draft = null
	shelf().open()


func resume() -> void:
	shell.screen = screen_id
	shell.prev_screen = AppShell.SCREEN_NONE
	refresh()
	shell.queue_redraw()
	shell.screen_changed.emit()


func key(event: InputEventKey) -> bool:
	if draft.nation_open != "":
		return wizard.nation_picker.key(self, event)
	if draft.focus != "":
		return _type(event)
	if draft.date_year_focus:
		CustomClubDatePickerActions.year_key(draft, event)
		refresh()
		return true
	if draft.colour_hex_path != "":
		return _hex_key(event)
	if draft.date_open:
		return _date_key(event)
	if draft.colour_open != "" and event.keycode == KEY_ESCAPE:
		ColourPickerPanel.close(draft)
		refresh()
		return true
	var code := event.keycode
	if code == KEY_ESCAPE:
		if wizard._is_squad_step() and draft.player >= 0:
			draft.player = -1
			draft.show_subs = false
			refresh()
			return true
		leave()
	elif code == KEY_DOWN or code == KEY_PAGEDOWN:
		_key_form().scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		_key_form().scroll_by(-120.0)
	elif code == KEY_LEFT or code == KEY_RIGHT:
		return press("next" if code == KEY_RIGHT else "prev")
	else:
		return false
	return true


func _key_form() -> CustomClubForm:
	if wizard._is_squad_step() and draft.player >= 0 and not wizard.wide_layout():
		return wizard.inspector_form
	if _scroll_form != null and is_instance_valid(_scroll_form) and _scroll_form.visible:
		return _scroll_form
	return wizard.form


func _date_key(event: InputEventKey) -> bool:
	var code := event.keycode
	if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER:
		CustomClubDatePickerActions.close(draft)
		refresh()
		return true
	if code == KEY_LEFT or code == KEY_RIGHT:
		CustomClubDatePickerActions.step_day(draft, 1 if code == KEY_RIGHT else -1)
		refresh()
		return true
	if code == KEY_DOWN or code == KEY_PAGEDOWN:
		wizard.form.scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		wizard.form.scroll_by(-120.0)
	return true


func _hex_key(event: InputEventKey) -> bool:
	var code := event.keycode
	if code == KEY_ESCAPE:
		ColourPickerPanel.close(draft)
		refresh()
		return true
	if code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		draft.colour_hex_path = ""
		draft.colour_hex_text = ""
		draft.colour_hex_fresh = false
	elif code == KEY_BACKSPACE:
		draft.colour_hex_fresh = false
		draft.colour_hex_text = draft.colour_hex_text.substr(0,
			maxi(draft.colour_hex_text.length() - 1, 0))
	else:
		if event.unicode < 32:
			return true
		var ch := char(event.unicode).to_lower()
		if ch.length() != 1 or not "#0123456789abcdef".contains(ch):
			return true
		if draft.colour_hex_fresh:
			draft.colour_hex_text = ""
			draft.colour_hex_fresh = false
		if draft.colour_hex_text.length() < 7:
			draft.colour_hex_text += ch
	ColourPickerPanel.apply_hex(draft, draft.colour_hex_text)
	refresh()
	return true


func _type(event: InputEventKey) -> bool:
	var code := event.keycode
	if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		draft.focus = ""
	elif code == KEY_BACKSPACE:
		draft.backspace()
	elif event.unicode >= 32:
		draft.type_text(char(event.unicode))
	else:
		return true
	refresh()
	return true


func handle(event: InputEvent, p: Vector2) -> bool:
	if draft.nation_open != "":
		return wizard.nation_picker.handle(self, event, p)
	if event is InputEventMouseButton:
		return _button(event as InputEventMouseButton, p)
	if event is InputEventPanGesture:
		var pan := event as InputEventPanGesture
		var pan_form := _form_at(p)
		if pan_form != null:
			pan_form.scroll_by(pan.delta.y * SheetPointer.PAN_STEP)
		return true
	if event is InputEventMouseMotion:
		if not _colour_pad.is_empty():
			_sample_colour(p)
		elif _slider != "":
			_track(p)
		elif _pressed and (_dragged or p.distance_to(_press) > DRAG_SLOP):
			_dragged = true
			var drag_form := _scroll_form if _scroll_form != null else wizard.form
			drag_form.scroll_by(_press.y - p.y)
			_press = p
		wizard.set_mouse(p)
		return true
	if event is InputEventKey and event.pressed:
		return key(event as InputEventKey)
	return false


func _button(event: InputEventMouseButton, p: Vector2) -> bool:
	var target := _form_at(p)
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		if target != null:
			target.scroll_by(48.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		if target != null:
			target.scroll_by(-48.0)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_scroll_form = target
		var pad := CustomClubFormParts.picker_at(target, p)
		if not pad.is_empty():
			_colour_pad = pad
			_sample_colour(p)
			return true
		var hit: Array = target.slider_at(p) if target != null else []
		_slider = str(hit[0]) if not hit.is_empty() else ""
		_slider_form = target
		if _slider != "":
			_track(p)
			return true
		_pressed = true
		_dragged = false
		_press = p
	elif event.button_index == MOUSE_BUTTON_LEFT:
		if not _colour_pad.is_empty():
			_colour_pad = {}
			refresh()
			return true
		var was_drag: bool = _dragged or _slider != ""
		_pressed = false
		_dragged = false
		if _slider != "":
			_slider = ""
			refresh()
		if not was_drag:
			press(wizard.button_at(p))
	return true


func _track(p: Vector2) -> void:
	var target := _slider_form if _slider_form != null else wizard.form
	var bar: VolumeSlider = target.sliders.get(_slider, null)
	if bar == null:
		return
	var bounds := bar.bar_rect()
	var unit := clampf((p.x - bounds.position.x) / maxf(bounds.size.x, 1.0), 0.0, 1.0)
	CustomClubActions.track(draft, CustomClubActions.find(target.rows, _slider), unit)
	bar.set_value(unit)


func _sample_colour(p: Vector2) -> void:
	var picker := _colour_pad.get("picker") as ColourPickerPanel
	if picker == null:
		return
	var hex := picker.sample(str(_colour_pad.get("pad", "")), p)
	var target := str(_colour_pad.get("path", ""))
	if target == "":
		return
	draft.write(target, hex)
	draft.colour_hue = picker.hue
	picker.preview_hex(hex)
	wizard._paint_pane()
