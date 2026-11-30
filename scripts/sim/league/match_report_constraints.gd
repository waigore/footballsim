class_name MatchReportConstraints
extends RefCounted


const DEFERRED := []
const SCOPES := ["report", "clips"]
const DOMAIN := "match-report"
const CAP := ConstraintBreaches.CAP

const ID_PENALTY := "C-MATCH-01"
const ID_ASSIST := "C-MATCH-02"
const ID_SELECTION := "C-MATCH-03"
const ID_WINDOW := "C-MATCH-04"
const ID_EXTRA := "C-MATCH-05"
const ID_REPLAY := "C-MATCH-06"
const ID_EXIT := "C-MATCH-07"
const ID_AFTER := "C-MATCH-08"
const ID_SECOND_YELLOW := "C-MATCH-09"
const ID_ONE_YELLOW := "C-MATCH-10"
const ID_CLIP_COUNT := "C-MATCH-11"
const ID_CLIP_SCORE := "C-MATCH-12"
const ID_CLIP_RUNNING := "C-MATCH-13"
const ID_GOAL_COUNT := "C-MATCH-14"
const ID_TIE_ROWS := "C-MATCH-15"
const ID_TIE_WINNER := "C-MATCH-16"

static var assert_on_breach := true
static var audit_enabled := false


static func scan(scope: String) -> Dictionary:
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "clips":
		return _finish(scope, _collect_clips())
	return _finish(scope, _collect())


static func after_report() -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "report"}
	return _finish("report", _collect())


static func after_clips(fixture_id: String) -> Dictionary:
	if not audit_enabled:
		return {"ok": true, "skipped": true, "breaches": [], "count": 0, "checked": 0,
			"deferred": 0, "total": 0, "scope": "clips"}
	if fixture_id == "":
		return {"ok": true, "skipped": true, "breaches": [], "count": 0}
	return _finish("clips", MatchReportClips.breaches(fixture_id))


static func _collect_clips() -> Array:
	var found: Array = []
	for fixture_id in MatchReportClips.played_ids():
		found.append_array(MatchReportClips.breaches(str(fixture_id)))
	return found


static func _collect() -> Array:
	var found: Array = []
	found.append_array(_penalty_assists())
	found.append_array(_assist_scorer())
	found.append_array(_selection())
	found.append_array(_window())
	found.append_array(_exits())
	found.append_array(_after_exit())
	found.append_array(_second_yellow())
	found.append_array(_one_yellow())
	found.append_array(_goal_count())
	found.append_array(_tie_rows())
	found.append_array(_tie_winner())
	return found


static func _goal_count() -> Array:
	var found: Array = []
	var sql := "SELECT f.id AS fixture_id, f.home_goals, f.away_goals, "
	sql += "SUM(CASE WHEN e.club_id = f.home_club_id THEN 1 ELSE 0 END) AS home_events, "
	sql += "SUM(CASE WHEN e.club_id = f.away_club_id THEN 1 ELSE 0 END) AS away_events "
	sql += "FROM league_fixture f LEFT JOIN match_event e ON e.fixture_id = f.id "
	sql += "AND e.kind = 'goal' WHERE f.status = 'played' GROUP BY f.id LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		var fixture := str(row.get("fixture_id", ""))
		var home := int(row.get("home_goals", 0))
		var away := int(row.get("away_goals", 0))
		if int(row.get("home_events", 0)) != home:
			found.append(breach(ID_GOAL_COUNT,
				"the home score %d has %d goal events (%s)" % [home,
				int(row.get("home_events", 0)), fixture]))
		if int(row.get("away_events", 0)) != away:
			found.append(breach(ID_GOAL_COUNT,
				"the away score %d has %d goal events (%s)" % [away,
				int(row.get("away_events", 0)), fixture]))
	return found


static func _tie_rows() -> Array:
	var found: Array = []
	var sql := "SELECT f.id FROM league_fixture f "
	sql += "WHERE f.stage = ? AND f.status = 'played' AND NOT EXISTS ("
	sql += "SELECT 1 FROM match_event e WHERE e.fixture_id = f.id "
	sql += "AND e.kind <> ?) LIMIT 4000;"
	for row in PLDatabase.rows(sql, [TieReports.STAGE, CupTied.APPEARANCE]):
		found.append(breach(ID_TIE_ROWS,
			"a played tie holds no match events (%s)" % str(row.get("id", ""))))
	return found


