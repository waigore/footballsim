extends RefCounted

const DRAFTS_DIR := "user://custom_club_drafts"
const TOP_KEYS := ["format", "version", "id", "identity", "colours", "stadium", "stature",
	"tactics", "manager", "academy", "squad_seed", "players"]
const TRUE_WORDS := ["1", "true", "yes", "on"]
const FALSE_WORDS := ["0", "false", "no", "off"]


static func reply(verb: String, ok: bool, fields: Dictionary = {}, errors: Array = [],
		warnings: Array = [], code: int = -1) -> Dictionary:
	var result := {"ok": ok, "verb": verb, "errors": errors.duplicate(),
		"warnings": warnings.duplicate()}
	for key in fields:
		result[key] = fields[key]
	var exit_code := code
	if exit_code < 0:
		exit_code = 0 if ok else 1
	return {"result": result, "exit": exit_code}


static func fail(verb: String, message: String, code: int = 1, fields: Dictionary = {},
		warnings: Array = []) -> Dictionary:
	return reply(verb, false, fields, [message], warnings, code)


static func globalize(path: String) -> String:
	return ProjectSettings.globalize_path(path)


static func normalize_draft(raw: String) -> String:
	var text := raw.strip_edges()
	if text == "":
		return ""
	if text.begins_with("user://") or text.begins_with("res://") or text.begins_with("/"):
		return text
	return DRAFTS_DIR.path_join(text)


static func normalize_output(raw: String, id: String) -> String:
	var path := raw.strip_edges()
	if path == "":
		return ""
	if path.ends_with("/") or DirAccess.dir_exists_absolute(globalize(path)):
		return path.path_join("%s.json" % id)
	if path.begins_with("user://") or path.begins_with("res://") or path.begins_with("/"):
		return path
	return DRAFTS_DIR.path_join(path)


static func option(options: Dictionary, key: String, fallback: String = "") -> String:
	if not options.has(key):
		return fallback
	var raw: Variant = options[key]
	if raw is Array:
		var items: Array = raw
		if items.is_empty():
			return fallback
		return str(items[items.size() - 1])
	if raw == null:
		return fallback
	return str(raw)


static func option_list(options: Dictionary, key: String) -> Array:
	var out: Array = []
	if not options.has(key):
		return out
	var raw: Variant = options[key]
	if raw is Array:
		for item in (raw as Array):
			out.append(str(item))
	else:
		out.append(str(raw))
	return out


static func flag(options: Dictionary, key: String) -> bool:
	if not options.has(key):
		return false
	var raw: Variant = options[key]
	if raw is Array:
		var items: Array = raw
		if items.is_empty():
			return false
		raw = items[items.size() - 1]
	if raw is bool:
		return bool(raw)
	return str(raw).strip_edges().to_lower() in TRUE_WORDS


static func int_option(options: Dictionary, key: String, fallback: int) -> Dictionary:
	if not options.has(key):
		return {"ok": true, "value": fallback, "error": ""}
	var text := option(options, key).strip_edges()
	if not text.is_valid_int():
		return {"ok": false, "value": fallback,
			"error": "--%s must be a whole number (got '%s')" % [key, text]}
	return {"ok": true, "value": int(text), "error": ""}


static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "file is missing: %s" % path, "data": null}
	var text := FileAccess.get_file_as_string(path)
	if text.strip_edges() == "":
		return {"ok": false, "error": "file is empty: %s" % path, "data": null}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false,
			"error": "not readable JSON (line %d: %s)" % [maxi(json.get_error_line(), 1),
				json.get_error_message()], "data": null}
	if not json.data is Dictionary:
		return {"ok": false, "error": "JSON must be an object: %s" % path, "data": null}
	return {"ok": true, "error": "", "data": json.data}


static func load_draft(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok": false, "error": "draft file not found: %s" % path, "code": 3,
			"club": {}}
	var loaded := read_json(path)
	if not bool(loaded["ok"]):
		return {"ok": false, "error": str(loaded["error"]), "code": 1, "club": {}}
	return {"ok": true, "error": "", "code": 0, "club": loaded["data"]}


static func draft_arg(options: Dictionary, verb: String) -> Dictionary:
	if not options.has("draft") or option(options, "draft", "").strip_edges() == "":
		return {"ok": false, "outcome": fail(verb, "--draft <path> is required", 2)}
	var path := normalize_draft(option(options, "draft", ""))
	return {"ok": true, "path": path, "outcome": {}}


