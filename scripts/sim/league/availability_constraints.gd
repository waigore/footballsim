class_name AvailabilityConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["ban", "injury", "out", "settle", "boundary", "yellow"]
const WORLD_SCOPES := ["settle", "boundary", "yellow"]
const META_KEY := "availability_constraint_breaches"
const CAP := 64

const KIND_INJURY := "injury"
const KIND_SUSPENSION := "suspension"

const ID_SCOPED_BAN := "C-AVAIL-01"
const ID_BODY_INJURY := "C-AVAIL-02"
const ID_OUT_LIST := "C-AVAIL-03"
const ID_SETTLE := "C-AVAIL-04"
const ID_BOUNDARY := "C-AVAIL-05"
const ID_LEAGUE_ONLY := "C-AVAIL-06"
const ID_LEAGUE_LENGTH := "C-AVAIL-07"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, club_id: String = "") -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if WORLD_SCOPES.has(scope):
		return _finish(scope, _collect(scope, ""))
	if club_id != "":
		if TeamData.get_team(club_id).is_empty():
			return {"ok": false, "reason": "no_club", "scope": scope, "breaches": [], "count": 0}
		return _finish(scope, _collect(scope, club_id))
	var found: Array = []
	for id in TeamData.team_ids():
		found.append_array(_collect(scope, str(id)))
	return _finish(scope, found)


static func after_settle() -> Dictionary:
	if not audit_enabled:
		return _skipped("settle")
	return _finish("settle", _collect("settle", ""))


static func after_boundary() -> Dictionary:
	if not audit_enabled:
		return _skipped("boundary")
	return _finish("boundary", _collect("boundary", ""))


static func after_yellow() -> Dictionary:
	if not audit_enabled:
		return _skipped("yellow")
	return _finish("yellow", _collect("yellow", ""))


static func _skipped(scope: String) -> Dictionary:
	return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
		"deferred": 0, "total": 0, "scope": scope}


static func _collect(scope: String, club_id: String) -> Array:
	return AvailabilityConstraintScopes.collect(scope, club_id)


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/availability_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return out
	for entry in (parsed as Dictionary).get("predicates", []):
		if not entry is Dictionary:
			continue
		out["total"] = int(out["total"]) + 1
		if ((entry as Dictionary).get("tiers", []) as Array).is_empty():
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	return out


static func checked_ids() -> Array:
	return [ID_SCOPED_BAN, ID_BODY_INJURY, ID_OUT_LIST, ID_SETTLE, ID_BOUNDARY,
		ID_LEAGUE_ONLY, ID_LEAGUE_LENGTH]


static func breaches() -> Array:
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [META_KEY])
	if row.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(str(row.get("value", "[]")))
	return parsed if parsed is Array else []


static func clear() -> void:
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [META_KEY])


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "availability constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return {
		"ok": unique.is_empty(), "scope": scope, "checked": int(counts["checked"]),
		"deferred": int(counts["deferred"]), "total": int(counts["total"]),
		"breaches": unique, "count": unique.size(),
	}


static func _unique(found: Array) -> Array:
	var out: Array = []
	var seen := {}
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if seen.has(key):
			continue
		seen[key] = true
		out.append(item)
	return out


static func _record(found: Array) -> void:
	var kept := breaches()
	var known := {}
	for item in kept:
		known["%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]] = true
	for item in found:
		var key := "%s|%s" % [str(item.get("id", "")), str(item.get("detail", ""))]
		if known.has(key):
			continue
		known[key] = true
		kept.append({"id": str(item.get("id", "")), "detail": str(item.get("detail", ""))})
	while kept.size() > CAP:
		kept.pop_front()
	PLDatabase.execute("INSERT OR REPLACE INTO save_meta (key, value) VALUES (?, ?);",
		[META_KEY, JSON.stringify(kept)])
