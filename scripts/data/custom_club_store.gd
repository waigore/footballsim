class_name CustomClubStore
extends RefCounted


const DEFAULT_DIR := "user://custom_clubs"
const EXTENSION := "json"
const TMP_PREFIX := "."

static var dir: String = DEFAULT_DIR
static var epoch := 0


static func path_for(id: String) -> String:
	return dir.path_join("%s.%s" % [id, EXTENSION])


static func list() -> Dictionary:
	var clubs: Array = []
	var invalid: Array = []
	for name in _files():
		var path := dir.path_join(name)
		var entry := read_path(path, name.get_basename())
		if bool(entry["ok"]):
			clubs.append(entry)
		else:
			invalid.append({"file": name, "path": path, "errors": entry["errors"]})
	clubs.sort_custom(func(a, b): return _name(a).naturalnocasecmp_to(_name(b)) < 0)
	return {"clubs": clubs, "invalid": invalid}


static func _files() -> Array:
	return files_in(dir)


static func files_in(folder: String) -> Array:
	if not DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(folder)):
		return []
	var out: Array = []
	for name in DirAccess.get_files_at(folder):
		if name.begins_with(TMP_PREFIX) or name.get_extension() != EXTENSION:
			continue
		out.append(name)
	out.sort()
	return out


static func _name(entry: Dictionary) -> String:
	return str(((entry.get("club", {}) as Dictionary).get("identity", {}) as Dictionary).get("name", ""))


static func read(id: String) -> Dictionary:
	return read_path(path_for(id), id)


static func read_path(path: String, expected_id: String = "") -> Dictionary:
	var base := {"ok": false, "path": path, "id": expected_id, "club": {}, "fingerprint": ""}
	if not FileAccess.file_exists(path):
		base["errors"] = ["file: %s is missing" % path.get_file()]
		return base
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if text.strip_edges() == "" or json.parse(text) != OK:
		var blank := text.strip_edges() == ""
		base["errors"] = ["file: not readable JSON (line %d: %s)" % [
			maxi(json.get_error_line(), 1) if not blank else 0,
			json.get_error_message() if not blank else "empty file"]]
		return base
	var checked := CustomClubSchema.validate(json.data, expected_id)
	base["ok"] = checked["ok"]
	base["errors"] = checked["errors"]
	base["club"] = checked["club"]
	base["legacy_finance_overrides"] = _legacy_overrides(json.data)
	if json.data is Dictionary:
		base["fingerprint"] = CustomClubSchema.fingerprint(json.data)
	return base


static func _legacy_overrides(raw: Variant) -> bool:
	if not raw is Dictionary:
		return false
	var doc: Dictionary = raw
	if int(doc.get("version", 0)) != 1:
		return false
	var block: Variant = doc.get("finance_overrides")
	if not block is Dictionary:
		return false
	for key in CustomClubSchema.FINANCE_KEYS:
		if (block as Dictionary).get(key) != null:
			return true
	return false


static func write(club: Dictionary) -> Dictionary:
	var checked := CustomClubSchema.validate(club, "")
	var id := str(club.get("id", ""))
	if not bool(checked["ok"]):
		return {"ok": false, "errors": checked["errors"], "id": id, "path": ""}
	var clean: Dictionary = checked["club"]
	clean["version"] = CustomClubSchema.VERSION
	var path := path_for(id)
	var problem := _atomic(path, JSON.stringify(CustomClubSchema.canonical(clean), "  ", true))
	if problem != "":
		return {"ok": false, "errors": [problem], "id": id, "path": path}
	epoch += 1
	return {"ok": true, "errors": [], "id": id, "path": path, "club": clean,
		"fingerprint": CustomClubSchema.fingerprint(clean)}


static func _atomic(path: String, text: String) -> String:
	return atomic_write(dir, path, text)


static func atomic_write(folder: String, path: String, text: String) -> String:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(folder))
	var tmp := folder.path_join("%s%s.tmp" % [TMP_PREFIX, path.get_file()])
	var out := FileAccess.open(tmp, FileAccess.WRITE)
	if out == null:
		return "file: cannot write %s" % tmp.get_file()
	out.store_string(text + "\n")
	out.flush()
	out.close()
	var from := ProjectSettings.globalize_path(tmp)
	var to := ProjectSettings.globalize_path(path)
	if DirAccess.rename_absolute(from, to) == OK:
		return ""
	DirAccess.remove_absolute(to)
	if DirAccess.rename_absolute(from, to) == OK:
		return ""
	DirAccess.remove_absolute(from)
	return "file: cannot publish %s" % path.get_file()


static func duplicate_club(id: String) -> Dictionary:
	var source := read(id)
	if not bool(source["ok"]):
		return {"ok": false, "errors": source["errors"], "id": "", "path": ""}
	var copy: Dictionary = (source["club"] as Dictionary).duplicate(true)
	copy["id"] = CustomClubSchema.new_uuid()
	var identity: Dictionary = copy["identity"]
	identity["name"] = "%s (copy)" % str(identity.get("name", ""))
	for player in copy["players"]:
		(player as Dictionary)["id"] = CustomClubSchema.new_uuid()
	return write(copy)


static func delete(id: String) -> bool:
	return delete_file("%s.%s" % [id, EXTENSION])


static func delete_file(file_name: String) -> bool:
	return delete_in(dir, file_name)


static func delete_in(folder: String, file_name: String) -> bool:
	if file_name.get_file() != file_name or file_name.get_extension() != EXTENSION:
		return false
	var path := ProjectSettings.globalize_path(folder.path_join(file_name))
	if not FileAccess.file_exists(path):
		return false
	var removed := DirAccess.remove_absolute(path) == OK
	if removed:
		epoch += 1
	return removed
