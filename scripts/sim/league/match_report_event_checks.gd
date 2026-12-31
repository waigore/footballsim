class_name MatchReportEventChecks
extends RefCounted


static func collect() -> Array:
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
	found.append_array(_own_goal())
	found.append_array(_own_goal_persisted())
	found.append_array(_summary_only())
	return found


static func _own_goal() -> Array:
	var found: Array = []
	var sql := "SELECT e.id, e.fixture_id, e.player_id, e.club_id, e.kind, e.own_goal, "
	sql += "e.penalty, e.minute, f.home_club_id, f.away_club_id, "
	sql += "COALESCE(p.club_id, '') AS player_club, COALESCE(p.role, '') AS player_role "
	sql += "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id "
	sql += "WHERE e.kind = 'goal' AND e.own_goal = 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append_array(_own_goal_row(row))
	return found


static func _own_goal_row(row: Dictionary) -> Array:
	var found: Array = []
	var fixture := str(row.get("fixture_id", ""))
	var club := str(row.get("club_id", ""))
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	if club != home and club != away:
		return [breach(MatchReportConstraints.ID_OWN_GOAL,
			"an own-goal row names a side that did not play (%s)" % fixture)]
	if int(row.get("penalty", 0)) == 1:
		found.append(breach(MatchReportConstraints.ID_OWN_GOAL,
			"an own-goal row is also a penalty (%s)" % fixture))
	var conceding := away if club == home else home
	if str(row.get("player_club", "")) != conceding:
		found.append(breach(MatchReportConstraints.ID_OWN_GOAL,
			"%s does not play for the conceding side (%s)" % [
			str(row.get("player_id", "")), fixture]))
	elif not MatchEvents.OWN_GOAL_ROLE_SHARE.has(str(row.get("player_role", ""))):
		found.append(breach(MatchReportConstraints.ID_OWN_GOAL,
			"an own-goal tag names a %s, not a defender (%s)" % [
			str(row.get("player_role", "")), fixture]))
	var helper := PLDatabase.row(
		"SELECT player_id FROM match_event WHERE fixture_id = ? AND minute = ? "
		+ "AND club_id = ? AND kind = 'assist' LIMIT 1;",
		[fixture, int(row.get("minute", 0)), club])
	if not helper.is_empty():
		found.append_array(_own_goal_assist(fixture, club, conceding,
			str(row.get("player_id", "")), str(helper.get("player_id", ""))))
	return found


static func _own_goal_assist(fixture: String, club: String, conceding: String,
		defender: String, helper: String) -> Array:
	if helper == defender:
		return [breach(MatchReportConstraints.ID_OWN_GOAL,
			"an own-goal assist is the tagged defender (%s)" % fixture)]
	var row := PLDatabase.row("SELECT club_id, role FROM player WHERE id = ?;", [helper])
	if str(row.get("club_id", "")) == club:
		return []
	if str(row.get("club_id", "")) == conceding:
		return [breach(MatchReportConstraints.ID_OWN_GOAL,
			"an own-goal assist belongs to the conceding side (%s)" % fixture)]
	return []


