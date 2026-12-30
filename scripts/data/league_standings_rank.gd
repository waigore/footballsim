class_name LeagueStandingsRank
extends RefCounted


const RANK_KEYS := ["points", "won", "goal_difference", "goals_for", "club_name"]
const ROW_FIELDS := ["played", "won", "drawn", "lost", "gf", "ga", "points"]


static func outcome(goals_for: int, goals_against: int) -> Dictionary:
	var out := {"won": 0, "drawn": 0, "lost": 0}
	if goals_for > goals_against:
		out["won"] = 1
	elif goals_for == goals_against:
		out["drawn"] = 1
	else:
		out["lost"] = 1
	return out


static func tally(acc: Dictionary, club_id: String, goals_for: int, goals_against: int,
		rules: Dictionary, side: String = "") -> void:
	if not acc.has(club_id):
		return
	var s: Dictionary = acc[club_id]
	var p: String = side + "_" if side != "" else ""
	s["played"] = int(s.get("played", 0)) + 1
	s["gf"] = int(s.get("gf", 0)) + goals_for
	s["ga"] = int(s.get("ga", 0)) + goals_against
	var points := 0
	if goals_for > goals_against:
		points = int(rules.get("win_points", 3))
	elif goals_for == goals_against:
		points = int(rules.get("draw_points", 1))
	s["points"] = int(s.get("points", 0)) + points
	if p != "":
		s[p + "played"] = int(s.get(p + "played", 0)) + 1
		s[p + "gf"] = int(s.get(p + "gf", 0)) + goals_for
		s[p + "ga"] = int(s.get(p + "ga", 0)) + goals_against
	var key := "won"
	if goals_for < goals_against:
		key = "lost"
	elif goals_for == goals_against:
		key = "drawn"
	s[key] = int(s.get(key, 0)) + 1
	if p != "":
		s[p + key] = int(s.get(p + key, 0)) + 1


static func tally_match(home_row: Dictionary, away_row: Dictionary, home_goals: int,
		away_goals: int, rules: Dictionary) -> void:
	var win_pts := int(rules.get("win_points", 3))
	var draw_pts := int(rules.get("draw_points", 1))
	var home_pts := 0
	var away_pts := 0
	var hkey := "won"
	var akey := "lost"
	if home_goals > away_goals:
		home_pts = win_pts
	elif home_goals == away_goals:
		home_pts = draw_pts
		away_pts = draw_pts
		hkey = "drawn"
		akey = "drawn"
	else:
		away_pts = win_pts
		hkey = "lost"
		akey = "won"
	home_row["played"] = int(home_row["played"]) + 1
	home_row["gf"] = int(home_row["gf"]) + home_goals
	home_row["ga"] = int(home_row["ga"]) + away_goals
	home_row["points"] = int(home_row["points"]) + home_pts
	home_row["home_played"] = int(home_row["home_played"]) + 1
	home_row["home_gf"] = int(home_row["home_gf"]) + home_goals
	home_row["home_ga"] = int(home_row["home_ga"]) + away_goals
	home_row[hkey] = int(home_row[hkey]) + 1
	home_row["home_" + hkey] = int(home_row["home_" + hkey]) + 1
	away_row["played"] = int(away_row["played"]) + 1
	away_row["gf"] = int(away_row["gf"]) + away_goals
	away_row["ga"] = int(away_row["ga"]) + home_goals
	away_row["points"] = int(away_row["points"]) + away_pts
	away_row["away_played"] = int(away_row["away_played"]) + 1
	away_row["away_gf"] = int(away_row["away_gf"]) + away_goals
	away_row["away_ga"] = int(away_row["away_ga"]) + home_goals
	away_row[akey] = int(away_row[akey]) + 1
	away_row["away_" + akey] = int(away_row["away_" + akey]) + 1


static func table_from_fixtures(club_ids: Array, fixtures: Array, rules: Dictionary,
		wins_first: bool = false, last: Callable = Callable()) -> Array:
	var acc := {}
	for club_id in club_ids:
		var row := {"club_id": str(club_id)}
		for field in ROW_FIELDS:
			row[field] = 0
		acc[str(club_id)] = row
	for fx in fixtures:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		tally(acc, home, int(fx["home_goals"]), int(fx["away_goals"]), rules)
		tally(acc, away, int(fx["away_goals"]), int(fx["home_goals"]), rules)
	var rows: Array = acc.values()
	rows.sort_custom(rank_order(wins_first, last))
	for i in range(rows.size()):
		(rows[i] as Dictionary)["position"] = i + 1
	return rows


static func rank_order(wins_first: bool = false, last: Callable = Callable()) -> Callable:
	return func(a: Dictionary, b: Dictionary) -> bool:
		for key in RANK_KEYS:
			if key == "won" and not wins_first:
				continue
			if key == "club_name":
				break
			var diff := _compare_key(key, a, b)
			if diff != 0:
				return diff > 0
		if last.is_valid():
			return bool(last.call(a, b))
		return str(a.get("club_name", "")) < str(b.get("club_name", ""))


static func _compare_key(key: String, a: Dictionary, b: Dictionary) -> int:
	match key:
		"points":
			return int(a.get("points", 0)) - int(b.get("points", 0))
		"won":
			return int(a.get("won", 0)) - int(b.get("won", 0))
		"goal_difference":
			return goal_difference(a) - goal_difference(b)
		"goals_for":
			return int(a.get("gf", 0)) - int(b.get("gf", 0))
	return 0


static func by_club_id(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("club_id", "")) < str(b.get("club_id", ""))


static func by_name(a: Dictionary, b: Dictionary) -> bool:
	return str(a.get("name", a.get("club_name", ""))) < str(b.get("name", b.get("club_name", "")))


static func goal_difference(row: Dictionary) -> int:
	if row.has("gd"):
		return int(row["gd"])
	return int(row.get("gf", 0)) - int(row.get("ga", 0))
