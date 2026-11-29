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
	return _finish("settle", _settle_breaches())


static func after_boundary() -> Dictionary:
	if not audit_enabled:
		return _skipped("boundary")
	return _finish("boundary", _boundary_breaches())


static func after_yellow() -> Dictionary:
	if not audit_enabled:
		return _skipped("yellow")
	return _finish("yellow", _yellow_breaches())


static func _skipped(scope: String) -> Dictionary:
	return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
		"deferred": 0, "total": 0, "scope": scope}


static func _collect(scope: String, club_id: String) -> Array:
	match scope:
		"ban":
			return _ban_breaches(club_id)
		"injury":
			return _injury_breaches(club_id)
		"out":
			return _out_breaches(club_id)
		"settle":
			return _settle_breaches()
		"boundary":
			return _boundary_breaches()
		"yellow":
			return _yellow_breaches()
	return []


static func _ban_breaches(club_id: String) -> Array:
	var found: Array = []
	var rows := _rows(club_id)
	var actual := {}
	for row in rows:
		if str(row.get("kind", "")) != KIND_SUSPENSION:
			continue
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not _known_competition(competition):
			found.append(breach(ID_SCOPED_BAN,
				"%s's ban names no known competition (%s)" % [player_id, competition]))
			continue
		if not _unavailable(club, competition, actual).has(player_id):
			found.append(breach(ID_SCOPED_BAN,
				"%s's %s ban does not apply in %s" % [player_id, competition, competition]))
		for other in _competition_ids():
			if str(other) == competition:
				continue
			if not _unavailable(club, str(other), actual).has(player_id):
				continue
			if _covered_rows(rows, player_id, str(other)):
				continue
			found.append(breach(ID_SCOPED_BAN,
				"%s's %s ban leaks into %s" % [player_id, competition, str(other)]))
	return found


static func _injury_breaches(club_id: String) -> Array:
	var found: Array = []
	var actual := {}
	for row in _rows(club_id):
		if str(row.get("kind", "")) != KIND_INJURY:
			continue
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var competition := str(row.get("competition_id", ""))
		if competition != "":
			found.append(breach(ID_BODY_INJURY,
				"%s's injury is scoped to %s, not the body" % [player_id, competition]))
		if int(row.get("days_left", 0)) <= 0:
			found.append(breach(ID_BODY_INJURY,
				"%s's injury has no days left but is still listed" % player_id))
		for other in _competition_ids():
			if _unavailable(club, str(other), actual).has(player_id):
				continue
			found.append(breach(ID_BODY_INJURY,
				"%s's injury does not apply in %s" % [player_id, str(other)]))
			break
	return found


static func _out_breaches(club_id: String) -> Array:
	var found: Array = []
	if club_id == "":
		return found
	var club := PLDatabase.row("SELECT competition_id FROM club WHERE id = ?;", [club_id])
	var competition := str(club.get("competition_id", ""))
	if competition == "":
		return found
	var expected := {}
	for row in _rows(club_id):
		var kind := str(row.get("kind", ""))
		var row_competition := str(row.get("competition_id", ""))
		if kind != KIND_INJURY and not (kind == KIND_SUSPENSION and row_competition == competition):
			continue
		expected["%s|%s|%s" % [str(row.get("player_id", "")), str(row.get("kind", "")),
			str(row.get("competition_id", ""))]] = true
	var listed := {}
	for absence in SeasonAvailability.absences(club_id, competition):
		var key := "%s|%s|%s" % [str(absence.get("player_id", "")),
			str(absence.get("kind", "")), str(absence.get("competition_id", ""))]
		if not expected.has(key):
			found.append(breach(ID_OUT_LIST,
				"%s lists %s as out for %s but no row applies"
				% [club_id, str(absence.get("player_id", "")), competition]))
		listed[key] = true
	for key in expected:
		if listed.has(key):
			continue
		found.append(breach(ID_OUT_LIST,
			"%s omits an applicable %s absence (%s)" % [club_id, competition, str(key)]))
	return found


