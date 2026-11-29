class_name MatchReportConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["clips"]
const META_KEY := "match_report_constraint_breaches"
const CAP := 64

const ID_CLIP_EVENTS := "C-MATCH-01"
const ID_CLIP_SCORE := "C-MATCH-02"
const ID_RUNNING := "C-MATCH-03"

static var assert_on_breach := false
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var found: Array = []
	for fixture_id in _played_ids():
		found.append_array(fixture_breaches(str(fixture_id)))
	return _finish(scope, found)


static func after_clips(fixture_id: String) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "clips"}
	if fixture_id == "":
		return {"ok": true, "skipped": true, "breaches": [], "count": 0}
	return _finish("clips", fixture_breaches(fixture_id))


static func fixture_breaches(fixture_id: String) -> Array:
	var fixture := PLDatabase.row(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, status "
		+ "FROM league_fixture WHERE id = ?;", [fixture_id])
	if fixture.is_empty() or str(fixture.get("status", "")) != "played":
		return []
	return evaluate(events_of(fixture_id), clips_of(fixture_id),
		str(fixture.get("home_club_id", "")), str(fixture.get("away_club_id", "")),
		int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)))


static func evaluate(events: Array, clips: Array, home: String, away: String,
		home_goals: int, away_goals: int) -> Array:
	var goals := 0
	for event in events:
		if str((event as Dictionary).get("kind", "")) == "goal":
			goals += 1
	var found: Array = []
	if clips.size() != goals:
		found.append(breach(ID_CLIP_EVENTS,
			"%d clips for %d goal events" % [clips.size(), goals]))
	if clips.size() != home_goals + away_goals:
		found.append(breach(ID_CLIP_SCORE,
			"%d clips for a %d-%d score" % [clips.size(), home_goals, away_goals]))
	var score := [0, 0]
	var last_minute := -1
	for row in clips:
		var minute := int((row as Dictionary).get("minute", 0))
		if minute < last_minute:
			found.append(breach(ID_CLIP_EVENTS, "the clips are not in minute order"))
		last_minute = minute
		var club := str((row as Dictionary).get("club_id", ""))
		if club == home:
			score[0] += 1
		elif club == away:
			score[1] += 1
		else:
			found.append(breach(ID_CLIP_EVENTS, "a clip names %s, neither side" % club))
	if int(score[0]) != home_goals or int(score[1]) != away_goals:
		found.append(breach(ID_RUNNING,
			"the clips run to %d-%d, the score is %d-%d" % [
				int(score[0]), int(score[1]), home_goals, away_goals]))
	return found


static func events_of(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT fixture_id, minute, kind, player_id, club_id FROM match_event "
		+ "WHERE fixture_id = ? AND kind <> ? ORDER BY minute, id;",
		[fixture_id, CupTied.APPEARANCE])


static func clips_of(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT fixture_id, goal_index, minute, club_id FROM goal_highlight "
		+ "WHERE fixture_id = ? ORDER BY goal_index;", [fixture_id])


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func registry_counts() -> Dictionary:
	var out := {"total": 0, "checked": 0, "deferred": 0}
	var text := FileAccess.get_file_as_string("res://data/match_report_constraints.json")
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
	return [ID_CLIP_EVENTS, ID_CLIP_SCORE, ID_RUNNING]


static func breaches() -> Array:
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [META_KEY])
	if row.is_empty():
		return []
	var parsed: Variant = JSON.parse_string(str(row.get("value", "[]")))
	return parsed if parsed is Array else []


static func clear() -> void:
	PLDatabase.execute("DELETE FROM save_meta WHERE key = ?;", [META_KEY])


static func _played_ids() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT f.id AS id FROM league_fixture f WHERE f.status = 'played' "
			+ "AND (EXISTS (SELECT 1 FROM match_event e WHERE e.fixture_id = f.id "
			+ "AND e.kind <> 'appearance') OR EXISTS (SELECT 1 FROM goal_highlight g "
			+ "WHERE g.fixture_id = f.id)) ORDER BY f.id;"):
		out.append(str(row.get("id", "")))
	return out


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := _unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match report constraint breach: %s" % JSON.stringify(unique[0]))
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
