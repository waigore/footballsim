class_name LeagueLadderPlayoff
extends RefCounted


const SCOTTISH := "scottish_playoff"
const NORWAY := "norway_step_ladder"
const PLANS := {
	SCOTTISH: {
		"second": "SCH", "top": "SPL", "ladder": [3, 2, 1],
		"names": ["QUARTER-FINAL", "SEMI-FINAL"], "sizes": [4, 12], "top_index": 10,
		"rung": {"penalties": true},
	},
	NORWAY: {
		"second": "OBO", "top": "ELS", "ladder": [5, 4, 3, 2],
		"names": ["ROUND 1", "ROUND 2", "ROUND 3"], "sizes": [6, 14], "top_index": 13,
		"rung": {"legs": 1, "penalties": true},
	},
}


static func format(rules: Dictionary) -> bool:
	return rules.has("playoff_format") and PLANS.has(str(rules["playoff_format"]))


static func runs(season: LeagueSeason, competition_id: String, playoff_format: String) -> bool:
	if not PLANS.has(playoff_format):
		return false
	var plan: Dictionary = PLANS[playoff_format]
	return LeaguePlayoffGate.pair_runs(season, competition_id, str(plan["second"]),
		str(plan["top"]))


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules):
		return {}
	var playoff_format := str(rules["playoff_format"])
	if not runs(season, competition_id, playoff_format):
		return {}
	return _ladder(season, playoff_format, PLANS[playoff_format])


static func _ladder(season: LeagueSeason, playoff_format: String, plan: Dictionary) -> Dictionary:
	var second := str(plan["second"])
	var top := str(plan["top"])
	var ladder: Array = plan["ladder"]
	var names: Array = plan["names"]
	var sizes: Array = plan["sizes"]
	var table: Array = season.record.standings.table(second)
	var top_table: Array = season.record.standings.table(top)
	if table.size() < int(sizes[0]) or top_table.size() < int(sizes[1]):
		return {}
	var climber := LeagueTie.seed_at(table, int(ladder[0]))
	var rounds: Array = []
	for i in range(1, ladder.size()):
		var higher := LeagueTie.seed_at(table, int(ladder[i]))
		var tie := LeagueTie.two_legs(season, second, str(names[i - 1]), higher, climber,
			plan["rung"])
		climber = LeagueTie.side_of([higher, climber], tie)
		rounds.append({"name": str(names[i - 1]), "ties": [tie]})
	var defender := LeagueTie.seed_at(top_table, int(plan["top_index"]))
	var final := LeagueTie.two_legs(season, top, "FINAL", defender, climber, {"penalties": true})
	rounds.append({"name": "FINAL", "ties": [final]})
	var winner := str(final["winner_club_id"])
	var lower_won := winner == str(climber["club_id"])
	var bracket := LeagueTie.bracket(second, playoff_format, rounds, winner)
	bracket["promoted_club_id"] = winner if lower_won else ""
	bracket["relegated_club_id"] = str(defender["club_id"]) if lower_won else ""
	bracket["playoff_winner_club_id"] = winner
	return bracket