static func _settle_breaches() -> Array:
	var found: Array = []
	for row in _rows(""):
		var player_id := str(row.get("player_id", ""))
		var club := str(row.get("club_id", ""))
		var kind := str(row.get("kind", ""))
		var competition := str(row.get("competition_id", ""))
		var days := int(row.get("days_left", 0))
		var matches := int(row.get("matches_left", 0))
		if player_id == "" or club == "":
			found.append(breach(ID_SETTLE, "an absence row has no player or club"))
			continue
		if PLDatabase.row("SELECT 1 AS n FROM player WHERE id = ?;", [player_id]).is_empty():
			found.append(breach(ID_SETTLE, "%s is not a player" % player_id))
		if PLDatabase.row("SELECT 1 AS n FROM club WHERE id = ?;", [club]).is_empty():
			found.append(breach(ID_SETTLE, "%s is not a club" % club))
		if kind == KIND_INJURY:
			if competition != "":
				found.append(breach(ID_SETTLE,
					"%s's injury is scoped to %s" % [player_id, competition]))
			if matches != 0 or days <= 0:
				found.append(breach(ID_SETTLE,
					"%s's injury is not a positive day count with no matches (%d/%d)"
					% [player_id, days, matches]))
		elif kind == KIND_SUSPENSION:
			if not _known_competition(competition):
				found.append(breach(ID_SETTLE,
					"%s's suspension names no known competition (%s)" % [player_id, competition]))
			if matches <= 0 or days != 0:
				found.append(breach(ID_SETTLE,
					"%s's suspension is not a positive match count with no days (%d/%d)"
					% [player_id, matches, days]))
		else:
			found.append(breach(ID_SETTLE, "%s's absence kind %s is unknown" % [player_id, kind]))
	for row in PLDatabase.rows("SELECT * FROM league_discipline;"):
		var player_id := str(row.get("player_id", ""))
		var competition := str(row.get("competition_id", ""))
		if not _known_competition(competition):
			found.append(breach(ID_SETTLE,
				"%s's yellow tally names no known competition (%s)" % [player_id, competition]))
		if int(row.get("yellows", 0)) < 0 or int(row.get("yellow_mark", 0)) < 0:
			found.append(breach(ID_SETTLE, "%s's yellow tally is negative" % player_id))
	return found


static func _boundary_breaches() -> Array:
	var found: Array = []
	var injuries := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM league_absence WHERE kind = ?;", [KIND_INJURY])
	var hurt := int(injuries.get("n", 0))
	if hurt > 0:
		found.append(breach(ID_BOUNDARY, "%d injury row(s) survived the boundary" % hurt))
	var discipline := PLDatabase.row("SELECT COUNT(*) AS n FROM league_discipline;")
	var marks := int(discipline.get("n", 0))
	if marks > 0:
		found.append(breach(ID_BOUNDARY, "%d discipline row(s) survived the boundary" % marks))
	for row in PLDatabase.rows(
			"SELECT * FROM league_absence WHERE kind = ?;", [KIND_SUSPENSION]):
		var player_id := str(row.get("player_id", ""))
		var competition := str(row.get("competition_id", ""))
		if int(row.get("matches_left", 0)) <= 0:
			found.append(breach(ID_BOUNDARY,
				"%s's surviving suspension has no matches left" % player_id))
		if not _known_competition(competition):
			found.append(breach(ID_BOUNDARY,
				"%s's surviving suspension names no known competition (%s)"
				% [player_id, competition]))
	return found


static func _yellow_breaches() -> Array:
	return AvailabilityYellow.breaches()


static func _rows(club_id: String = "") -> Array:
	var sql := "SELECT * FROM league_absence"
	var bindings: Array = []
	if club_id != "":
		sql += " WHERE club_id = ?"
		bindings.append(club_id)
	return PLDatabase.rows(sql + " ORDER BY club_id, player_id, competition_id;", bindings)


static func _covered_rows(rows: Array, player_id: String, competition_id: String) -> bool:
	for row in rows:
		if str(row.get("player_id", "")) != player_id:
			continue
		if str(row.get("kind", "")) == KIND_INJURY:
			return true
		if str(row.get("kind", "")) == KIND_SUSPENSION \
				and str(row.get("competition_id", "")) == competition_id:
			return true
	return false


static func _competition_ids() -> Array:
	var out: Array = []
	for row in PLRepository.shared().competitions():
		var cid := str(row.get("id", ""))
		if cid != "" and not out.has(cid):
			out.append(cid)
	if out.is_empty():
		out.append_array(LeagueTiers.order())
		out.append_array(LeagueUefa.IDS)
	return out


static func _known_competition(competition_id: String) -> bool:
	if competition_id == "":
		return false
	return not PLRepository.shared().competition(competition_id).is_empty()


static func _unavailable(club_id: String, competition_id: String,
		cache: Dictionary) -> Dictionary:
	var key := "%s|%s" % [club_id, competition_id]
	if not cache.has(key):
		cache[key] = SeasonAvailability.unavailable(club_id, competition_id)
	return cache[key]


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
