extends RefCounted

const DEFAULT_DRAFT := "user://custom_club_drafts/draft.json"
const TRUE_WORDS := ["1", "true", "yes", "on"]
const FALSE_WORDS := ["0", "false", "no", "off"]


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
	return str(raw).strip_edges().to_lower() in TRUE_WORDS


static func bool_option(options: Dictionary, key: String, fallback: bool) -> Dictionary:
	if not options.has(key):
		return {"ok": true, "value": fallback, "error": ""}
	var text := option(options, key).strip_edges().to_lower()
	if text == "" or text in TRUE_WORDS:
		return {"ok": true, "value": true, "error": ""}
	if text in FALSE_WORDS:
		return {"ok": true, "value": false, "error": ""}
	return {"ok": false, "value": fallback, "error": "--%s must be true or false" % key}


static func int_option(options: Dictionary, key: String, fallback: int) -> Dictionary:
	if not options.has(key):
		return {"ok": true, "value": fallback, "error": ""}
	var text := option(options, key).strip_edges()
	if not text.is_valid_int():
		return {"ok": false, "value": fallback,
			"error": "--%s must be a whole number (got '%s')" % [key, text]}
	return {"ok": true, "value": int(text), "error": ""}


static func draft_path(options: Dictionary) -> String:
	var raw := option(options, "draft", "").strip_edges()
	if raw == "":
		return DEFAULT_DRAFT
	if raw.begins_with("user://") or raw.begins_with("res://") or raw.begins_with("/"):
		return raw
	return "user://custom_club_drafts".path_join(raw)


static func output_path(raw: String, id: String) -> String:
	var path := raw.strip_edges()
	if path == "":
		return ""
	if path.ends_with("/") or DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(path)):
		return path.path_join("%s.json" % id)
	if path.begins_with("user://") or path.begins_with("res://") or path.begins_with("/"):
		return path
	return "user://custom_club_drafts".path_join(path)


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


static func write_json(path: String, data: Dictionary) -> Dictionary:
	var folder := path.get_base_dir()
	var problem := CustomClubStore.atomic_write(folder, path,
		JSON.stringify(CustomClubSchema.canonical(data), "  ", true))
	if problem != "":
		return {"ok": false, "error": problem}
	return {"ok": true, "error": ""}


static func parse_value(raw: String) -> Dictionary:
	var text := raw.strip_edges()
	if text == "":
		return {"ok": true, "value": ""}
	if text.begins_with("\"") or text.begins_with("{") or text.begins_with("["):
		var json := JSON.new()
		if json.parse(text) != OK:
			return {"ok": false, "error": "not valid JSON: %s" % raw, "value": null}
		return {"ok": true, "error": "", "value": json.data}
	var lower := text.to_lower()
	if lower == "true":
		return {"ok": true, "error": "", "value": true}
	if lower == "false":
		return {"ok": true, "error": "", "value": false}
	if text.is_valid_int():
		return {"ok": true, "error": "", "value": int(text)}
	if text.is_valid_float():
		return {"ok": true, "error": "", "value": float(text)}
	return {"ok": true, "error": "", "value": text}


static func write_field(club: Dictionary, path: String, value: Variant) -> bool:
	var parts := path.split("/", false)
	if parts.is_empty():
		return false
	var node: Variant = club
	for i in range(parts.size() - 1):
		var part := str(parts[i])
		if node is Dictionary:
			var block: Dictionary = node
			if not block.has(part):
				return false
			node = block[part]
		elif node is Array and part.is_valid_int():
			var list: Array = node
			var index := int(part)
			if index < 0 or index >= list.size():
				return false
			node = list[index]
		else:
			return false
	var last := str(parts[parts.size() - 1])
	if node is Dictionary:
		(node as Dictionary)[last] = value
		return true
	if node is Array and last.is_valid_int():
		var list2: Array = node
		var index2 := int(last)
		if index2 < 0 or index2 >= list2.size():
			return false
		list2[index2] = value
		return true
	return false


static func deep_merge(base: Dictionary, patch: Dictionary) -> void:
	for key in patch:
		var name := str(key)
		var value: Variant = patch[key]
		if value is Dictionary and base.get(name) is Dictionary:
			deep_merge(base[name], value)
		elif value is Dictionary or value is Array:
			base[name] = value.duplicate(true)
		else:
			base[name] = value


static func guess_role_group(role: String) -> String:
	return MarketNeeds.group_of(role)


