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


static func press(focus: SearchFocus, id: String) -> bool:
	if not focus.available() or not handles(id):
		return false
	match id:
		"search:door", "search:field":
			focus.focus()
		"search:collapse":
			focus.collapse()
		"search:clear":
			focus.state.query = ""
			focus.state.open = false
			focus.state.rows = []
			focus.state.highlight = -1
			focus.focus()
		"search:outside":
			focus.state.open = false
			focus.state.highlight = -1
			focus.focused = false
			focus.frame.drop_keyboard()
			focus.refresh()
		_:
			if id.begins_with("search:chip:"):
				chip(focus, id.substr(12))
			elif id.begins_with("search:row:"):
				focus.state.mark(int(id.substr(11)))
				SearchKeys.accept(focus)
			else:
				return false
	return true
