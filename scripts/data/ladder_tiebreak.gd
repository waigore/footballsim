class_name LadderTiebreak
extends RefCounted


const FAIR_PLAY := {"yellow": 1, "second_yellow": 3, "red": 4}


static func applies(rules: Dictionary) -> bool:
	return not (rules.get("tiebreak_order", []) as Array).is_empty()


static func sort_table(competition_id: String, rows: Array, rules: Dictionary,
		seed: int = 0) -> Array:
	if rows.size() < 2 or not applies(rules):
		return rows
	var ctx := {"competition_id": competition_id, "rules": rules, "seed": seed}
	return rank(rows.duplicate(), rules.get("tiebreak_order", []) as Array, ctx)


static func rank(group: Array, keys: Array, ctx: Dictionary) -> Array:
	if group.size() < 2:
		return group
	if keys.is_empty():
		group.sort_custom(LeagueStandingsRank.by_name)
		return group
	var key := str(keys[0])
	if key == "club_name" or key == "name":
		return _rank_by_name(group, keys.slice(1), ctx)
	var scope := ctx
	if key == "h2h_points":
		scope = ctx.duplicate()
		var rules: Dictionary = ctx.get("rules", {})
		var mini := mini_table(str(ctx.get("competition_id", "")), group, rules)
		scope["mini"] = mini if not bool(rules.get("h2h_both_legs", false)) \
			or both_legs(mini, group) else {}
	if key == "fair_play" and not ctx.has("fair_play"):
		scope = ctx.duplicate()
		scope["fair_play"] = fair_play(str(ctx.get("competition_id", "")), group,
			ctx.get("rules", {}) as Dictionary)
	var values := {}
	for raw in group:
		var row: Dictionary = raw
		values[str(row.get("club_id", ""))] = value(key, row, scope)
	group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(values[str(a.get("club_id", ""))]) > float(values[str(b.get("club_id", ""))])
	)
	var out: Array = []
	var run: Array = []
	var level := 0.0
	var rest := keys.slice(1)
	for raw in group:
		var v := float(values[str((raw as Dictionary).get("club_id", ""))])
		if not run.is_empty() and v != level:
			out.append_array(rank(run, rest, scope))
			run = []
		run.append(raw)
		level = v
	out.append_array(rank(run, rest, scope))
	return out


static func value(key: String, row: Dictionary, ctx: Dictionary) -> float:
	var club := str(row.get("club_id", ""))
	match key:
		"points":
			return float(row.get("points", 0))
		"gd":
			return float(int(row.get("gf", 0)) - int(row.get("ga", 0)))
		"gf":
			return float(row.get("gf", 0))
		"away_gf":
			return float(row.get("away_gf", 0))
		"wins":
			return float(row.get("won", 0))
		"h2h_points", "h2h_gd", "h2h_gf", "h2h_away_games":
			var cell: Dictionary = (ctx.get("mini", {}) as Dictionary).get(club, {})
			return float(cell.get(key.trim_prefix("h2h_"), 0))
		"fair_play":
			return -float((ctx.get("fair_play", {}) as Dictionary).get(club, 0))
		"away_gd", "home_gd":
			var side := key.get_slice("_", 0)
			return float(int(row.get(side + "_gf", 0)) - int(row.get(side + "_ga", 0)))
		"away_goals_rate", "home_goals_rate":
			var at := key.get_slice("_", 0)
			return float(row.get(at + "_gf", 0)) / float(maxi(int(row.get(at + "_played", 0)), 1))
		"lots":
			return float(lot(int(ctx.get("seed", 0)), club))
	return 0.0


static func lot(seed: int, club_id: String) -> int:
	return ("%d|%s" % [seed, club_id]).md5_text().substr(0, 8).hex_to_int()


