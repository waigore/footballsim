class_name WorldPulsePlayerLoad
extends RefCounted


static func load_ctx(ctx: Dictionary) -> void:
	ctx["form_rows_by_player"] = _form_rows(ctx)
	ctx["race_stats"] = _race_stats(ctx)
	ctx["race_events"] = _race_events(ctx)
	ctx["dev_history_by_player"] = _dev_rows(ctx)
	var discipline := _discipline(ctx)
	ctx["tightropes"] = discipline["tightropes"]
	ctx["yellow_events"] = _yellow_events(ctx, discipline["ids"])


static func _marks(count: int) -> String:
	var out := PackedStringArray()
	for i in range(count):
		out.append("?")
	return ", ".join(out)


static func _competition_marks(ctx: Dictionary, binds: Array) -> String:
	var comps: Array = ctx["competitions"]
	for raw in comps:
		binds.append(str(raw))
	return _marks(comps.size())


static func _form_rows(ctx: Dictionary) -> Dictionary:
	var binds: Array = [int(ctx["season"])]
	var marks := _competition_marks(ctx, binds)
	binds.append(int(ctx["season"]))
	var sql := ("SELECT pf.player_id, pf.fixture_id, pf.kickoff, pf.season_index, "
		+ "pf.rating, pf.goals, pf.assists, pf.yellow, pf.red, pf.result, "
		+ "p.name AS player_name, p.club_id AS club_id, c.name AS club_name, "
		+ "c.competition_id AS competition_id, f.competition_id AS fixture_comp, "
		+ "f.home_club_id, f.away_club_id, f.home_goals, f.away_goals "
		+ "FROM player_form pf JOIN player p ON p.id = pf.player_id "
		+ "JOIN club c ON c.id = p.club_id "
		+ "LEFT JOIN league_fixture f ON f.id = pf.fixture_id "
		+ "WHERE pf.season_index = ? AND c.competition_id IN (" + marks + ") "
		+ "AND c.stub = 0 AND pf.player_id IN (SELECT p2.player_id FROM player_form p2 "
		+ "WHERE p2.season_index = ? GROUP BY p2.player_id HAVING COUNT(*) >= 3 AND "
		+ "(SUM(p2.goals) >= 2 OR SUM(p2.goals + p2.assists) >= 3 "
		+ "OR AVG(p2.rating) >= 7.2)) "
		+ "ORDER BY pf.player_id, pf.kickoff, pf.fixture_id;")
	var out := {}
	if not PLDatabase.table_exists("player_form"):
		return out
	for row in PLDatabase.rows(sql, binds):
		var player_id := str(row.get("player_id", ""))
		if not out.has(player_id):
			out[player_id] = []
		var bucket: Array = out[player_id]
		bucket.append(row)
	return out


static func _race_stats(ctx: Dictionary) -> Dictionary:
	var binds: Array = [int(ctx["season"])]
	var marks := _competition_marks(ctx, binds)
	var sql := ("SELECT s.player_id, s.competition_id, s.club_id, "
		+ "SUM(s.goals) AS goals, SUM(s.assists) AS assists, SUM(s.apps) AS apps, "
		+ "p.name AS player_name, c.name AS club_name, c.competition_id AS club_comp "
		+ "FROM league_player_stat s JOIN player p ON p.id = s.player_id "
		+ "JOIN club c ON c.id = s.club_id WHERE s.season_index = ? "
		+ "AND c.competition_id IN (" + marks + ") AND c.stub = 0 "
		+ "GROUP BY s.competition_id, s.player_id ORDER BY s.competition_id, s.player_id;")
	var out := {}
	if not PLDatabase.table_exists("league_player_stat"):
		return out
	for row in PLDatabase.rows(sql, binds):
		var comp := str(row.get("competition_id", ""))
		if comp != str(row.get("club_comp", "")):
			continue
		if not out.has(comp):
			out[comp] = {"players": {}, "goals": [], "assists": []}
		var stat: Dictionary = {
			"player_id": str(row.get("player_id", "")), "competition_id": comp,
			"club_id": str(row.get("club_id", "")),
			"player_name": str(row.get("player_name", "")),
			"club_name": str(row.get("club_name", "")),
			"goals": int(row.get("goals", 0)), "assists": int(row.get("assists", 0)),
		}
		var people: Dictionary = (out[comp] as Dictionary)["players"]
		people[str(stat["player_id"])] = stat
	for raw_comp in out:
		var bucket: Dictionary = out[raw_comp]
		var players: Dictionary = bucket["players"]
		var goals: Array = players.values()
		goals.sort_custom(func(left, right):
			return _race_before(left as Dictionary, right as Dictionary, "goals"))
		var assists: Array = players.values()
		assists.sort_custom(func(left, right):
			return _race_before(left as Dictionary, right as Dictionary, "assists"))
		bucket["goals"] = goals.slice(0, 4)
		bucket["assists"] = assists.slice(0, 4)
	return out


static func _race_before(left: Dictionary, right: Dictionary, stat: String) -> bool:
	if int(left.get(stat, 0)) != int(right.get(stat, 0)):
		return int(left.get(stat, 0)) > int(right.get(stat, 0))
	var other := "assists" if stat == "goals" else "goals"
	if int(left.get(other, 0)) != int(right.get(other, 0)):
		return int(left.get(other, 0)) > int(right.get(other, 0))
	if str(left.get("player_name", "")) != str(right.get("player_name", "")):
		return str(left.get("player_name", "")) < str(right.get("player_name", ""))
	return str(left.get("player_id", "")) < str(right.get("player_id", ""))


