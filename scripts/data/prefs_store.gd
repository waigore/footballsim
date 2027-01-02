class_name PrefsStore
extends RefCounted


const PATH := "user://prefs.cfg"
const SECTION_UI := "ui"
const KEY_TABLE_SORTS := "wiki_table_sorts"

static var path_override := ""


static func current_path() -> String:
	if path_override != "":
		return path_override
	return PATH


static func _path(path: String) -> String:
	if path == PATH:
		return current_path()
	return path


static func load_table_sorts(path: String = PATH) -> Dictionary:
	var raw = _read(path).get_value(SECTION_UI, KEY_TABLE_SORTS, "")
	if typeof(raw) != TYPE_STRING:
		return {}
	var text := str(raw)
	if text.strip_edges() == "":
		return {}
	var json := JSON.new()
	if json.parse(text) != OK or not (json.data is Dictionary):
		return {}
	var out := {}
	var root: Dictionary = json.data
	for key in root:
		if typeof(key) != TYPE_STRING:
			continue
		var table_id := str(key)
		if table_id == "":
			continue
		var entry: Variant = root[key]
		if not (entry is Dictionary):
			continue
		var col_raw: Variant = (entry as Dictionary).get("col", null)
		var dir_raw: Variant = (entry as Dictionary).get("dir", null)
		if typeof(col_raw) != TYPE_STRING or typeof(dir_raw) != TYPE_STRING:
			continue
		var col := str(col_raw)
		var dir := str(dir_raw)
		if col.strip_edges() == "" or (dir != "asc" and dir != "desc"):
			continue
		out[table_id] = {"col": col, "dir": dir}
	return out


static func save_table_sorts(sorts: Dictionary, path: String = PATH) -> bool:
	var cfg := _read(path)
	cfg.set_value(SECTION_UI, KEY_TABLE_SORTS, JSON.stringify(sorts))
	return cfg.save(_path(path)) == OK


static func _read(path: String) -> ConfigFile:
	var cfg := ConfigFile.new()
	cfg.load(_path(path))
	return cfg
