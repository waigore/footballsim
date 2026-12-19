class_name SearchPress
extends RefCounted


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
	if ROUTES.has(id):
		return bool((ROUTES[id] as Callable).call(focus, ""))
	for token in ROUTES:
		var key := str(token)
		if key.ends_with(":") and id.begins_with(key):
			return bool((ROUTES[token] as Callable).call(focus, id.substr(key.length())))
	return false