static func _tie_winner() -> Array:
	var found: Array = []
	var sql := "SELECT id, home_club_id, away_club_id, tie_winner FROM league_fixture "
	sql += "WHERE stage = ? AND tie_winner <> '' LIMIT 4000;"
	for row in PLDatabase.rows(sql, [TieReports.STAGE]):
		var winner := str(row.get("tie_winner", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		if winner != home and winner != away:
			found.append(breach(ID_TIE_WINNER,
				"a tie winner is not one of its clubs (%s)" % str(row.get("id", ""))))
	return found


static func _second_yellow() -> Array:
	var found: Array = []
	var sql := "SELECT r.fixture_id, r.club_id, r.player_id, r.minute, "
	sql += "MIN(y.minute) AS first_yellow FROM match_event r "
	sql += "LEFT JOIN match_event y ON y.fixture_id = r.fixture_id "
	sql += "AND y.club_id = r.club_id AND y.player_id = r.player_id "
	sql += "AND y.kind = 'yellow' AND y.minute < r.minute "
	sql += "WHERE r.kind = 'red' AND r.second_yellow = 1 "
	sql += "GROUP BY r.fixture_id, r.club_id, r.player_id, r.minute LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		if row.get("first_yellow", null) == null:
			found.append(breach(ID_SECOND_YELLOW,
				"a second-yellow red at %d' has no earlier booking (%s)" % [
					int(row.get("minute", 0)), str(row.get("fixture_id", ""))]))
	return found


static func _one_yellow() -> Array:
	var found: Array = []
	var sql := "SELECT fixture_id, club_id, player_id, COUNT(*) AS n FROM match_event "
	sql += "WHERE kind = 'yellow' GROUP BY fixture_id, club_id, player_id "
	sql += "HAVING n > 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(ID_ONE_YELLOW,
			"%s has %d yellows (%s)" % [str(row.get("player_id", "")),
			int(row.get("n", 0)), str(row.get("fixture_id", ""))]))
	return found


static func _penalty_assists() -> Array:
	var found: Array = []
	var sql := "SELECT g.fixture_id, g.club_id, g.minute FROM match_event g "
	sql += "JOIN match_event a ON a.fixture_id = g.fixture_id AND a.minute = g.minute "
	sql += "AND a.club_id = g.club_id AND a.kind = 'assist' "
	sql += "WHERE g.kind = 'goal' AND g.penalty = 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(ID_PENALTY,
			"a penalty at %d' names an assist (%s)" % [int(row.get("minute", 0)),
			str(row.get("fixture_id", ""))]))
	return found


static func _assist_scorer() -> Array:
	var found: Array = []
	var sql := "SELECT a.fixture_id, a.club_id, a.player_id, a.minute FROM match_event a "
	sql += "JOIN match_event g ON g.fixture_id = a.fixture_id AND g.minute = a.minute "
	sql += "AND g.club_id = a.club_id AND g.kind = 'goal' AND g.player_id = a.player_id "
	sql += "WHERE a.kind = 'assist' LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(ID_ASSIST,
			"an assist is the scorer at %d' (%s)" % [int(row.get("minute", 0)),
			str(row.get("fixture_id", ""))]))
	return found


