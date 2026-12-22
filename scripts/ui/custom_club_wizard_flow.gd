class_name CustomClubWizardFlow
extends RefCounted

const DRAG_SLOP := 6.0

var shell = null
var draft: CustomClubDraft = null
var _press := Vector2.ZERO
var _pressed := false
var _dragged := false
var _slider := ""


func _init(host: Control) -> void:
	shell = host


func open_new() -> void:
	var club := CustomClubDefaults.build(shell.clubs_flow.next_name(),
		CustomClubStature.DEFAULT_STATURE, CustomClubDefaults.NATION, randi() % 100000)
	_show(CustomClubDraft.new(club, true))


func open_edit(id: String) -> void:
	var loaded := CustomClubStore.read(id)
	if not bool(loaded.get("ok", false)):
		shell.clubs_flow.refresh()
		return
	_show(CustomClubDraft.new(loaded["club"], false))


func _show(next: CustomClubDraft) -> void:
	var surface := "shell:club_edit"
	QueryMeter.begin(surface)
	draft = next
	shell.screen = AppShell.SCREEN_CLUB_EDIT
	shell.prev_screen = AppShell.SCREEN_NONE
	shell.clubs.close()
	if shell.menu != null:
		shell.menu.hide_menu()
	shell.visible = true
	shell.wizard.open(draft, shell.touch, shell.design_vp())
	QueryMeter.end(surface)
	shell.queue_redraw()
	shell.screen_changed.emit()


func refresh() -> void:
	shell.wizard.refresh(shell.design_vp())
	_sync_keyboard()


func _sync_keyboard() -> void:
	if draft.focus == "":
		SoftKeyboard.hide()
		return
	if not shell.touch:
		return
	var door: Control = shell.wizard.form.doors.get("edit:" + draft.focus, null)
	var rect: Rect2 = door.get_global_rect() if door != null else Rect2()
	SoftKeyboard.show_field(draft.text_of(draft.focus), SoftKeyboard.frame_of(rect,
		float(shell.ui_scale)), CustomClubDraft.MAX_TEXT)


func press(id: String) -> bool:
	if id == "back":
		leave()
		return true
	if id == "save":
		save()
	elif not _move(id) and not CustomClubActions.apply(draft, shell.wizard.form.rows, id):
		return false
	refresh()
	return true


func _move(id: String) -> bool:
	var target := -1
	if id == "prev" or id == "next":
		target = maxi(draft.step + (1 if id == "next" else -1), 0)
	elif id.begins_with("step:"):
		target = int(id.substr(5))
	if target < 0:
		return false
	CustomClubActions.go(draft, target)
	shell.wizard.form.scroll = 0.0
	return true


func save() -> bool:
	draft.focus = ""
	if not bool(draft.check()["ok"]):
		return false
	var wrote := CustomClubStore.write(draft.club)
	if not bool(wrote.get("ok", false)):
		return false
	draft.mark_saved()
	return true


func leave() -> void:
	draft.focus = ""
	SoftKeyboard.hide()
	if draft.dirty():
		shell.clubs_flow.ask_discard()
		return
	discard()


func discard() -> void:
	shell.wizard.close()
	draft = null
	shell.clubs_flow.open()


func resume() -> void:
	shell.screen = AppShell.SCREEN_CLUB_EDIT
	shell.prev_screen = AppShell.SCREEN_NONE
	refresh()
	shell.queue_redraw()
	shell.screen_changed.emit()


func key(event: InputEventKey) -> bool:
	if draft.focus != "":
		return _type(event)
	var code := event.keycode
	if code == KEY_ESCAPE:
		leave()
	elif code == KEY_DOWN or code == KEY_PAGEDOWN:
		shell.wizard.form.scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		shell.wizard.form.scroll_by(-120.0)
	elif code == KEY_LEFT or code == KEY_RIGHT:
		return press("next" if code == KEY_RIGHT else "prev")
	else:
		return false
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
	if event is InputEventMouseButton:
		return _button(event as InputEventMouseButton, p)
	if event is InputEventMouseMotion:
		if _slider != "":
			_track(p)
		elif _pressed and (_dragged or p.distance_to(_press) > DRAG_SLOP):
			_dragged = true
			shell.wizard.form.scroll_by(_press.y - p.y)
			_press = p
		shell.wizard.set_mouse(p)
		return true
	if event is InputEventKey and event.pressed:
		return key(event as InputEventKey)
	return false


func _button(event: InputEventMouseButton, p: Vector2) -> bool:
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		shell.wizard.form.scroll_by(48.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		shell.wizard.form.scroll_by(-48.0)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var hit: Array = shell.wizard.form.slider_at(p)
		_slider = str(hit[0]) if not hit.is_empty() else ""
		if _slider != "":
			_track(p)
			return true
		_pressed = true
		_dragged = false
		_press = p
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var was_drag: bool = _dragged or _slider != ""
		_pressed = false
		_dragged = false
		if _slider != "":
			_slider = ""
			refresh()
		if not was_drag:
			press(shell.wizard.button_at(p))
	return true


func _track(p: Vector2) -> void:
	var bar: VolumeSlider = shell.wizard.form.sliders.get(_slider, null)
	if bar == null:
		return
	var bounds := bar.bar_rect()
	var unit := clampf((p.x - bounds.position.x) / maxf(bounds.size.x, 1.0), 0.0, 1.0)
	CustomClubActions.track(draft, CustomClubActions.find(shell.wizard.form.rows, _slider), unit)
	bar.set_value(unit)