static func _race_events(ctx: Dictionary) -> Array:
	var stats: Dictionary = ctx.get("race_stats", {})
	var ids: Array = []
	var player_comp := {}
	for raw_comp in stats:
		var bucket: Dictionary = stats[raw_comp]
		for key in ["goals", "assists"]:
			for raw in bucket[key]:
				var roster: Dictionary = raw
				if int(roster.get("goals", 0)) <= 0 and int(roster.get("assists", 0)) <= 0:
					continue
				var pid := str(roster.get("player_id", ""))
				if pid != "" and not player_comp.has(pid):
					player_comp[pid] = str(raw_comp)
					ids.append(pid)
	if ids.is_empty() or not PLDatabase.table_exists("match_event"):
		return []
	ctx["race_player_comp"] = player_comp
	var marks := _marks(ids.size())
	var sql := ("SELECT e.id, e.fixture_id, e.minute, e.kind, e.player_id, e.club_id, "
		+ "f.kickoff, f.kickoff_time, f.competition_id, f.home_club_id, f.away_club_id, "
		+ "f.home_goals, f.away_goals, h.abbr AS home_abbr, a.abbr AS away_abbr "
		+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
		+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
		+ "WHERE f.status = 'played' AND e.kind IN ('goal', 'assist') "
		+ "AND e.own_goal = 0 AND e.player_id IN (" + marks + ") "
		+ "ORDER BY f.kickoff, f.kickoff_time, f.id, e.minute, e.id;")
	var out: Array = []
	for row in PLDatabase.rows(sql, ids):
		var row_comp := str((row as Dictionary).get("competition_id", ""))
		var pid := str((row as Dictionary).get("player_id", ""))
		if str(player_comp.get(pid, "")) == row_comp:
			out.append(row)
	return out


static func _dev_rows(ctx: Dictionary) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_development_history") \
			or not PLDatabase.table_exists("player_development"):
		return out
	var binds: Array = []
	var marks := _competition_marks(ctx, binds)
	var sql := ("SELECT h.player_id, h.month_key, h.age_years, h.ovr, d.potential, "
		+ "d.peak_age, d.base_ovr, p.name AS player_name, p.club_id AS club_id, "
		+ "c.name AS club_name, c.competition_id AS competition_id "
		+ "FROM player_development_history h "
		+ "JOIN player_development d ON d.player_id = h.player_id "
		+ "JOIN player p ON p.id = h.player_id JOIN club c ON c.id = p.club_id "
		+ "WHERE c.competition_id IN (" + marks + ") AND c.stub = 0 "
		+ "ORDER BY h.player_id, h.month_key;")
	for row in PLDatabase.rows(sql, binds):
		var pid := str((row as Dictionary).get("player_id", ""))
		if not out.has(pid):
			out[pid] = []
		var history: Array = out[pid]
		history.append(row)
	return out


static func _discipline(ctx: Dictionary) -> Dictionary:
	var out := {"tightropes": [], "ids": []}
	if not PLDatabase.table_exists("league_discipline"):
		return out
	var binds: Array = []
	var marks := _competition_marks(ctx, binds)
	var sql := ("SELECT d.player_id, d.competition_id, d.club_id, d.yellows, d.yellow_mark, "
		+ "p.name AS player_name, c.name AS club_name FROM league_discipline d "
		+ "JOIN player p ON p.id = d.player_id JOIN club c ON c.id = d.club_id "
		+ "WHERE d.yellows > 0 AND c.competition_id IN (" + marks + ") "
		+ "AND c.stub = 0 AND d.competition_id = c.competition_id "
		+ "ORDER BY d.player_id, d.competition_id;")
	for row in PLDatabase.rows(sql, binds):
		var comp := str((row as Dictionary).get("competition_id", ""))
		var current := int((ctx["max_played_md"] as Dictionary).get(comp, 0))
		var last := _last_md(ctx, comp)
		var check := YellowCards.tightrope(int((row as Dictionary).get("yellows", 0)),
			int((row as Dictionary).get("yellow_mark", 0)), current, last)
		if check.is_empty():
			continue
		var item: Dictionary = (row as Dictionary).duplicate()
		item["tightrope"] = check
		item["current_matchday"] = current
		var found: Array = out["tightropes"]
		found.append(item)
		var pid := str(item.get("player_id", ""))
		var seen: Array = out["ids"]
		if pid != "" and not seen.has(pid):
			seen.append(pid)
	return out


static func _last_md(ctx: Dictionary, competition_id: String) -> int:
	var declared := int((ctx.get("rules_md", {}) as Dictionary).get(competition_id, 0))
	if declared > 0:
		return declared
	return int((ctx["max_md"] as Dictionary).get(competition_id, 0))


static func _yellow_events(ctx: Dictionary, ids: Array) -> Array:
	if ids.is_empty() or not PLDatabase.table_exists("match_event"):
		return []
	var binds: Array = []
	binds.append_array(ids)
	binds.append(CompetitionRules.TIE_STAGE)
	var sql := ("SELECT e.id, e.fixture_id, e.minute, e.player_id, f.kickoff, "
		+ "f.kickoff_time, f.competition_id, f.home_club_id, f.away_club_id, "
		+ "h.abbr AS home_abbr, a.abbr AS away_abbr FROM match_event e "
		+ "JOIN league_fixture f ON f.id = e.fixture_id "
		+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
		+ "WHERE e.kind = 'yellow' AND e.player_id IN (" + _marks(ids.size()) + ") "
		+ "AND f.status = 'played' AND f.stage <> ? "
		+ "ORDER BY f.kickoff, f.kickoff_time, f.id, e.minute, e.id;")
	return PLDatabase.rows(sql, binds)