static func _selection() -> Array:
	var found: Array = []
	var sql := "SELECT e.fixture_id, e.player_id, e.club_id, f.home_club_id, "
	sql += "f.away_club_id, COALESCE(p.club_id, '') AS player_club "
	sql += "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id "
	sql += "WHERE e.kind <> ? LIMIT 4000;"
	for row in PLDatabase.rows(sql, [CupTied.APPEARANCE]):
		var club := str(row.get("club_id", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var player := str(row.get("player_id", ""))
		if club != home and club != away:
			found.append(breach(ID_SELECTION,
				"%s names a side that did not play (%s)" % [player, str(row.get("fixture_id", ""))]))
			continue
		if str(row.get("player_club", "")) != club:
			found.append(breach(ID_SELECTION,
				"%s does not play for %s (%s)" % [player, club, str(row.get("fixture_id", ""))]))
	return found


static func _window() -> Array:
	var found: Array = []
	var sql := "SELECT e.fixture_id, e.minute, e.kind, f.competition_id, f.stage, "
	sql += "COALESCE(f.extra_time, 0) AS xtra "
	sql += "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
	sql += "WHERE e.kind <> ? LIMIT 4000;"
	for row in PLDatabase.rows(sql, [CupTied.APPEARANCE]):
		var minute := int(row.get("minute", 0))
		var fixture := str(row.get("fixture_id", ""))
		if minute < 1 or minute > 120:
			found.append(breach(ID_WINDOW,
				"an event sits at %d' (%s)" % [minute, fixture]))
			continue
		if minute <= 90:
			continue
		var extra := int(row.get("xtra", 0)) == 1 \
			or _plays_extra_time(fixture, str(row.get("competition_id", "")),
				str(row.get("stage", "")))
		if not extra:
			found.append(breach(ID_WINDOW,
				"a minute after 90' in a match with no extra time (%s)" % fixture))
		elif str(row.get("kind", "")) not in ["goal", "assist"]:
			found.append(breach(ID_WINDOW,
				"an event that is not a goal or assist sits in extra time (%s)" % fixture))
	return found


static func _exits() -> Array:
	var found: Array = []
	var sql := "SELECT fixture_id, club_id, player_id, COUNT(DISTINCT minute) AS n "
	sql += "FROM match_event WHERE kind IN ('red', 'injury') "
	sql += "GROUP BY fixture_id, club_id, player_id HAVING n > 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(ID_EXIT,
			"%s left at more than one minute (%s)" % [str(row.get("player_id", "")),
			str(row.get("fixture_id", ""))]))
	return found


static func _after_exit() -> Array:
	var found: Array = []
	var sql := "SELECT e.fixture_id, e.kind, e.minute, e.player_id FROM match_event e "
	sql += "JOIN (SELECT fixture_id, club_id, player_id, MIN(minute) AS exit_minute "
	sql += "FROM match_event WHERE kind IN ('red', 'injury') "
	sql += "GROUP BY fixture_id, club_id, player_id) x "
	sql += "ON x.fixture_id = e.fixture_id AND x.club_id = e.club_id "
	sql += "AND x.player_id = e.player_id "
	sql += "WHERE e.kind NOT IN ('red', 'injury') AND e.kind <> ? "
	sql += "AND e.minute >= x.exit_minute LIMIT 4000;"
	for row in PLDatabase.rows(sql, [CupTied.APPEARANCE]):
		found.append(breach(ID_AFTER,
			"a %s at %d' names %s after they left (%s)" % [str(row.get("kind", "")),
			int(row.get("minute", 0)), str(row.get("player_id", "")),
			str(row.get("fixture_id", ""))]))
	return found


static func _plays_extra_time(fixture_id: String, competition_id: String,
		stage: String) -> bool:
	if stage == "":
		return false
	var parts := fixture_id.split("-")
	if parts.size() < 2:
		return false
	var tie_index := int(parts[parts.size() - 2])
	var row := PLDatabase.row(
		"SELECT extra_time FROM cup_tie WHERE competition_id = ? AND round_id = ? "
		+ "AND tie_index = ?;", [competition_id, stage, tie_index])
	return int(row.get("extra_time", 0)) == 1


static func breach(id: String, detail: String) -> Dictionary:
	return {"id": id, "detail": detail}


static func deferred() -> Array:
	return DEFERRED.duplicate()


static func checked_ids() -> Array:
	return [ID_PENALTY, ID_ASSIST, ID_SELECTION, ID_WINDOW, ID_EXTRA, ID_REPLAY,
		ID_EXIT, ID_AFTER, ID_SECOND_YELLOW, ID_ONE_YELLOW, ID_CLIP_COUNT, ID_CLIP_SCORE,
		ID_CLIP_RUNNING, ID_GOAL_COUNT, ID_TIE_ROWS, ID_TIE_WINNER]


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


static func breaches() -> Array:
	return ConstraintBreaches.breaches_for(DOMAIN)


static func clear() -> void:
	ConstraintBreaches.clear_domain(DOMAIN)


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
	ConstraintBreaches.record(DOMAIN, found)
