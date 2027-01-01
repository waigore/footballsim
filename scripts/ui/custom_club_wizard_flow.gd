class_name CustomClubWizardFlow
extends RefCounted

const ACTION_AUTHORITY := {
	"act:add": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"next": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"prev": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"save": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.write"], "god_coupled": false},
	"step:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}


var shell = null
var wizard: CustomClubWizard = null
var screen_id := AppShell.SCREEN_CLUB_EDIT
var draft: CustomClubDraft = null
var keys: CustomClubWizardKeys = null
var pointer: CustomClubWizardPointer = null
var _error_fp := ""


func _init(host: Control) -> void:
	shell = host
	wizard = host.get("wizard")
	keys = CustomClubWizardKeys.new(self)
	pointer = CustomClubWizardPointer.new(self)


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
	keys.sync_keyboard()


func press(id: String) -> bool:
	if id == "back":
		leave()
		return true
	if id == "save":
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


func _write() -> Dictionary:
	return CustomClubStore.write(draft.club)


func save() -> bool:
	if draft.date_open:
		CustomClubDatePickerActions.commit_year(draft)
		CustomClubDatePickerActions.close(draft)
	ColourPickerActions.close(draft)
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
	ColourPickerActions.close(draft)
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
	return keys.key(event)


func scroll_form() -> CustomClubForm:
	return pointer.scroll_form


func handle(event: InputEvent, p: Vector2) -> bool:
	if event is InputEventKey and event.pressed:
		return key(event as InputEventKey)
	return pointer.handle(event, p)
