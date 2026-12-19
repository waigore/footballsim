class_name LeagueStandingsOrder
extends RefCounted


const RANK_KEYS := ["points", "won", "goal_difference", "goals_for", "name"]


static func sql(competition_id: String = "") -> String:
	var wins_first := competition_id != "" and LeagueStandings.wins_before_gd(competition_id)
	var parts := PackedStringArray()
	for key in RANK_KEYS:
		if key == "won" and not wins_first:
			continue
		parts.append(clause(key))
	return ", ".join(parts)


static func clause(key: String) -> String:
	match key:
		"points":
			return "t.points DESC"
		"won":
			return "t.won DESC"
		"goal_difference":
			return "(t.gf - t.ga) DESC"
		"goals_for":
			return "t.gf DESC"
	return "c.name ASC"
