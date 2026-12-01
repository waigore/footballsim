class_name InterestConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["interest"]

const ID_ONE := "C-INT-01"
const ID_WATCH := "C-INT-02"
const ID_SYNC := "C-INT-03"

static var assert_on_breach := false


static func scan(scope: String, _ctx: Dictionary = {}) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if PLDatabase.get_db() == null:
		return _finish(scope, [])
	var found: Array = []
	found.append_array(_one_shortlist())
	found.append_array(_followed_watch())
	found.append_array(_post_install())
	return _finish(scope, found)


static func _one_shortlist() -> Array:
	var columns: Array = []
	for row in PLDatabase.rows("SELECT name FROM pragma_table_info('league_interest');"):
		columns.append(str(row.get("name", "")))
	if columns.is_empty():
		return []
	if columns.size() == 1 and str(columns[0]) == "club_id":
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
	return ConstraintRegistry.counts("interest")


static func checked_ids() -> Array:
	return [ID_ONE, ID_WATCH, ID_SYNC]


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		ConstraintBreaches.record("interest", unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "interest constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return ConstraintRegistry.report(scope, unique, counts)


static func _unique(found: Array) -> Array:
	return ConstraintBreaches.unique(found)