static func write_draft(path: String, club: Dictionary) -> String:
	var folder := path.get_base_dir()
	if folder == "":
		folder = DRAFTS_DIR
	return CustomClubStore.atomic_write(folder, path,
		JSON.stringify(CustomClubSchema.canonical(club), "  ", true))


static func delete_file(path: String) -> bool:
	if not FileAccess.file_exists(path):
		return true
	return DirAccess.remove_absolute(globalize(path)) == OK


static func summary(club: Dictionary, valid: Variant = null) -> Dictionary:
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var stadium: Dictionary = club.get("stadium", {}) \
		if club.get("stadium") is Dictionary else {}
	var tactics: Dictionary = club.get("tactics", {}) \
		if club.get("tactics") is Dictionary else {}
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var stature := str(club.get("stature", ""))
	var ok := false
	if valid == null:
		ok = bool(CustomClubSchema.validate(club, str(club.get("id", "")))["ok"])
	else:
		ok = bool(valid)
	var capacity := 0
	if CustomClubSchema.whole(stadium.get("capacity")):
		capacity = int(stadium["capacity"])
	var seed_value := 0
	if CustomClubSchema.whole(club.get("squad_seed")):
		seed_value = int(club["squad_seed"])
	return {
		"id": str(club.get("id", "")),
		"name": str(identity.get("name", "")),
		"abbr": str(identity.get("abbr", "")),
		"nation": str(identity.get("nation", "")),
		"stature": stature,
		"stature_label": CustomClubStature.label(stature),
		"stadium": str(stadium.get("name", "")),
		"capacity": capacity,
		"formation": str(tactics.get("formation", "")),
		"squad_size": players.size(),
		"keepers": CustomClubPlayers.keeper_count(club),
		"average_ovr": CustomClubPlayers.average_ovr(club),
		"squad_seed": seed_value,
		"valid": ok,
	}


static func club_summary(club: Dictionary) -> Dictionary:
	return summary(club)


static func players_list(club: Dictionary) -> Array:
	var out: Array = []
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	for i in range(players.size()):
		if not players[i] is Dictionary:
			continue
		var row: Dictionary = players[i]
		out.append({
			"index": i,
			"id": str(row.get("id", "")),
			"name": str(row.get("name", "")),
			"number": int(row.get("number", 0)) if CustomClubSchema.whole(row.get("number")) else 0,
			"role": str(row.get("role", "")),
			"age": int(row.get("age", 0)) if CustomClubSchema.whole(row.get("age")) else 0,
			"ovr": int(row.get("ovr", 0)) if CustomClubSchema.whole(row.get("ovr")) else 0,
		})
	return out


