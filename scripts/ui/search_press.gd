class_name SearchPress
extends RefCounted

const ACTION_AUTHORITY := {
	"search:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:chip:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:clear": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:collapse": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:door": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:field": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:outside": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
	"search:row:": {"category": "read_only", "scope": "none", "sim_entry": [], "god_coupled": false},
}



static func handles(id: String) -> bool:
	return id.begins_with("search:")


static func chip(focus: SearchFocus, kind: String) -> void:
	if not focus.available():
		return
	if not focus.state.expanded:
		focus.state.expanded = true
	focus.state.set_type(kind)
	focus.refresh()


static var ROUTES := {
	"search:door": func(focus: SearchFocus, _rest: String) -> bool:
		focus.focus()
		return true,
	"search:field": func(focus: SearchFocus, _rest: String) -> bool:
		focus.focus()
		return true,
	"search:collapse": func(focus: SearchFocus, _rest: String) -> bool:
		focus.collapse()
		return true,
	"search:clear": func(focus: SearchFocus, _rest: String) -> bool:
		focus.state.query = ""
		focus.state.open = false
		focus.state.rows = []
		focus.state.highlight = -1
		focus.focus()
		return true,
	"search:outside": func(focus: SearchFocus, _rest: String) -> bool:
		focus.state.open = false
		focus.state.highlight = -1
		focus.focused = false
		focus.frame.drop_keyboard()
		focus.refresh()
		return true,
	"search:chip:": func(focus: SearchFocus, rest: String) -> bool:
		chip(focus, rest)
		return true,
	"search:row:": func(focus: SearchFocus, rest: String) -> bool:
		focus.state.mark(int(rest))
		SearchKeys.accept(focus)
		return true,
}


static func press(focus: SearchFocus, id: String) -> bool:
	if not focus.available() or not handles(id):
		return false
	return DoorRoutes.press(ROUTES, focus, id)
