class_name NewsIngestTags
extends RefCounted


const LATE_MINUTE := 85
const UPSET_GAP := 100
const HAT_TRICK := 3


static func evaluate(season: Variant, fx: Dictionary, events: Array) -> Dictionary:
	var out := {"tag": "", "bottom": false}
	var cid := str(fx.get("competition_id", ""))
	var home := str(fx.get("home_club_id", ""))
	var away := str(fx.get("away_club_id", ""))
	var hg := int(fx.get("home_goals", 0))
	var ag := int(fx.get("away_goals", 0))
	var ph := int(fx.get("pens_home", -1))
	var pa := int(fx.get("pens_away", -1))
	var winner := ""
	var loser := ""
	if hg > ag:
		winner = home
		loser = away
	elif ag > hg:
		winner = away
		loser = home
	elif ph >= 0 and pa >= 0 and ph != pa:
		winner = home if ph > pa else away
		loser = away if ph > pa else home
	var league := CompetitionRules.kind(cid) == "league"
	var table := _table(cid, home, away) if league else {}
	if not table.is_empty():
		out["bottom"] = _bottom(table, _down(season, cid))
	if ph >= 0 and pa >= 0:
		out["tag"] = "SHOOTOUT"
		return out
	if int(fx.get("extra_time", 0)) == 1:
		out["tag"] = "EXTRA TIME"
		return out
	if winner != "" and _upset(_clubs(home, away), winner, loser):
		out["tag"] = "UPSET"
		return out
	var flow := _flow(events, home)
	if winner != "" and not flow.is_empty():
		var decisive := _decisive(flow, winner, home)
		if not decisive.is_empty() and int(decisive.get("minute", 0)) >= LATE_MINUTE:
			out["tag"] = "LATE WINNER"
			return out
		if _has_red(events, winner):
			out["tag"] = "10-MAN WIN"
			return out
		if _trailed(flow, winner, home):
			out["tag"] = "COMEBACK"
			return out
	if _hat_trick(events):
		out["tag"] = "HAT-TRICK"
		return out
	if winner != "" and not table.is_empty() and _new_leaders(table, winner):
		out["tag"] = "NEW LEADERS"
		return out
	if MatchStorylines.is_derby(home, away):
		out["tag"] = "DERBY"
	return out


static func _down(season: Variant, cid: String) -> int:
	var rules := CompetitionRules.rules(cid)
	if season != null and season.save != null:
		rules = season.save.rules_for(cid)
	return maxi(int(rules.get("relegation_places", 0)), int(rules.get("floor_places", 0)))


static func _clubs(home: String, away: String) -> Dictionary:
	var out := {}
	var rows := PLDatabase.rows(
		"SELECT c.id AS id, c.competition_id AS competition_id, c.tier AS tier, "
		+ "COALESCE(f.reputation, 0) AS reputation FROM club c "
		+ "LEFT JOIN club_finance f ON f.club_id = c.id WHERE c.id IN (?, ?);", [home, away])
	for raw in rows:
		var row: Dictionary = raw
		var tier := MatchStorylinesContext.resolve_tier(
			str(row.get("competition_id", "")), int(row.get("tier", 0)))
		out[str(row.get("id", ""))] = {"reputation": int(row.get("reputation", 0)),
			"tier": tier}
	return out


static func _table(cid: String, home: String, away: String) -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("league_table"):
		return out
	var rows := PLDatabase.rows(
		"SELECT t.club_id AS club_id, t.points AS points, "
		+ "(SELECT COUNT(*) FROM league_table x WHERE x.competition_id = t.competition_id "
		+ "AND (x.points > t.points OR (x.points = t.points "
		+ "AND (x.gf - x.ga) > (t.gf - t.ga)))) AS ahead, "
		+ "(SELECT COALESCE(MAX(points), 0) FROM league_table y "
		+ "WHERE y.competition_id = t.competition_id AND y.club_id <> t.club_id) AS other_max, "
		+ "(SELECT COUNT(*) FROM league_table y WHERE y.competition_id = t.competition_id) AS total "
		+ "FROM league_table t WHERE t.competition_id = ? AND t.club_id IN (?, ?);",
		[cid, home, away])
	for raw in rows:
		var row: Dictionary = raw
		row["pos"] = int(row.get("ahead", 0)) + 1
		out[str(row.get("club_id", ""))] = row
	return out


