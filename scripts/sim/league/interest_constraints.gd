class_name InterestConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["interest"]

const ID_ONE := "C-INT-01"
const ID_WATCH := "C-INT-02"
const ID_SYNC := "C-INT-03"


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	found.append_array(_one_shortlist())
	found.append_array(_followed_watch())
	found.append_array(_post_install())
	return _finish(scope, found)


static func _one_shortlist() -> Array:
	var columns: Array = []
	for row in PLDatabase.rows("SELECT name FROM pragma_table_info('league_interest');"):
		columns.append(str(row.get("name", "")))
	if columns.size() <= 1:
		return []
	return [breach(ID_ONE, "the shortlist is split across %s" % str(columns))]


static func _followed_watch() -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT f.id, f.competition_id, f.home_club_id, f.away_club_id FROM league_fixture f "
			+ "WHERE f.status <> 'played' AND f.watched <> 1 AND ("
			+ "f.home_club_id IN (SELECT club_id FROM league_interest) OR "
			+ "f.away_club_id IN (SELECT club_id FROM league_interest)) "
			+ "ORDER BY f.id;"):
		found.append(breach(ID_WATCH, "%s %s v %s is on Auto" % [
			str(row.get("competition_id", "")), str(row.get("home_club_id", "")),
			str(row.get("away_club_id", ""))]))
	return found


static func _post_install() -> Array:
	var pending := LeagueInterest.pending_installs()
	if pending == 0:
		return []
	return [breach(ID_SYNC, "%d pending install(s) landed without a re-sync" % pending)]


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/interest_constraints.json")
	var parsed: Variant = JSON.parse_string(text)
	for entry in (parsed as Dictionary).get("predicates", []):
		out["total"] = int(out["total"]) + 1
		if ((entry as Dictionary).get("tiers", []) as Array).is_empty():
			out["deferred"] = int(out["deferred"]) + 1
		else:
			out["checked"] = int(out["checked"]) + 1
	return out


static func checked_ids() -> Array:
	return [ID_ONE, ID_WATCH, ID_SYNC]


static func _finish(scope: String, found: Array) -> Dictionary:
	if not found.is_empty():
		ConstraintBreaches.record("interest", found)
	var counts := registry_counts()
	return {
		"ok": found.is_empty(), "scope": scope, "checked": int(counts["checked"]),
		"deferred": int(counts["deferred"]), "total": int(counts["total"]),
		"breaches": found, "count": found.size(),
	}
