class_name CustomCompetitionStore
extends RefCounted


const DEFAULT_DIR := "user://custom_competitions"
const EXTENSION := "json"

static var dir: String = DEFAULT_DIR
static var epoch := 0


static func path_for(id: String) -> String:
	return dir.path_join("%s.%s" % [id, EXTENSION])


static func list(ctx: Dictionary = {}) -> Dictionary:
	var full := CustomCompetitionSchema.context(ctx)
	var parsed := _parsed()
	full["library"] = library_of(parsed)
	var competitions: Array = []
	var invalid: Array = []
	for name in parsed:
		var entry := _entry(dir.path_join(name), str(name).get_basename(), parsed[name], full)
		if bool(entry["ok"]):
			competitions.append(entry)
		else:
			invalid.append({"file": name, "path": entry["path"], "errors": entry["errors"]})
	competitions.sort_custom(func(a, b): return _name(a).naturalnocasecmp_to(_name(b)) < 0)
	return {"competitions": competitions, "invalid": invalid}


static func _files() -> Array:
	return CustomClubStore.files_in(dir)


static func _parsed() -> Dictionary:
	var out := {}
	for name in _files():
		out[name] = _parse(dir.path_join(name))
	return out


static func _parse(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"error": "file: %s is missing" % path.get_file()}
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	if text.strip_edges() == "":
		return {"error": "file: not readable JSON (line 0: empty file)"}
	if json.parse(text) != OK:
		return {"error": "file: not readable JSON (line %d: %s)" % [maxi(json.get_error_line(), 1),
			json.get_error_message()]}
	return {"data": json.data}


static func library_of(parsed: Dictionary) -> Dictionary:
	var out := {}
	for name in parsed:
		var data: Variant = (parsed[name] as Dictionary).get("data")
		var stem := str(name).get_basename()
		if data is Dictionary and str((data as Dictionary).get("id", "")) == stem:
			out[stem] = data
	return out


static func _entry(path: String, expected_id: String, parsed: Dictionary,
		ctx: Dictionary) -> Dictionary:
	var base := {"ok": false, "path": path, "id": expected_id, "competition": {},
		"fingerprint": "", "warnings": []}
	if parsed.has("error"):
		base["errors"] = [parsed["error"]]
		return base
	var checked := CustomCompetitionSchema.validate(parsed["data"], expected_id, ctx)
	base["ok"] = checked["ok"]
	base["errors"] = checked["errors"]
	base["warnings"] = checked["warnings"]
	base["competition"] = checked["competition"]
	if parsed["data"] is Dictionary:
		base["fingerprint"] = CustomCompetitionSchema.fingerprint(parsed["data"])
	return base


static func _name(entry: Dictionary) -> String:
	return str(((entry.get("competition", {}) as Dictionary).get("identity", {}) \
		as Dictionary).get("name", ""))


static func read(id: String, ctx: Dictionary = {}) -> Dictionary:
	var full := CustomCompetitionSchema.context(ctx)
	full["library"] = library_of(_parsed())
	return _entry(path_for(id), id, _parse(path_for(id)), full)


static func write(comp: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	var id := str(comp.get("id", ""))
	var full := CustomCompetitionSchema.context(ctx)
	var shelf := library_of(_parsed())
	shelf[id] = comp
	full["library"] = shelf
	var checked := CustomCompetitionSchema.validate(comp, "", full)
	if not bool(checked["ok"]):
		return {"ok": false, "errors": checked["errors"], "warnings": checked["warnings"],
			"id": id, "path": ""}
	var clean: Dictionary = checked["competition"]
	var path := path_for(id)
	var text := JSON.stringify(CustomClubSchema.canonical(clean), "  ", true)
	var problem := CustomClubStore.atomic_write(dir, path, text)
	if problem != "":
		return {"ok": false, "errors": [problem], "warnings": [], "id": id, "path": path}
	epoch += 1
	return {"ok": true, "errors": [], "warnings": checked["warnings"], "id": id, "path": path,
		"competition": clean, "fingerprint": CustomCompetitionSchema.fingerprint(clean)}


static func duplicate_competition(id: String, ctx: Dictionary = {}) -> Dictionary:
	var source := read(id, ctx)
	if not bool(source["ok"]):
		return {"ok": false, "errors": source["errors"], "warnings": [], "id": "", "path": ""}
	return write(fresh_copy(source["competition"]), ctx)


static func fresh_copy(comp: Dictionary) -> Dictionary:
	var copy := comp.duplicate(true)
	copy["id"] = CustomClubSchema.new_uuid()
	var identity: Dictionary = copy["identity"]
	identity["name"] = "%s (copy)" % str(identity.get("name", ""))
	var renamed := {}
	for slot in copy.get("participants", []):
		if not slot is Dictionary or str((slot as Dictionary).get("kind", "")) != "inline_club":
			continue
		var club: Dictionary = (slot as Dictionary)["club"]
		var next := CustomClubSchema.new_uuid()
		renamed[str(club.get("id", ""))] = next
		club["id"] = next
		for player in club.get("players", []):
			(player as Dictionary)["id"] = CustomClubSchema.new_uuid()
	for source in copy.get("entrant_sources", []):
		if source is Dictionary and (source as Dictionary).get("clubs") is Array:
			(source as Dictionary)["clubs"] = ((source as Dictionary)["clubs"] as Array).map(
				func(c): return renamed.get(str(c), c))
	return copy


static func delete(id: String) -> bool:
	return delete_file("%s.%s" % [id, EXTENSION])


static func delete_file(file_name: String) -> bool:
	var removed := CustomClubStore.delete_in(dir, file_name)
	if removed:
		epoch += 1
	return removed