static func club_summary(club: Dictionary) -> Dictionary:
	var identity: Dictionary = club.get("identity", {}) \
		if club.get("identity") is Dictionary else {}
	var stadium: Dictionary = club.get("stadium", {}) \
		if club.get("stadium") is Dictionary else {}
	var tactics: Dictionary = club.get("tactics", {}) \
		if club.get("tactics") is Dictionary else {}
	var manager: Dictionary = club.get("manager", {}) \
		if club.get("manager") is Dictionary else {}
	var colours: Dictionary = club.get("colours", {}) \
		if club.get("colours") is Dictionary else {}
	var players: Array = club.get("players", []) if club.get("players") is Array else []
	var stature := str(club.get("stature", ""))
	var ages: Array = []
	for raw in players:
		if raw is Dictionary and (raw as Dictionary).get("age") != null:
			ages.append(int((raw as Dictionary).get("age", 0)))
	var average_age := 0.0
	if not ages.is_empty():
		var total := 0
		for age in ages:
			total += int(age)
		average_age = float(total) / float(ages.size())
	return {
		"id": str(club.get("id", "")),
		"format": str(club.get("format", "")),
		"version": int(club.get("version", 0)) if CustomClubSchema.whole(club.get("version")) else 0,
		"name": str(identity.get("name", "")),
		"short": str(identity.get("short", "")),
		"abbr": str(identity.get("abbr", "")),
		"nickname": str(identity.get("nickname", "")),
		"city": str(identity.get("city", "")),
		"nation": str(identity.get("nation", "")),
		"nation_label": MarketNationalities.label(str(identity.get("nation", ""))),
		"stature": stature,
		"stature_label": CustomClubStature.label(stature),
		"stadium": {"name": str(stadium.get("name", "")),
			"capacity": int(stadium.get("capacity", 0))},
		"formation": str(tactics.get("formation", "")),
		"second_formation": str(tactics.get("second_formation", "")),
		"manager": {"name": str(manager.get("name", "")),
			"nation": str(manager.get("nation", "")),
			"mentality": str(manager.get("mentality", "")),
			"trait": str(manager.get("trait", ""))},
		"colours": {"primary": str(colours.get("primary", "")),
			"shorts": str(colours.get("shorts", "")),
			"gk": str(colours.get("gk", "")),
			"pattern": str(colours.get("pattern", ""))},
		"squad_seed": int(club.get("squad_seed", 0)) if CustomClubSchema.whole(club.get(
			"squad_seed")) else 0,
		"squad": {
			"count": players.size(),
			"keepers": CustomClubPlayers.keeper_count(club),
			"average_ovr": CustomClubPlayers.average_ovr(club),
			"average_age": snappedf(average_age, 0.1),
		},
	}


static func player_summary(index: int, row: Dictionary) -> Dictionary:
	var extras: Dictionary = row.get("extras", {}) if row.get("extras") is Dictionary else {}
	var out := {
		"index": index,
		"id": str(row.get("id", "")),
		"name": str(row.get("name", "")),
		"number": int(row.get("number", 0)) if CustomClubSchema.whole(row.get("number")) else 0,
		"role": str(row.get("role", "")),
		"pos": str(row.get("pos", "")),
		"age": int(row.get("age", 0)) if CustomClubSchema.whole(row.get("age")) else 0,
		"nationality": str(row.get("nationality", "")),
		"height": int(row.get("height", 0)) if CustomClubSchema.whole(row.get("height")) else 0,
		"ovr": int(row.get("ovr", 0)) if CustomClubSchema.whole(row.get("ovr")) else 0,
		"date_of_birth": str(row.get("date_of_birth", "")),
	}
	if extras.get("potential") != null and CustomClubSchema.whole(extras["potential"]):
		out["potential"] = int(extras["potential"])
	if row.get("subs") is Dictionary:
		out["sub_stat_count"] = (row["subs"] as Dictionary).size()
	return out


static func players_summary(players: Array) -> Array:
	var out: Array = []
	for i in range(players.size()):
		if players[i] is Dictionary:
			out.append(player_summary(i, players[i]))
	return out


static func squad_summary(players: Array) -> Dictionary:
	var groups := {"GK": 0, "DEF": 0, "MID": 0, "ATT": 0}
	var ages: Array = []
	var ovrs: Array = []
	for raw in players:
		if not raw is Dictionary:
			continue
		var row: Dictionary = raw
		var role := str(row.get("role", ""))
		var group := guess_role_group(role)
		if groups.has(group):
			groups[group] = int(groups[group]) + 1
		if row.get("age") != null and CustomClubSchema.whole(row.get("age")):
			ages.append(int(row["age"]))
		if row.get("ovr") != null and CustomClubSchema.whole(row.get("ovr")):
			ovrs.append(int(row["ovr"]))
	return {"count": players.size(), "keepers": int(groups["GK"]), "groups": groups,
		"average_ovr": _average(ovrs), "min_ovr": _minimum(ovrs), "max_ovr": _maximum(ovrs),
		"average_age": snappedf(_average_float(ages), 0.1),
		"min_age": _minimum(ages), "max_age": _maximum(ages)}


static func _average(values: Array) -> int:
	if values.is_empty():
		return 0
	var total := 0
	for value in values:
		total += int(value)
	return int(round(float(total) / float(values.size())))


static func _average_float(values: Array) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += float(value)
	return total / float(values.size())


static func _minimum(values: Array) -> int:
	if values.is_empty():
		return 0
	var best := int(values[0])
	for value in values:
		best = mini(best, int(value))
	return best


static func _maximum(values: Array) -> int:
	if values.is_empty():
		return 0
	var best := int(values[0])
	for value in values:
		best = maxi(best, int(value))
	return best
