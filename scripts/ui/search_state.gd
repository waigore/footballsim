class_name EntitySearchState
extends RefCounted


const ALL := EntitySearch.ALL
const TYPES := EntitySearch.TYPES

var query := ""
var type_filter := ALL
var highlight := -1
var open := false
var expanded := true
var rows: Array = []
var typed_session := false


func can_lift() -> bool:
	return not open


func collapse() -> void:
	open = false
	query = ""
	highlight = -1
	rows = []
	expanded = false


func expand() -> void:
	expanded = true
	open = false
	highlight = -1


func blur() -> void:
	open = false
	query = ""
	highlight = -1
	rows = []


func type_char(ch: String) -> bool:
	if ch == "":
		return false
	query += ch
	changed()
	return true


func type_code(code: int, to_upper: bool = false) -> bool:
	if code == KEY_BACKSPACE:
		return backspace()
	var ch := LeagueTextField.char_of(code)
	if ch == "":
		return false
	if code == KEY_SPACE:
		return type_char(" ")
	return type_char(ch.to_upper() if to_upper else ch)


func backspace() -> bool:
	if query == "":
		return false
	query = query.substr(0, query.length() - 1)
	changed()
	return true


func accept_unicode(unicode: int) -> bool:
	if unicode <= 0:
		return false
	var ch := char(unicode)
	if ch == "" or unicode < 32:
		return false
	return type_char(ch)


func set_type(kind: String) -> void:
	type_filter = kind if kind == ALL or TYPES.has(kind) else ALL
	changed()


func chip_kind(kind: String) -> void:
	set_type(kind)


func changed() -> void:
	highlight = -1
	open = true
	typed_session = true
	rows = EntitySearch.run(query, type_filter)


func refresh() -> void:
	rows = EntitySearch.run(query, type_filter) if query != "" else []
	if highlight >= rows.size():
		highlight = rows.size() - 1


func move(delta: int) -> void:
	if rows.is_empty():
		highlight = -1
		return
	if highlight < 0:
		highlight = 0 if delta >= 0 else rows.size() - 1
		return
	highlight = posmod(highlight + delta, rows.size())


func mark(index: int) -> void:
	if index >= 0 and index < rows.size():
		highlight = index


func chosen() -> Dictionary:
	if rows.is_empty():
		return {}
	if highlight < 0:
		return rows[0]
	return rows[highlight]


func is_empty_result() -> bool:
	return open and typed_session and query != "" and rows.is_empty()


func snapshot() -> Dictionary:
	return {"query": query, "type": type_filter, "highlight": highlight, "open": open,
		"expanded": expanded, "rows": rows}


func restore(saved: Dictionary) -> void:
	query = str(saved.get("query", ""))
	type_filter = str(saved.get("type", ALL))
	highlight = int(saved.get("highlight", -1))
	open = bool(saved.get("open", false))
	rows = saved.get("rows", [])
	typed_session = query != ""
