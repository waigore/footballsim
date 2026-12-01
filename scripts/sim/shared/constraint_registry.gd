class_name ConstraintRegistry
extends RefCounted


const PATH_PREFIX := "res://data/"


static func counts(slug: String) -> Dictionary:
	var text := FileAccess.get_file_as_string("%s%s_constraints.json" % [PATH_PREFIX, slug])
	if text.is_empty():
		return {"total": 0, "checked": 0, "deferred": 0}
	return counts_of(JSON.parse_string(text))


static func counts_of(parsed: Variant) -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	if not parsed is Dictionary:
		return out
	for raw in (parsed as Dictionary).get("predicates", []):
		if not raw is Dictionary:
			continue
		var entry: Dictionary = raw
		out["total"] = int(out["total"]) + 1
		if _unchecked(entry):
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	return out


static func merge(log: Array, found: Array) -> Array:
	var out: Array = log.duplicate(true)
	var known := {}
	for item in out:
		known[_key(item)] = true
	for item in found:
		var key := _key(item)
		if known.has(key):
			continue
		known[key] = true
		out.append(item)
	while out.size() > ConstraintBreaches.CAP:
		out.pop_front()
	return out


static func report(scope: String, found: Array, counts: Dictionary) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	return {
		"ok": unique.is_empty(), "scope": scope, "checked": int(counts.get("checked", 0)),
		"deferred": int(counts.get("deferred", 0)), "total": int(counts.get("total", 0)),
		"breaches": unique, "count": unique.size(),
	}


static func _unchecked(entry: Dictionary) -> bool:
	var tiers: Array = entry.get("tiers", [])
	if tiers.is_empty():
		return true
	return tiers.has("C") and not tiers.has("A") and entry.get("deferred") is Dictionary


static func _key(item: Variant) -> String:
	if not item is Dictionary:
		return ""
	var row: Dictionary = item
	return "%s|%s" % [str(row.get("id", "")), str(row.get("detail", ""))]
