class_name LeagueLadderPlayoff
extends RefCounted


const SCOTTISH := "scottish_playoff"
const NORWAY := "norway_step_ladder"
const SWEDEN := "sweden_playoff"
const PLANS := {
	SCOTTISH: {
		"ladder": [3, 2, 1],
		"names": ["QUARTER-FINAL", "SEMI-FINAL"],
		"rung": {"penalties": true},
	},
	NORWAY: {
		"ladder": [5, 4, 3, 2],
		"names": ["ROUND 1", "ROUND 2", "ROUND 3"],
		"rung": {"legs": 1, "penalties": true},
	},
	SWEDEN: {
		"ladder": [3, 2],
		"names": ["PRELIMINARY ROUND"],
		"rung": {"penalties": true},
	},
}


static func format(rules: Dictionary) -> bool:
	return rules.has("playoff_format") and PLANS.has(str(rules["playoff_format"]))


static func runs(season: LeagueSeason, competition_id: String, playoff_format: String) -> bool:
	if not PLANS.has(playoff_format):
		return false
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules):
		return {}
	var playoff_format := str(rules["playoff_format"])
	if not runs(season, competition_id, playoff_format):
		return {}
	return _ladder(season, competition_id, playoff_format, PLANS[playoff_format])


static func _ladder(season: LeagueSeason, competition_id: String, playoff_format: String,
		plan: Dictionary) -> Dictionary:
	var second := competition_id
	var top := LeagueTiers.above(second)
	var ladder: Array = plan["ladder"]
	var names: Array = plan["names"]
	var table: Array = season.record.standings.table(second)
	var top_table: Array = season.record.standings.table(top)
	var lowest := 0
	for seat in ladder:
		lowest = maxi(lowest, int(seat))
	if table.size() <= lowest or top_table.is_empty():
		return {}
	var top_rules := season.save.rules_for(top)
	var top_index := int(top_rules.get("clubs", top_table.size())) \
		- int(top_rules.get("relegation_places", 1)) - 1
	if top_index < 0 or top_index >= top_table.size():
		return {}
	var climber := LeagueTie.seed_at(table, int(ladder[0]))
	var rounds: Array = []
	for i in range(1, ladder.size()):
		var higher := LeagueTie.seed_at(table, int(ladder[i]))
		var tie := LeagueTie.two_legs(season, second, str(names[i - 1]), higher, climber,
			plan["rung"])
		climber = LeagueTie.side_of([higher, climber], tie)
		rounds.append({"name": str(names[i - 1]), "ties": [tie]})
	var defender := LeagueTie.seed_at(top_table, top_index)
	var final := LeagueTie.two_legs(season, top, "FINAL", defender, climber, {"penalties": true})
	rounds.append({"name": "FINAL", "ties": [final]})
	var winner := str(final["winner_club_id"])
	var lower_won := winner == str(climber["club_id"])
	var bracket := LeagueTie.bracket(second, playoff_format, rounds, winner)
	bracket["promoted_club_id"] = winner if lower_won else ""
	bracket["relegated_club_id"] = str(defender["club_id"]) if lower_won else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket
