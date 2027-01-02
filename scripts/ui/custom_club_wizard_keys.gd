class_name CustomClubWizardKeys
extends RefCounted

var flow: CustomClubWizardFlow = null


func _init(host: CustomClubWizardFlow) -> void:
	flow = host


func sync_keyboard() -> void:
	var draft := flow.draft
	var wizard := flow.wizard
	var shell = flow.shell
	if draft.nation_open != "":
		if shell.touch:
			SoftKeyboard.show_field(draft.nation_query, SoftKeyboard.frame_of(
				wizard.nation_picker.band_rect(), float(shell.ui_scale)),
				CustomClubDraft.MAX_TEXT)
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
	SoftKeyboard.show_field(draft.text_of(draft.focus), SoftKeyboard.frame_of(rect,
		float(shell.ui_scale)), CustomClubDraft.max_length_for(draft.focus))


func key(event: InputEventKey) -> bool:
	var draft := flow.draft
	var wizard := flow.wizard
	if draft.nation_open != "":
		return wizard.nation_picker.key(flow, event)
	if draft.focus != "":
		return _type(event)
	if draft.date_year_focus:
		CustomClubDatePickerActions.year_key(draft, event)
		flow.refresh()
		return true
	if draft.colour_hex_path != "":
		return _hex_key(event)
	if draft.date_open:
		return _date_key(event)
	if draft.colour_open != "" and event.keycode == KEY_ESCAPE:
		ColourPickerActions.close(draft)
		flow.refresh()
		return true
	var code := event.keycode
	if code == KEY_ESCAPE:
		if wizard._is_squad_step() and draft.player >= 0:
			CustomClubPlayerOps.close(draft)
			flow.refresh()
			return true
		flow.leave()
	elif code == KEY_DOWN or code == KEY_PAGEDOWN:
		_key_form().scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		_key_form().scroll_by(-120.0)
	elif code == KEY_LEFT or code == KEY_RIGHT:
		return flow.press("next" if code == KEY_RIGHT else "prev")
	else:
		return false
	return true


func _key_form() -> CustomClubForm:
	var draft := flow.draft
	var wizard := flow.wizard
	if wizard._is_squad_step() and draft.player >= 0 and not wizard.wide_layout():
		return wizard.inspector_form
	var scrolled: CustomClubForm = flow.scroll_form()
	if scrolled != null and is_instance_valid(scrolled) and scrolled.visible:
		return scrolled
	return wizard.form


func _date_key(event: InputEventKey) -> bool:
	var draft := flow.draft
	var code := event.keycode
	if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER:
		CustomClubDatePickerActions.close(draft)
		flow.refresh()
		return true
	if code == KEY_LEFT or code == KEY_RIGHT:
		CustomClubDatePickerActions.step_day(draft, 1 if code == KEY_RIGHT else -1)
		flow.refresh()
		return true
	if code == KEY_DOWN or code == KEY_PAGEDOWN:
		flow.wizard.form.scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		flow.wizard.form.scroll_by(-120.0)
	return true


func _hex_key(event: InputEventKey) -> bool:
	var draft := flow.draft
	var code := event.keycode
	if code == KEY_ESCAPE:
		ColourPickerActions.close(draft)
		flow.refresh()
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
	ColourPickerActions.apply_hex(draft, draft.colour_hex_text)
	flow.refresh()
	return true


func _type(event: InputEventKey) -> bool:
	var draft := flow.draft
	var code := event.keycode
	if code == KEY_ESCAPE or code == KEY_ENTER or code == KEY_KP_ENTER or code == KEY_TAB:
		draft.focus = ""
	elif code == KEY_BACKSPACE:
		draft.backspace()
	elif event.unicode >= 32:
		draft.type_text(char(event.unicode))
	else:
		return true
	flow.refresh()
	return true
