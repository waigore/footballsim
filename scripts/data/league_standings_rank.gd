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
	var p := side + "_" if side != "" else ""
	s["played"] = int(s.get("played", 0)) + 1
	s["gf"] = int(s.get("gf", 0)) + goals_for
	s["ga"] = int(s.get("ga", 0)) + goals_against
	s["points"] = int(s.get("points", 0)) + LeagueRules.points(goals_for, goals_against, rules)
	if p != "":
		s[p + "played"] = int(s.get(p + "played", 0)) + 1
		s[p + "gf"] = int(s.get(p + "gf", 0)) + goals_for
		s[p + "ga"] = int(s.get(p + "ga", 0)) + goals_against
	var out := outcome(goals_for, goals_against)
	for key in out:
		if int(out[key]) == 0:
			continue
		s[key] = int(s.get(key, 0)) + 1
		if p != "":
			s[p + key] = int(s.get(p + key, 0)) + 1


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
