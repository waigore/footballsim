class_name CustomClubsFlow
extends RefCounted

const ACTION_AUTHORITY := {
	"back": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"bad:": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.delete_file"], "god_coupled": false},
	"banner:dismiss": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"cancel": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"confirm:club": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.delete"], "god_coupled": false},
	"confirm:file": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.delete_file"], "god_coupled": false},
	"del:": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.delete"], "god_coupled": false},
	"dup:": {"category": "god", "scope": "world", "sim_entry": ["CustomClubStore.duplicate_club"], "god_coupled": false},
	"edit:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"new": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}


const CONFIRM_ACTION := "custom_club"
const NAMED_SAVES := 3
const DRAG_SLOP := 6.0

var shell = null
var view = null
var screen_id := AppShell.SCREEN_CLUBS
var confirm_tag := CONFIRM_ACTION
var surface := "shell:clubs"
var noun := "club"
var banner := ""
var pending: Dictionary = {}
var _press := Vector2.ZERO
var _pressed := false
var _dragged := false


func _init(host: Control) -> void:
	shell = host
	view = host.get("clubs")


static func detail(club: Dictionary) -> String:
	var players: Array = club.get("players", [])
	return "%s  ·  %d OVR  ·  %d players" % [
		CustomClubStature.label(str(club.get("stature", ""))),
		CustomClubPlayers.average_ovr(club), players.size()]


static func rows(listing: Dictionary) -> Array:
	var out: Array = []
	for entry in listing.get("clubs", []):
		var club: Dictionary = (entry as Dictionary).get("club", {})
		out.append({"id": str(club.get("id", "")), "club": club, "detail": detail(club),
			"name": str((club.get("identity", {}) as Dictionary).get("name", ""))})
	return out


static func bad_rows(listing: Dictionary) -> Array:
	var out: Array = []
	for entry in listing.get("invalid", []):
		var errors: Array = (entry as Dictionary).get("errors", [])
		out.append({"file": str(entry.get("file", "")),
			"error": str(errors[0]) if not errors.is_empty() else "unreadable"})
	return out


func open(saved: String = "") -> void:
	banner = "" if saved == "" else "✓ Saved \"%s\"" % saved
	QueryMeter.begin(surface)
	shell.screen = screen_id
	shell.prev_screen = AppShell.SCREEN_NONE
	if shell.menu != null:
		shell.menu.hide_menu()
	if shell.music != null:
		shell.music.play_menu()
	shell.visible = true
	refresh()
	QueryMeter.end(surface)
	shell.queue_redraw()
	shell.screen_changed.emit()


func refresh() -> void:
	var listing := CustomClubStore.list()
	view.open(rows(listing), bad_rows(listing), shell.touch, shell.design_vp(), banner)


func click(p: Vector2) -> bool:
	return press(view.button_at(p))


func press(id: String) -> bool:
	if id == "banner:dismiss":
		banner = ""
		refresh()
		return true
	banner = ""
	if id == "back":
		shell.nav.back_to_menu()
	elif id == "new":
		create()
	else:
		return _card_door(id)
	return true


func _card_door(id: String) -> bool:
	var arg := id.substr(id.find(":") + 1)
	if id.begins_with("edit:"):
		shell.wizard_flow.open_edit(arg)
	elif id.begins_with("dup:"):
		_duplicate(arg)
		refresh()
	elif id.begins_with("del:"):
		ask_delete("club", arg)
	elif id.begins_with("bad:"):
		ask_delete("file", arg)
	else:
		return id != ""
	return true


func create() -> void:
	shell.wizard_flow.open_new()


func _duplicate(id: String) -> void:
	CustomClubStore.duplicate_club(id)


func _remove(kind: String, target: String) -> void:
	if kind == "club":
		CustomClubStore.delete(target)
	elif kind == "file":
		CustomClubStore.delete_file(target)


func next_name() -> String:
	return unique_name(CustomClubDefaults.NAME, rows(CustomClubStore.list()))


static func unique_name(base: String, taken_rows: Array) -> String:
	var taken: Dictionary = {}
	for row in taken_rows:
		taken[str((row as Dictionary).get("name", ""))] = true
	var name := base
	var n := 2
	while taken.has(name):
		name = "%s %d" % [base, n]
		n += 1
	return name


static func delete_body(names: Array, noun: String = "club") -> String:
	if names.is_empty():
		return "The %s file is removed from this device." % noun
	var shown: Array = names.slice(0, NAMED_SAVES)
	var more := names.size() - shown.size()
	var tail: String = " and %d more" % more if more > 0 else ""
	return "These saves use this %s and will no longer load: %s%s." % [
		noun, ", ".join(shown), tail]


func ask_delete(kind: String, target: String) -> void:
	var title := "DELETE THIS CLUB?"
	var body := delete_body(LeagueSaveCatalog.referencing(target)) if kind == "club" \
		else "%s cannot be read and will be removed." % target
	if kind == "file":
		title = "DELETE THIS FILE?"
	_raise({"kind": kind, "target": target}, title, body, "DELETE")


func ask_discard() -> void:
	_raise({"kind": "discard"}, "DISCARD CHANGES?",
		"Your unsaved edits to this %s will be lost." % noun, "DISCARD")


func editor_flow() -> CustomClubWizardFlow:
	return shell.wizard_flow


func _raise(next: Dictionary, title: String, body: String, ok: String) -> void:
	pending = next
	shell.prev_screen = shell.screen
	shell.screen = AppShell.SCREEN_CONFIRM
	shell.state.confirm_action = confirm_tag
	shell.confirm.open(title, body, ok, "CANCEL", shell.design_vp(), shell.touch)
	shell.confirm.move_to_front()
	shell.queue_redraw()
	shell.screen_changed.emit()


func on_confirmed() -> void:
	var kind := str(pending.get("kind", ""))
	if kind == "discard":
		_settle_confirm()
		editor_flow().discard()
		return
	_remove(kind, str(pending.get("target", "")))
	_settle_confirm()
	open()


func on_cancelled() -> void:
	var kind := str(pending.get("kind", ""))
	_settle_confirm()
	if kind == "discard":
		editor_flow().resume()
		return
	open()


func _settle_confirm() -> void:
	pending = {}
	shell.state.confirm_action = "quit"
	shell.confirm.close()


func key(code: int) -> bool:
	if code == KEY_ESCAPE:
		banner = ""
		shell.nav.back_to_menu()
	elif code == KEY_N:
		banner = ""
		create()
	elif code == KEY_DOWN or code == KEY_PAGEDOWN:
		view.scroll_by(120.0)
	elif code == KEY_UP or code == KEY_PAGEUP:
		view.scroll_by(-120.0)
	else:
		return false
	return true


func handle(event: InputEvent, p: Vector2) -> bool:
	if event is InputEventPanGesture:
		view.scroll_by((event as InputEventPanGesture).delta.y * SheetPointer.PAN_STEP)
		return true
	if event is InputEventMouseButton:
		return _button(event as InputEventMouseButton, p)
	if event is InputEventMouseMotion:
		if _pressed and (_dragged or p.distance_to(_press) > DRAG_SLOP):
			_dragged = true
			view.scroll_by(_press.y - p.y)
			_press = p
		view.set_mouse(p)
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		return key(event.keycode)
	return false


func _button(event: InputEventMouseButton, p: Vector2) -> bool:
	if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
		view.scroll_by(48.0)
	elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
		view.scroll_by(-48.0)
	elif event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_pressed = true
		_dragged = false
		_press = p
	elif event.button_index == MOUSE_BUTTON_LEFT:
		var was_drag := _dragged
		_pressed = false
		_dragged = false
		if not was_drag:
			click(p)
	return true
