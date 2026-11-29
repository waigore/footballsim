class_name FixturesConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["fixtures"]

const ID_KEY := "C-FIX-01"
const ID_DATE := "C-FIX-02"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_duplicate_keys())
	found.append_array(_double_booked())
	return _finish(scope, found)


static func _duplicate_keys() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id, home_club_id, away_club_id, matchday, COUNT(*) AS n "
			+ "FROM league_fixture GROUP BY competition_id, home_club_id, away_club_id, matchday "
			+ "HAVING COUNT(*) > 1;"):
		found.append(breach(ID_KEY, "%s %s v %s matchday %d repeats %d times" % [
			str(row.get("competition_id", "")), str(row.get("home_club_id", "")),
			str(row.get("away_club_id", "")), int(row.get("matchday", 0)),
			int(row.get("n", 0))]))
	return found


static func _double_booked() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT kickoff, club_id, COUNT(*) AS n FROM ("
			+ "SELECT kickoff, home_club_id AS club_id FROM league_fixture "
			+ "UNION ALL SELECT kickoff, away_club_id AS club_id FROM league_fixture) "
			+ "GROUP BY kickoff, club_id HAVING COUNT(*) > 1 ORDER BY kickoff, club_id;"):
		found.append(breach(ID_DATE, "%s plays %d fixtures on %s" % [
			str(row.get("club_id", "")), int(row.get("n", 0)),
			str(row.get("kickoff", ""))]))
	return found


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/fixtures_constraints.json")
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
	return [ID_KEY, ID_DATE]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("fixtures", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "fixtures constraint breach: %s" % JSON.stringify(unique[0]))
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
