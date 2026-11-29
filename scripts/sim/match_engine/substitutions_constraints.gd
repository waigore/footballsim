class_name SubstitutionsConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["kickoff", "full_time", "et_start"]

const ID_BENCH := "C-SUB-01"
const ID_CHANGES := "C-SUB-02"
const ID_WINDOWS := "C-SUB-03"
const ID_INJURY := "C-SUB-04"
const ID_EXTRA := "C-SUB-05"

static var assert_on_breach := true


static func state_of(team: Dictionary, rules: Dictionary, extra: Dictionary = {}) -> Dictionary:
	var changes := int(rules.get("changes", 5))
	var stoppages := int(rules.get("stoppages", 3))
	var sub_limit := int(team.get("sub_limit", changes))
	var window_limit := int(team.get("window_limit", stoppages))
	var data: Variant = team.get("data", {})
	var starters: Variant = (data as Dictionary).get("starters", []) if data is Dictionary else []
	var state := {
		"named": int(rules.get("named", 0)),
		"changes": changes,
		"stoppages": stoppages,
		"bench_named": int(team.get("bench_named", 0)),
		"subs_made": int(team.get("subs_made", 0)),
		"sub_limit": sub_limit,
		"subs_left": int(team.get("subs_left", sub_limit)),
		"windows_used": int(team.get("windows_used", 0)),
		"window_limit": window_limit,
		"extra_time": bool(rules.get("extra_time", false)),
		"et_extra_sub": bool(rules.get("et_extra_sub", false)),
		"et_extra_opportunity": bool(rules.get("et_extra_opportunity", false)),
		"et_grant_changes": maxi(sub_limit - changes, 0),
		"et_grant_windows": maxi(window_limit - stoppages, 0),
		"injuries": 0,
		"injury_subs": 0,
		"players_on": len(starters) if starters is Array else 0,
		"emergency_gk_window": false,
		"concussion_extra": false,
	}
	for key in extra:
		state[key] = extra[key]
	return state


static func audit(scope: String, state: Dictionary) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_bench(state))
	found.append_array(_changes(state))
	found.append_array(_windows(state))
	found.append_array(_injury(state))
	found.append_array(_extra(state))
	return _finish(scope, found)


static func _bench(state: Dictionary) -> Array:
	var found: Array = []
	var named := int(state.get("named", 0))
	var bench := int(state.get("bench_named", 0))
	if bench < 0:
		found.append(breach(ID_BENCH, "the named bench is negative"))
	elif named > 0 and bench > named:
		found.append(breach(ID_BENCH, "the named bench holds %d, cap %d" % [bench, named]))
	return found


static func _changes(state: Dictionary) -> Array:
	var found: Array = []
	var made := int(state.get("subs_made", 0))
	var limit := int(state.get("sub_limit", 0))
	var grant := int(state.get("et_grant_changes", 0))
	if int(state.get("subs_left", 0)) < 0:
		found.append(breach(ID_CHANGES, "subs_left is negative"))
	if made > limit:
		found.append(breach(ID_CHANGES, "%d changes were used against a limit of %d" % [
			made, limit]))
	if limit > int(state.get("changes", 0)) + grant:
		found.append(breach(ID_CHANGES, "the change limit %d exceeds the grant" % limit))
	return found


static func _windows(state: Dictionary) -> Array:
	var found: Array = []
	var used := int(state.get("windows_used", 0))
	var limit := int(state.get("window_limit", 0))
	var grant := int(state.get("et_grant_windows", 0))
	if used > limit:
		found.append(breach(ID_WINDOWS, "%d windows were used against a limit of %d" % [
			used, limit]))
	if limit > int(state.get("stoppages", 0)) + grant:
		found.append(breach(ID_WINDOWS, "the window limit %d exceeds the grant" % limit))
	if bool(state.get("double_window_at_stoppage", false)):
		found.append(breach(ID_WINDOWS, "two changes at one stoppage spent two windows"))
	if bool(state.get("break_spent_window", false)):
		found.append(breach(ID_WINDOWS, "a half-time or extra-time break spent a window"))
	return found


static func _injury(state: Dictionary) -> Array:
	var found: Array = []
	var injured := int(state.get("injuries", 0))
	var replaced := int(state.get("injury_subs", 0))
	var exhausted := int(state.get("subs_left", 0)) <= 0 \
		or int(state.get("windows_used", 0)) >= int(state.get("window_limit", 0))
	if exhausted and injured > replaced and int(state.get("players_on", 11)) >= 11:
		found.append(breach(ID_INJURY,
			"an injured player stayed on with no change or window left"))
	return found


static func _extra(state: Dictionary) -> Array:
	var found: Array = []
	var extra_time := bool(state.get("extra_time", false))
	var grant_changes := int(state.get("et_grant_changes", 0))
	var grant_windows := int(state.get("et_grant_windows", 0))
	if not extra_time and (grant_changes > 0 or grant_windows > 0):
		found.append(breach(ID_EXTRA, "an extra-time grant landed before extra time began"))
	if extra_time:
		if grant_changes > (1 if bool(state.get("et_extra_sub", false)) else 0):
			found.append(breach(ID_EXTRA, "the extra-time change grant exceeds the block"))
		if grant_windows > (1 if bool(state.get("et_extra_opportunity", false)) else 0):
			found.append(breach(ID_EXTRA, "the extra-time window grant exceeds the block"))
	if bool(state.get("emergency_gk_window", false)):
		found.append(breach(ID_EXTRA, "the emergency keeper spent a window"))
	if bool(state.get("concussion_extra", false)):
		found.append(breach(ID_EXTRA, "a concussion granted an extra change"))
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/substitutions_constraints.json")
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
	return [ID_BENCH, ID_CHANGES, ID_WINDOWS, ID_INJURY, ID_EXTRA]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("substitutions", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "substitutions constraint breach: %s" % JSON.stringify(unique[0]))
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