static func _own_goal_persisted() -> Array:
	var found: Array = []
	var sql := "SELECT e.fixture_id, e.minute, e.player_id, e.club_id, e.penalty, "
	sql += "f.home_club_id, f.away_club_id, f.competition_id, "
	sql += "COALESCE(p.club_id, '') AS player_club "
	sql += "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id "
	sql += "WHERE e.kind = 'goal' AND e.own_goal = 1 LIMIT 4000;"
	var rows := PLDatabase.rows(sql)
	var totals := _defender_goals(rows)
	var open_goals := _defender_open_goals(rows)
	var assists := _assist_by_slot(rows)
	for row in rows:
		var fixture := str(row.get("fixture_id", ""))
		var club := str(row.get("club_id", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var player := str(row.get("player_id", ""))
		if club != home and club != away:
			found.append(breach(MatchReportConstraints.ID_OWN_GOAL_ROW,
				"a stored own goal sits under a side that did not play (%s)" % fixture))
			continue
		if int(row.get("penalty", 0)) == 1:
			found.append(breach(MatchReportConstraints.ID_OWN_GOAL_ROW,
				"a stored own goal is also a penalty (%s)" % fixture))
		var conceding := away if club == home else home
		if str(row.get("player_club", "")) != conceding:
			found.append(breach(MatchReportConstraints.ID_OWN_GOAL_ROW,
				"a stored own goal names a player off the conceding side (%s)" % fixture))
			continue
		var comp := str(row.get("competition_id", ""))
		var key := _slot_key(player, conceding, comp)
		var goals := int(totals.get(key, 0))
		var open := int(open_goals.get(key, 0))
		if goals != open:
			found.append(breach(MatchReportConstraints.ID_OWN_GOAL_ROW,
				"a stored own goal reached the defender's goals tally (%s)" % fixture))
		var slot := _slot_key(fixture, str(int(row.get("minute", 0))), club)
		var helper := str(assists.get(slot, ""))
		if helper != "" and helper == player:
			found.append(breach(MatchReportConstraints.ID_OWN_GOAL_ROW,
				"a stored own goal's assist is the defender (%s)" % fixture))
	return found


static func _slot_key(first: String, second: String, third: String) -> String:
	return first + "\u001f" + second + "\u001f" + third


static func _row_ids(rows: Array, column: String) -> Array:
	var out: Array = []
	for row in rows:
		var value := str(row.get(column, ""))
		if value != "" and not out.has(value):
			out.append(value)
	return out


static func _defender_goals(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	var players := _row_ids(rows, "player_id")
	if players.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT player_id, club_id, competition_id, "
			+ "COALESCE(SUM(CASE WHEN goals > COALESCE(summary_goals, 0) "
			+ "THEN goals - COALESCE(summary_goals, 0) ELSE 0 END), 0) AS goals "
			+ "FROM league_player_stat WHERE", "player_id", players,
			" GROUP BY player_id, club_id, competition_id"):
		out[_slot_key(str(row["player_id"]), str(row["club_id"]),
			str(row["competition_id"]))] = int(row["goals"])
	return out


static func _defender_open_goals(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	var players := _row_ids(rows, "player_id")
	if players.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT e.player_id, e.club_id, f.competition_id, COUNT(*) AS n FROM match_event e "
			+ "JOIN league_fixture f ON f.id = e.fixture_id WHERE", "e.player_id", players,
			" AND e.kind = 'goal' AND e.own_goal = 0 "
			+ "GROUP BY e.player_id, e.club_id, f.competition_id"):
		out[_slot_key(str(row["player_id"]), str(row["club_id"]),
			str(row["competition_id"]))] = int(row["n"])
	return out


static func _assist_by_slot(rows: Array) -> Dictionary:
	var out: Dictionary = {}
	var fixtures := _row_ids(rows, "fixture_id")
	if fixtures.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT fixture_id, minute, club_id, player_id FROM match_event WHERE",
			"fixture_id", fixtures, " AND kind = 'assist'"):
		var key := _slot_key(str(row["fixture_id"]), str(int(row["minute"])),
			str(row["club_id"]))
		if not out.has(key):
			out[key] = str(row["player_id"])
	return out


static func _goal_count() -> Array:
	var found: Array = []
	var sql := "SELECT f.id AS fixture_id, f.home_goals, f.away_goals, "
	sql += "SUM(CASE WHEN e.club_id = f.home_club_id THEN 1 ELSE 0 END) AS home_events, "
	sql += "SUM(CASE WHEN e.club_id = f.away_club_id THEN 1 ELSE 0 END) AS away_events "
	sql += "FROM league_fixture f LEFT JOIN match_event e ON e.fixture_id = f.id "
	sql += "AND e.kind = 'goal' WHERE f.status = 'played' "
	sql += "AND COALESCE(f.summary_only, 0) = 0 GROUP BY f.id LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		var fixture := str(row.get("fixture_id", ""))
		var home := int(row.get("home_goals", 0))
		var away := int(row.get("away_goals", 0))
		if int(row.get("home_events", 0)) != home:
			found.append(breach(MatchReportConstraints.ID_GOAL_COUNT,
				"the home score %d has %d goal events (%s)" % [home,
				int(row.get("home_events", 0)), fixture]))
		if int(row.get("away_events", 0)) != away:
			found.append(breach(MatchReportConstraints.ID_GOAL_COUNT,
				"the away score %d has %d goal events (%s)" % [away,
				int(row.get("away_events", 0)), fixture]))
	return found


static func _summary_only() -> Array:
	var found: Array = []
	if not PLDatabase.table_exists("save_meta") or not PLDatabase.table_exists("league_fixture"):
		return found
	var opening := str(PLDatabase.row("SELECT value FROM save_meta WHERE key = 'opening_date';").get("value", ""))
	var join := ""
	var detail := "'full' AS detail"
	var followed := "0 AS followed"
	if PLDatabase.table_exists("save_competition"):
		join = "LEFT JOIN save_competition c ON c.competition_id = f.competition_id "
		detail = "COALESCE(c.detail, 'full') AS detail"
	if PLDatabase.table_exists("league_interest"):
		followed = "CASE WHEN EXISTS (SELECT 1 FROM league_interest i WHERE i.club_id = f.home_club_id OR i.club_id = f.away_club_id) THEN 1 ELSE 0 END AS followed"
	var sql := "SELECT f.id AS fixture_id, f.kickoff, f.watched, " + detail + ", " + followed + ", "
	sql += "(SELECT COUNT(*) FROM match_event e WHERE e.fixture_id = f.id) AS events, (SELECT COUNT(*) FROM goal_highlight g WHERE g.fixture_id = f.id) AS clips "
	sql += "FROM league_fixture f " + join + "WHERE f.status = 'played' AND COALESCE(f.summary_only, 0) = 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		var fixture := str(row.get("fixture_id", ""))
		var kickoff := str(row.get("kickoff", ""))
		var detail_value := str(row.get("detail", "full"))
		var watched := int(row.get("watched", 0))
		var pre_start := opening != "" and kickoff < opening
		var fast_only := detail_value == "fast" and watched == 0 and int(row.get("followed", 0)) == 0
		if not pre_start and not fast_only:
			found.append(breach(MatchReportConstraints.ID_SUMMARY_ONLY,
				"a summary-only fixture is neither pre-start nor an unflagged Fast-settled fixture (%s, detail=%s, kickoff=%s, watched=%d, followed=%d)"
				% [fixture, detail_value, kickoff, watched, int(row.get("followed", 0))]))
		if int(row.get("events", 0)) != 0:
			found.append(breach(MatchReportConstraints.ID_SUMMARY_ONLY, "a summary-only fixture holds %d match_event rows (%s)" % [int(row.get("events", 0)), fixture]))
		if int(row.get("clips", 0)) != 0:
			found.append(breach(MatchReportConstraints.ID_SUMMARY_ONLY, "a summary-only fixture holds %d goal_highlight rows (%s)" % [int(row.get("clips", 0)), fixture]))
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
			found.append(breach(MatchReportConstraints.ID_SECOND_YELLOW,
				"a second-yellow red at %d' has no earlier booking (%s)" % [
					int(row.get("minute", 0)), str(row.get("fixture_id", ""))]))
	return found


static func _one_yellow() -> Array:
	var found: Array = []
	var sql := "SELECT fixture_id, club_id, player_id, COUNT(*) AS n FROM match_event "
	sql += "WHERE kind = 'yellow' GROUP BY fixture_id, club_id, player_id "
	sql += "HAVING n > 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(MatchReportConstraints.ID_ONE_YELLOW,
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
		found.append(breach(MatchReportConstraints.ID_PENALTY,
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
		found.append(breach(MatchReportConstraints.ID_ASSIST,
			"an assist is the scorer at %d' (%s)" % [int(row.get("minute", 0)),
			str(row.get("fixture_id", ""))]))
	return found


static func _selection() -> Array:
	var found: Array = []
	var sql := "SELECT e.fixture_id, e.player_id, e.club_id, e.kind, e.own_goal, "
	sql += "f.home_club_id, f.away_club_id, COALESCE(p.club_id, '') AS player_club "
	sql += "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
	sql += "LEFT JOIN player p ON p.id = e.player_id "
	sql += "WHERE e.kind <> ? LIMIT 4000;"
	for row in PLDatabase.rows(sql, [CupTied.APPEARANCE]):
		var club := str(row.get("club_id", ""))
		var home := str(row.get("home_club_id", ""))
		var away := str(row.get("away_club_id", ""))
		var player := str(row.get("player_id", ""))
		if club != home and club != away:
			found.append(breach(MatchReportConstraints.ID_SELECTION,
				"%s names a side that did not play (%s)" % [player, str(row.get("fixture_id", ""))]))
			continue
		var expected := club
		if bool(row.get("own_goal", 0)):
			if str(row.get("kind", "")) != "goal":
				found.append(breach(MatchReportConstraints.ID_SELECTION,
					"an own-goal flag rides a %s row (%s)" % [str(row.get("kind", "")),
					str(row.get("fixture_id", ""))]))
				continue
			expected = away if club == home else home
		if str(row.get("player_club", "")) != expected:
			found.append(breach(MatchReportConstraints.ID_SELECTION,
				"%s does not play for %s (%s)" % [player, expected,
				str(row.get("fixture_id", ""))]))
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
			found.append(breach(MatchReportConstraints.ID_WINDOW,
				"an event sits at %d' (%s)" % [minute, fixture]))
			continue
		if minute <= 90:
			continue
		var extra := int(row.get("xtra", 0)) == 1 \
			or _plays_extra_time(fixture, str(row.get("competition_id", "")),
				str(row.get("stage", "")))
		if not extra:
			found.append(breach(MatchReportConstraints.ID_WINDOW,
				"a minute after 90' in a match with no extra time (%s)" % fixture))
		elif str(row.get("kind", "")) not in ["goal", "assist"]:
			found.append(breach(MatchReportConstraints.ID_WINDOW,
				"an event that is not a goal or assist sits in extra time (%s)" % fixture))
	return found


static func _exits() -> Array:
	var found: Array = []
	var sql := "SELECT fixture_id, club_id, player_id, COUNT(DISTINCT minute) AS n "
	sql += "FROM match_event WHERE kind IN ('red', 'injury') "
	sql += "GROUP BY fixture_id, club_id, player_id HAVING n > 1 LIMIT 4000;"
	for row in PLDatabase.rows(sql):
		found.append(breach(MatchReportConstraints.ID_EXIT,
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
		found.append(breach(MatchReportConstraints.ID_AFTER,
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
	return MatchReportConstraints.breach(id, detail)