static func _bottom(table: Dictionary, down: int) -> bool:
	if down <= 0 or table.is_empty():
		return false
	for raw in table.values():
		var row: Dictionary = raw
		var total := int(row.get("total", 0))
		if total > down and int(row.get("pos", 0)) > total - down:
			return true
	return false


static func _new_leaders(table: Dictionary, winner: String) -> bool:
	if not table.has(winner):
		return false
	var row: Dictionary = table[winner]
	return int(row.get("pos", 0)) == 1 \
		and int(row.get("points", 0)) - 3 < int(row.get("other_max", 0))


static func _upset(clubs: Dictionary, winner: String, loser: String) -> bool:
	if winner == "" or loser == "" or not clubs.has(winner) or not clubs.has(loser):
		return false
	var w: Dictionary = clubs[winner]
	var l: Dictionary = clubs[loser]
	if int(l.get("reputation", 0)) - int(w.get("reputation", 0)) >= UPSET_GAP:
		return true
	var wt := int(w.get("tier", 0))
	var lt := int(l.get("tier", 0))
	return wt > 0 and lt > 0 and wt > lt


static func _goals(events: Array) -> Array:
	var out: Array = []
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		var kind := str(e.get("kind", ""))
		if kind != "goal" and kind != "own_goal":
			continue
		out.append({"minute": int(e.get("minute", 0)),
			"club_id": str(e.get("club_id", "")),
			"player_id": str(e.get("player_id", "")),
			"own_goal": kind == "own_goal" or int(e.get("own_goal", 0)) == 1})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("minute", 0)) < int(b.get("minute", 0)))
	return out


static func _flow(events: Array, home_id: String) -> Array:
	var out: Array = []
	var hs := 0
	var as_goals := 0
	for raw in _goals(events):
		var g: Dictionary = raw
		if str(g.get("club_id", "")) == home_id and home_id != "":
			hs += 1
		else:
			as_goals += 1
		out.append({"minute": int(g.get("minute", 0)), "club": str(g.get("club_id", "")),
			"home": hs, "away": as_goals})
	return out


static func _decisive(flow: Array, winner: String, home_id: String) -> Dictionary:
	if flow.is_empty() or winner == "":
		return {}
	var start := -1
	for i in range(flow.size()):
		var row: Dictionary = flow[i]
		var mine := int(row.get("home" if winner == home_id else "away", 0))
		var theirs := int(row.get("away" if winner == home_id else "home", 0))
		if mine > theirs:
			if start < 0:
				start = i
		else:
			start = -1
	if start < 0 or str((flow[start] as Dictionary).get("club", "")) != winner:
		return {}
	return flow[start]


static func _trailed(flow: Array, winner: String, home_id: String) -> bool:
	if winner == "":
		return false
	for raw in flow:
		var row: Dictionary = raw
		var mine := int(row.get("home" if winner == home_id else "away", 0))
		var theirs := int(row.get("away" if winner == home_id else "home", 0))
		if mine < theirs:
			return true
	return false


static func _has_red(events: Array, club: String) -> bool:
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		if str(e.get("club_id", "")) != club:
			continue
		if str(e.get("kind", "")) == "red" or int(e.get("second_yellow", 0)) == 1:
			return true
	return false


static func _hat_trick(events: Array) -> bool:
	var counts := {}
	for raw in events:
		if not (raw is Dictionary):
			continue
		var e: Dictionary = raw
		var kind := str(e.get("kind", ""))
		if kind != "goal" and kind != "own_goal":
			continue
		if kind == "own_goal" or int(e.get("own_goal", 0)) == 1:
			continue
		var pid := str(e.get("player_id", ""))
		if pid == "":
			continue
		counts[pid] = int(counts.get(pid, 0)) + 1
		if int(counts[pid]) >= HAT_TRICK:
			return true
	return false
