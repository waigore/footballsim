class_name YellowCards
extends RefCounted


const STEPS := [[5, 19, 1], [10, 32, 2], [15, 0, 3]]


static func cutoff(step_matchday: int, last_matchday_of_league: int) -> int:
	if step_matchday <= 0:
		return last_matchday_of_league
	if last_matchday_of_league <= 0:
		return step_matchday
	return mini(step_matchday, last_matchday_of_league)


static func last_matchday(competition_id: String) -> int:
	if competition_id == "":
		return 0
	if PLDatabase.table_exists("league_rules"):
		var rules := PLDatabase.row(
			"SELECT matchdays FROM league_rules WHERE competition_id = ?;",
			[competition_id])
		var declared := int(rules.get("matchdays", 0))
		if declared > 0:
			return declared
	if not PLDatabase.table_exists("league_fixture"):
		return 0
	var row := PLDatabase.row(
		"SELECT MAX(matchday) AS n FROM league_fixture WHERE competition_id = ?;",
		[competition_id])
	var highest: Variant = row.get("n", 0)
	return maxi(int(highest) if highest != null else 0, 0)


static func cutoffs_for(last: int) -> Array:
	var out: Array = []
	for step in STEPS:
		out.append({
			"cards": int(step[0]),
			"stated": int(step[1]),
			"by": cutoff(int(step[1]), last),
			"ban": int(step[2]),
			"last": last,
		})
	return out


static func yellow_cutoffs(competition_id: String) -> Array:
	return cutoffs_for(last_matchday(competition_id))


static func tightrope(yellows: int, mark: int, current_matchday: int,
		last_matchday_of_league: int) -> Dictionary:
	for step in STEPS:
		var cards := int(step[0])
		if mark >= cards or yellows >= cards:
			continue
		var by := cutoff(int(step[1]), last_matchday_of_league)
		if current_matchday > by:
			continue
		if yellows == cards - 1:
			return {"cards": cards, "ban": int(step[2]), "by": by,
				"last": last_matchday_of_league}
		return {}
	return {}