static func mini_table(competition_id: String, group: Array, rules: Dictionary) -> Dictionary:
	var out := {}
	var ids: Array = []
	for raw in group:
		var club := str((raw as Dictionary).get("club_id", ""))
		ids.append(club)
		out[club] = {"points": 0, "gd": 0, "gf": 0, "away_games": 0,
			"met": {}, "met_home": {}, "met_away": {}}
	var marks := _marks(ids.size())
	var binds: Array = [competition_id, CompetitionRules.TIE_STAGE]
	binds.append_array(ids)
	binds.append_array(ids)
	for fx in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
			+ "WHERE competition_id = ? AND status = 'played' AND stage <> ? "
			+ "AND stage NOT LIKE 'FINALS_%' "
			+ "AND home_club_id IN (" + marks + ") AND away_club_id IN (" + marks + ");",
			binds):
		var hg := int(fx.get("home_goals", 0))
		var ag := int(fx.get("away_goals", 0))
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		_add(out[home], LeagueRules.points(hg, ag, rules), hg, ag, away, true)
		_add(out[away], LeagueRules.points(ag, hg, rules), ag, hg, home, false)
	return out


static func both_legs(mini: Dictionary, group: Array) -> bool:
	for raw in group:
		var club := str((raw as Dictionary).get("club_id", ""))
		var cell: Dictionary = mini.get(club, {})
		var met: Dictionary = cell.get("met", {})
		var homes: Dictionary = cell.get("met_home", {})
		var aways: Dictionary = cell.get("met_away", {})
		for other in group:
			var rival := str((other as Dictionary).get("club_id", ""))
			if rival == club:
				continue
			var home_meetings := int(homes.get(rival, 0))
			var away_meetings := int(aways.get(rival, 0))
			if int(met.get(rival, 0)) < 2 or home_meetings == 0 \
					or home_meetings != away_meetings:
				return false
	return true


static func fair_play(competition_id: String, group: Array, rules: Dictionary) -> Dictionary:
	var weights: Dictionary = FAIR_PLAY.duplicate()
	weights.merge(rules.get("fair_play", {}) as Dictionary, true)
	var yellow := int(weights["yellow"])
	var ids: Array = []
	for raw in group:
		ids.append(str((raw as Dictionary).get("club_id", "")))
	var binds: Array = [yellow, int(weights["second_yellow"]) - yellow, int(weights["red"]),
		competition_id, CompetitionRules.TIE_STAGE]
	binds.append_array(ids)
	var out := {}
	for row in PLDatabase.rows(
			"SELECT e.club_id, SUM(CASE WHEN e.kind = 'yellow' THEN ? "
			+ "WHEN e.kind = 'red' AND e.second_yellow = 1 THEN ? "
			+ "WHEN e.kind = 'red' THEN ? ELSE 0 END) AS points "
			+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
			+ "WHERE f.competition_id = ? AND f.stage <> ? AND f.stage NOT LIKE 'FINALS_%' "
			+ "AND e.club_id IN (" + _marks(ids.size()) + ") GROUP BY e.club_id;",
			binds):
		out[str(row["club_id"])] = int(row.get("points", 0))
	return out


static func _rank_by_name(group: Array, rest: Array, ctx: Dictionary) -> Array:
	var sorted := group.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := name_of(a)
		var right := name_of(b)
		if left != right:
			return left < right
		return str(a.get("club_id", "")) < str(b.get("club_id", ""))
	)
	var out: Array = []
	var run: Array = []
	var level := ""
	for raw in sorted:
		var name := name_of(raw)
		if not run.is_empty() and name != level:
			out.append_array(rank(run, rest, ctx))
			run = []
		run.append(raw)
		level = name
	out.append_array(rank(run, rest, ctx))
	return out


static func name_of(row: Dictionary) -> String:
	var name := str(row.get("club_name", row.get("name", "")))
	return name if name != "" else str(row.get("club_id", ""))


static func _add(cell: Dictionary, points: int, scored: int, conceded: int,
		rival: String, at_home: bool) -> void:
	cell["points"] = int(cell["points"]) + points
	cell["gd"] = int(cell["gd"]) + scored - conceded
	cell["gf"] = int(cell["gf"]) + scored
	if not at_home:
		cell["away_games"] = int(cell.get("away_games", 0)) + 1
	var met: Dictionary = cell["met"]
	met[rival] = int(met.get(rival, 0)) + 1
	var side: Dictionary = cell["met_home"] if at_home else cell["met_away"]
	side[rival] = int(side.get(rival, 0)) + 1


static func _marks(count: int) -> String:
	var marks := PackedStringArray()
	for _i in range(count):
		marks.append("?")
	return ",".join(marks)
