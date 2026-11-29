class_name RolloverConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["rollover"]
const TRACE_KEY := ConstraintOracles.TRACE_KEY

const ID_BUMP := "C-ROLL-01"
const ID_ORDER := "C-ROLL-02"

static var assert_on_breach := true


static func scan(scope: String, ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_check_bump(ctx))
	found.append_array(_check_trace(ctx))
	return _finish(scope, found)


static func _check_bump(ctx: Dictionary) -> Array:
	var found: Array = []
	var played_index := int(ctx.get("played_index", -1))
	var index := int(ctx.get("index", -2))
	if played_index >= 0 and index != played_index + 1:
		found.append(breach(ID_BUMP, "season_index moved from %d to %d" % [played_index, index]))
	var played_label := str(ctx.get("played_label", ""))
	var label := str(ctx.get("label", ""))
	var expected := str(ctx.get("expected_label", ""))
	if played_label != "" and expected != "" and label != expected:
		found.append(breach(ID_BUMP, "season_label %s does not follow %s" % [label, played_label]))
	return found


static func _check_trace(ctx: Dictionary) -> Array:
	var trace: Variant = ctx.get("trace", null)
	if not trace is Array:
		return [breach(ID_ORDER, "the rollover wrote no step trace")]
	var rows: Array = trace
	var declared := steps()
	if rows.size() != declared.size():
		return [breach(ID_ORDER, "the trace holds %d rows for %d steps" % [rows.size(),
			declared.size()])]
	var found: Array = []
	for index in range(declared.size()):
		if str(rows[index]) != str(declared[index]):
			found.append(breach(ID_ORDER, "step %d is %s, expected %s" % [index,
				str(rows[index]), str(declared[index])]))
	return found


static func steps() -> Array:
	var out: Array = []
	var text := FileAccess.get_file_as_string("res://data/rollover_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	if not parsed is Dictionary:
		return out
	for step in (parsed as Dictionary).get("steps", []):
		out.append(str(step))
	return out


static func trace(season: LeagueSeason) -> Array:
	if season == null or season.save == null:
		return []
	var parsed: Variant = JSON.parse_string(
		str(season.save.meta.get(TRACE_KEY, "[]")))
	return parsed if parsed is Array else []


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/rollover_constraints.json")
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
	return [ID_BUMP, ID_ORDER]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("rollover", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "rollover constraint breach: %s" % JSON.stringify(unique[0]))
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
