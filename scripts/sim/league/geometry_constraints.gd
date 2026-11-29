class_name SeasonGeometryConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["league", "europe", "pyramid", "cup"]
const META_KEY := "season_geometry_constraint_breaches"
const CAP := 64

const ID_MEMBERSHIP := "C-GEOM-01"
const ID_EUROPE := "C-GEOM-02"
const ID_DEEPEST := "C-GEOM-03"
const ID_BALANCE := "C-GEOM-04"
const ID_CUP := "C-GEOM-05"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, _collect(scope))


static func after_geometry() -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "world"}
	var found: Array = []
	for scope in SCOPES:
		found.append_array(_collect(str(scope)))
	return _finish("world", found)


static func _collect(scope: String) -> Array:
	match scope:
		"league":
			return _league_breaches()
		"europe":
			return _europe_breaches()
		"pyramid":
			return _balance_breaches()
		"cup":
			return _cup_breaches()
	return []


static func _league_breaches() -> Array:
	var found: Array = []
	for cid in active_leagues():
		var want := int(LeagueRules.read(str(cid)).get("clubs", 0))
		if want <= 0:
			continue
		var have := clubs_in(str(cid))
		if have != want:
			found.append(breach(ID_MEMBERSHIP,
				"%s holds %d clubs but the rules say %d" % [str(cid), have, want]))
	var known := {}
	for cid in LeagueTiers.order():
		known[str(cid)] = true
	for row in PLDatabase.rows("SELECT id, competition_id FROM club WHERE stub = 0;"):
		var comp := str(row.get("competition_id", ""))
		if not known.has(comp):
			found.append(breach(ID_DEEPEST,
				"%s sits in %s, outside every league tier" % [str(row.get("id", "")), comp]))
	return found


static func _europe_breaches() -> Array:
	var found: Array = []
	var ids := "'" + "', '".join(PackedStringArray(LeagueUefa.IDS)) + "'"
	for row in PLDatabase.rows(
			"SELECT member_id, COUNT(*) AS n FROM competition_member "
			+ "WHERE member_kind = 'club' AND competition_id IN (" + ids + ") "
			+ "AND role NOT LIKE 'drop:%' GROUP BY member_id HAVING n > 1;"):
		found.append(breach(ID_EUROPE,
			"%s holds %d live European entries" % [str(row.get("member_id", "")),
			int(row.get("n", 0))]))
	return found


static func _balance_breaches() -> Array:
	var found: Array = []
	for pair in LeagueTiers.pairs(active_leagues()):
		var top := str((pair as Array)[0])
		var bottom := str((pair as Array)[1])
		var lower := LeagueRules.read(bottom)
		if str(lower.get("playoff_format", "")) == "":
			continue
		var up := int(lower.get("promotion_places", 0)) + 1
		var down := int(LeagueRules.read(top).get("relegation_places", 0))
		if up != down:
			found.append(breach(ID_BALANCE,
				"%s promotes %d but %s relegates %d" % [bottom, up, top, down]))
	return found


static func _cup_breaches() -> Array:
	var found: Array = []
	for row in PLRepository.shared().cups():
		var cid := str(row.get("id", ""))
		var rules: Variant = (row as Dictionary).get("rules", {})
		if not (rules is Dictionary):
			continue
		var entrants: Dictionary = (rules as Dictionary).get("entrants", {})
		var rounds := _cup_rounds(cid)
		if rounds.is_empty():
			continue
		var seen := {}
		for rnd in rounds.keys():
			for club in (rounds[rnd] as Array):
				var key := str(club)
				if seen.has(key):
					found.append(breach(ID_CUP,
						"%s enters %s twice (%s and %s)" % [key, cid, str(seen[key]), str(rnd)]))
					continue
				seen[key] = str(rnd)
		for rnd in entrants.keys():
			var want := int((entrants as Dictionary)[rnd])
			if want <= 0:
				continue
			var have := (rounds.get(str(rnd), []) as Array).size()
			if have != want:
				found.append(breach(ID_CUP,
					"%s %s holds %d clubs but the rules say %d" % [cid, str(rnd), have, want]))
		for club in seen.keys():
			if PLDatabase.row("SELECT 1 AS n FROM club WHERE id = ?;", [str(club)]).is_empty():
				found.append(breach(ID_CUP, "%s enters %s but is not a club" % [str(club), cid]))
	return found


static func _cup_rounds(competition_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT role, member_id FROM competition_member "
			+ "WHERE competition_id = ? AND member_kind = 'club' ORDER BY role, member_id;",
			[competition_id]):
		var role := str(row.get("role", ""))
		if role == "" or role.begins_with("drop:"):
			continue
		var cell: Variant = out.get(role, [])
		var list: Array = cell if cell is Array else []
		list.append(str(row.get("member_id", "")))
		out[role] = list
	return out


static func active_leagues() -> Array:
	var out: Array = []
	var known := LeagueTiers.order()
	for row in PLDatabase.rows(
			"SELECT competition_id FROM save_competition WHERE active = 1 "
			+ "ORDER BY position, competition_id;"):
		var cid := str(row.get("competition_id", ""))
		if known.has(cid) and not out.has(cid):
			out.append(cid)
	if not out.is_empty():
		return out
	for cid in known:
		if clubs_in(str(cid)) > 0:
			out.append(str(cid))
	return out


static func clubs_in(competition_id: String) -> int:
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id]).get("n", 0))


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/season_geometry_constraints.json")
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
	return [ID_MEMBERSHIP, ID_EUROPE, ID_DEEPEST, ID_BALANCE, ID_CUP]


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
			assert(false, "season geometry constraint breach: %s" % JSON.stringify(unique[0]))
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