static func parse_json_object(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if text == "":
		return {"ok": false, "error": "JSON argument is empty", "value": {}}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {"ok": false, "error": "not valid JSON: %s" % json.get_error_message(),
			"value": {}}
	if not json.data is Dictionary:
		return {"ok": false, "error": "JSON argument must be an object", "value": {}}
	return {"ok": true, "error": "", "value": json.data}


static func deep_merge(base: Dictionary, patch: Dictionary) -> void:
	for key in patch:
		var name := str(key)
		var value: Variant = patch[key]
		if value == null:
			base.erase(name)
		elif value is Dictionary and base.get(name) is Dictionary:
			deep_merge(base[name], value)
		elif value is Dictionary or value is Array:
			base[name] = value.duplicate(true)
		else:
			base[name] = value


static func _dotted_lookup(node: Variant, parts: Array, last_index: int, create_last: bool) -> Dictionary:
	var current: Variant = node
	for i in range(last_index):
		var part := str(parts[i])
		if current is Dictionary:
			var block: Dictionary = current
			if i == last_index - 1 and create_last and not block.has(part):
				return {"ok": true, "parent": current, "key": part, "existing": null}
			if not block.has(part):
				return {"ok": false, "error": "unknown path segment '%s'" % part}
			current = block[part]
		elif current is Array:
			if not part.is_valid_int():
				return {"ok": false, "error": "array index '%s' is not a number" % part}
			var list: Array = current
			var index := int(part)
			if index < 0 or index >= list.size():
				return {"ok": false, "error": "array index %d is out of range" % index}
			current = list[index]
		else:
			return {"ok": false, "error": "path segment '%s' is not reachable" % part}
	var leaf := str(parts[last_index])
	if current is Dictionary:
		var parent: Dictionary = current
		return {"ok": true, "parent": current, "key": leaf,
			"existing": parent.get(leaf, null)}
	if current is Array:
		if not leaf.is_valid_int():
			return {"ok": false, "error": "array index '%s' is not a number" % leaf}
		var list2: Array = current
		var index2 := int(leaf)
		if index2 < 0 or index2 >= list2.size():
			return {"ok": false, "error": "array index %d is out of range" % index2}
		return {"ok": true, "parent": current, "key": index2, "existing": list2[index2]}
	return {"ok": false, "error": "path '%s' is not reachable" % ".".join(parts)}


static func set_dotted(club: Dictionary, path: String, raw: String) -> Dictionary:
	var parts := path.split(".", false)
	if parts.is_empty() or not TOP_KEYS.has(str(parts[0])):
		return {"ok": false, "error": "unknown or invalid path '%s'" % path, "code": 2}
	var found := _dotted_lookup(club, parts, parts.size() - 1, true)
	if not bool(found.get("ok", false)):
		return {"ok": false, "error": "invalid --set path '%s': %s" % [path,
			str(found.get("error", ""))], "code": 2}
	var existing: Variant = found["existing"]
	var coerced := _coerce_value(existing, raw)
	if not bool(coerced.get("ok", false)):
		return {"ok": false, "error": "invalid --set value for '%s': %s" % [path,
			str(coerced.get("error", ""))], "code": 2}
	var parent: Variant = found["parent"]
	var key: Variant = found["key"]
	if parent is Dictionary:
		(parent as Dictionary)[str(key)] = coerced["value"]
	else:
		(parent as Array)[int(key)] = coerced["value"]
	return {"ok": true, "error": "", "value": coerced["value"]}


static func _coerce_value(existing: Variant, raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if existing is bool:
		var lower := text.to_lower()
		if lower in TRUE_WORDS:
			return {"ok": true, "value": true, "error": ""}
		if lower in FALSE_WORDS:
			return {"ok": true, "value": false, "error": ""}
		return {"ok": false, "value": null, "error": "expected a true/false value"}
	if existing is int:
		if text.is_valid_int():
			return {"ok": true, "value": int(text), "error": ""}
		return {"ok": false, "value": null, "error": "expected a whole number"}
	if existing is float:
		if text.is_valid_float():
			return {"ok": true, "value": float(text), "error": ""}
		return {"ok": false, "value": null, "error": "expected a number"}
	var wants_json := text.begins_with("{") or text.begins_with("[") or text.begins_with("\"") \
		or text == "true" or text == "false" or text == "null"
	if wants_json:
		var json := JSON.new()
		if json.parse(text) != OK:
			return {"ok": false, "value": null, "error": "not valid JSON"}
		return {"ok": true, "value": json.data, "error": ""}
	return {"ok": true, "value": raw, "error": ""}


static func role_ok(role: String) -> bool:
	return Formations.CANONICAL_ROLES.has(role)


static func player_subs(raw: String) -> Dictionary:
	var parsed := parse_json_object(raw)
	if not bool(parsed["ok"]):
		return {"ok": false, "code": 2, "error": str(parsed["error"]), "value": {}}
	var allowed := {}
	for key in FCRatings.sub_stat_keys():
		allowed[str(key)] = true
	var clean := {}
	for raw_key in (parsed["value"] as Dictionary):
		var key := str(raw_key)
		if not allowed.has(key):
			return {"ok": false, "code": 1, "error": "unknown sub-stat '%s'" % key,
				"value": {}}
		var value: Variant = (parsed["value"] as Dictionary)[raw_key]
		if not CustomClubSchema.whole_in(value, 1, 99):
			return {"ok": false, "code": 1,
				"error": "sub-stat '%s' must be a whole number 1 to 99" % key, "value": {}}
		clean[key] = int(value)
	return {"ok": true, "code": 0, "error": "", "value": clean}


static func complete_subs(subs: Dictionary) -> String:
	var missing: Array = []
	for key in FCRatings.sub_stat_keys():
		var k := str(key)
		if not subs.has(k) or not CustomClubSchema.whole_in(subs[k], 1, 99):
			missing.append(k)
	if missing.is_empty():
		return ""
	return "sub-stats must include all %d keys 1 to 99 (missing or invalid: %s)" % [
		FCRatings.sub_stat_keys().size(), ", ".join(PackedStringArray(missing.slice(0, 8)))]
