class_name LeagueSaveCatalog
extends RefCounted


static func slugify(name: String) -> String:
	var out := ""
	var last_dash := true
	for i in range(name.length()):
		var ch := name.substr(i, 1).to_lower()
		var ok := (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9")
		if ok:
			out += ch
			last_dash = false
		elif not last_dash:
			out += "-"
			last_dash = true
	return out.strip_edges().trim_suffix("-")

static func unique_slug(base: String) -> String:
	var stem := slugify(base)
	if stem == "":
		stem = "league"
	var candidate := stem
	var n := 2
	while FileAccess.file_exists(LeagueSave.dir.path_join(candidate + LeagueSave.EXT)):
		candidate = "%s-%d" % [stem, n]
		n += 1
	return candidate


static func list() -> Array:
	var out: Array = []
	DirAccess.make_dir_recursive_absolute(LeagueSave.dir)
	for name in DirAccess.get_files_at(LeagueSave.dir):
		if not name.ends_with(LeagueSave.EXT):
			continue
		var file := LeagueSave.dir.path_join(name)
		var info := _peek(file)
		if info.is_empty():
			continue
		if str(info.get("status", "")) == "building":
			if PLDatabase.current_path() != file:
				_discard_building(file)
			continue
		out.append({
			"slug": name.trim_suffix(LeagueSave.EXT),
			"path": file,
			"name": str(info.get("name", name)),
			"status": str(info.get("status", "in_progress")),
			"current_date": str(info.get("current_date", "")),
			"matchday": int(info.get("matchday", 1)),
			"competitions": str(info.get("competitions", "PL")),
			"uefa": str(info.get("uefa", "off")),
			"modified": FileAccess.get_modified_time(file),
			"saved_at": str(info.get("saved_at", "")),
			"custom_clubs": custom_club_ids(str(info.get("custom_clubs", ""))),
			"custom_competitions": custom_competition_ids(str(info.get("custom_competitions", ""))),
		})
	out.sort_custom(func(a, b): return int(a["modified"]) > int(b["modified"]))
	return out


static func find_by_name(name: String) -> Array:
	var wanted := name.strip_edges()
	if wanted == "":
		return []
	var out: Array = []
	for row in list():
		if str(row.get("name", "")).strip_edges() == wanted:
			out.append(str(row["slug"]))
	return out


static func custom_club_ids(raw: String) -> Array:
	return _ids(raw, "custom_club_id")


static func custom_competition_ids(raw: String) -> Array:
	return _ids(raw, "custom_competition_id")


static func _ids(raw: String, key: String) -> Array:
	var json := JSON.new()
	if raw.strip_edges() == "" or json.parse(raw) != OK or not json.data is Array:
		return []
	var out: Array = []
	for entry in json.data:
		if entry is Dictionary and str(entry.get(key, "")) != "":
			out.append(str(entry[key]))
	return out


static func referencing(club_id: String) -> Array:
	return _using("custom_clubs", club_id)


static func referencing_competition(competition_id: String) -> Array:
	return _using("custom_competitions", competition_id)


static func _using(field: String, id: String) -> Array:
	var out: Array = []
	for row in list():
		if (row[field] as Array).has(id):
			out.append(str(row["name"]))
	return out


static func _peek(file: String) -> Dictionary:
	var db := SQLite.new()
	db.path = file
	if not db.open_db():
		return {}
	PLDatabase.record_external_query("save_meta peek: " + file.get_file())
	var out := {}
	if db.query("SELECT key, value FROM save_meta;"):
		for row in db.query_result:
			out[str(row["key"])] = str(row["value"])
	db.close_db()
	return out


static func _discard_building(file: String) -> void:
	PLRepository.shared().invalidate()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))

static func remove(slug: String) -> bool:
	var file := LeagueSave.dir.path_join(slug + LeagueSave.EXT)
	if not FileAccess.file_exists(file):
		return false
	if PLDatabase.current_path() == file:
		LeagueSave.close()
	PLRepository.shared().invalidate()
	return DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK


static func remove_all() -> int:
	LeagueSave.close()
	var bound := PLDatabase.current_path()
	if bound != "" and bound.get_base_dir() == LeagueSave.dir:
		PLDatabase.reset()
	PLRepository.shared().invalidate()
	var removed := 0
	for name in DirAccess.get_files_at(LeagueSave.dir):
		if not name.ends_with(LeagueSave.EXT):
			continue
		var file := LeagueSave.dir.path_join(name)
		if DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK:
			removed += 1
	return removed
