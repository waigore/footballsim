class_name ConstraintBreaches
extends RefCounted


const META_KEY := "constraint_breaches"
const CAP := 64


static func record(domain: String, found: Array) -> void:
	if found.is_empty():
		return
	var kept := breaches()
	var keys := {}
	for key in kept:
		keys[key] = true
	for item in found:
		var raw_id := str(item.get("id", ""))
		if raw_id == "":
			continue
		var key := "%s:%s" % [domain, raw_id]
		if keys.has(key):
			kept[key]["detail"] = str(item.get("detail", kept[key].get("detail", "")))
			continue
		keys[key] = true
		kept[key] = {"domain": domain, "id": raw_id,
			"detail": str(item.get("detail", ""))}
	_cap(kept, domain)
	_write(kept)


static func breaches() -> Dictionary:
	if not _has_meta():
		return {}
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [META_KEY])
	var parsed: Variant = JSON.parse_string(str(row.get("value", "{}")))
	return parsed if parsed is Dictionary else {}


static func _has_meta() -> bool:
	if PLDatabase.get_db() == null:
		return false
	var row := PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'save_meta';")
	return not row.is_empty()


static func breaches_for(domain: String) -> Array:
	var out: Array = []
	var all := breaches()
	for key in all:
		var row: Variant = all[key]
		if row is Dictionary and str(row.get("domain", "")) == domain:
			out.append(row)
	return out


static func unique(found: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out


static func clear() -> void:
	if PLDatabase.get_db() == null:
		return
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [META_KEY])


static func clear_domain(domain: String) -> void:
	var kept := breaches()
	for key in kept.keys():
		if str((kept[key] as Dictionary).get("domain", "")) == domain:
			kept.erase(key)
	_write(kept)


static func _cap(kept: Dictionary, domain: String) -> void:
	var keys: Array = []
	for key in kept:
		if str((kept[key] as Dictionary).get("domain", "")) == domain:
			keys.append(key)
	while keys.size() > CAP:
		kept.erase(keys.pop_front())


static func _write(kept: Dictionary) -> void:
	if not _has_meta():
		return
	PLDatabase.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES (?, ?);",
		[META_KEY, JSON.stringify(kept)])
