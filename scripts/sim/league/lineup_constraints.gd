class_name LineupConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["xi"]
const META_KEY := "lineup_constraint_breaches"
const CAP := 64
const WINDOW_MIN := 11

const ID_INELIGIBLE := "C-LINEUP-01"
const ID_UNAVAILABLE := "C-LINEUP-02"
const ID_KEEPER := "C-LINEUP-03"
const ID_SAVED := "C-LINEUP-04"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String, club_id: String, competition_id: String = "",
		stage: String = "", overrides: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return {"ok": false, "reason": "no_club", "scope": scope, "breaches": [], "count": 0}
	var xi := saved_xi(team)
	var found := evaluate(team, competition_id, stage, xi)
	if bool(overrides.get("check_saved", false)) \
			and not saved_matches(club_id, competition_id, stage):
		found.append(breach(ID_SAVED, "the saved XI is not the composed XI"))
	return _finish(scope, found)


static func evaluate(team: Dictionary, competition_id: String, stage: String,
		xi: Array) -> Array:
	var club_id := str(team.get("id", ""))
	var pool := _pool(team)
	var ineligible := _ineligible(club_id, competition_id, stage)
	var unavailable := SeasonAvailability.unavailable(club_id, competition_id)
	var fit := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if id != "" and not ineligible.has(id) and not unavailable.has(id):
			fit += 1
	var found: Array = []
	for p in xi:
		var id := str(p.get("id", ""))
		if id != "" and ineligible.has(id):
			found.append(breach(ID_INELIGIBLE, "%s is ineligible for %s" % [id, competition_id]))
	if fit >= WINDOW_MIN:
		for p in xi:
			var id := str(p.get("id", ""))
			if id != "" and unavailable.has(id) and not ineligible.has(id):
				found.append(breach(ID_UNAVAILABLE,
					"%s is unavailable while %d players are fit" % [id, fit]))
	var keepers_fit := _keepers_fit(pool, ineligible, unavailable)
	if keepers_fit > 0 and _keepers_in(xi) != 1:
		found.append(breach(ID_KEEPER, "the XI holds %d keepers" % _keepers_in(xi)))
	return found


static func saved_xi(team: Dictionary) -> Array:
	var club_id := str(team.get("id", ""))
	var by_id := {}
	for p in _pool(team):
		by_id[str(p.get("id", ""))] = p
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT id FROM player WHERE club_id = ? AND squad = 'starters' ORDER BY ord;",
			[club_id]):
		var id := str(row.get("id", ""))
		if by_id.has(id):
			out.append(by_id[id])
	return out


static func saved_matches(club_id: String, competition_id: String = "",
		stage: String = "") -> bool:
	var team := TeamData.get_team(club_id)
	if team.is_empty():
		return true
	var picked := _ids(StrongestXI.pick(team, competition_id, stage))
	var saved := _ids(saved_xi(team))
	if saved.size() != picked.size():
		return false
	for id in saved:
		if not picked.has(str(id)):
			return false
	return true


static func after_xi(team: Dictionary, competition_id: String, stage: String,
		_xi: Array) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "xi"}
	return _finish("xi", evaluate(team, competition_id, stage, saved_xi(team)))


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/lineup_constraints.json")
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
	return [ID_INELIGIBLE, ID_UNAVAILABLE, ID_KEEPER, ID_SAVED]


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
			assert(false, "lineup constraint breach: %s" % JSON.stringify(unique[0]))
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


static func _pool(team: Dictionary) -> Array:
	var out: Array = []
	out.append_array(team.get("starters", []))
	out.append_array(team.get("bench", []))
	return out


static func _ineligible(club_id: String, competition_id: String,
		stage: String) -> Dictionary:
	var out := {}
	for player_id in SquadList.ineligible_ids(club_id, competition_id):
		out[str(player_id)] = true
	for id in MarketRegistration.ineligible_ids(club_id, competition_id, stage):
		out[str(id)] = true
	return out


static func _keepers_fit(pool: Array, ineligible: Dictionary,
		unavailable: Dictionary) -> int:
	var count := 0
	for p in pool:
		var id := str(p.get("id", ""))
		if str(p.get("role", "")) != "GK" or id == "":
			continue
		if ineligible.has(id) or unavailable.has(id):
			continue
		count += 1
	return count


static func _keepers_in(xi: Array) -> int:
	var count := 0
	for p in xi:
		if str(p.get("role", "")) == "GK":
			count += 1
	return count


static func _ids(xi: Array) -> Dictionary:
	var out := {}
	for p in xi:
		out[str(p.get("id", ""))] = true
	return out
