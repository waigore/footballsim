class_name PolishPlayoff
extends RefCounted


const FORMAT := "poland_pl1"
const TOP := "EKS"
const SECOND := "PL1"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.pair_runs(season, competition_id, SECOND, TOP)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var seeds := LeaguePlayoffGate.seeds(season, SECOND, rules, 4)
	if seeds.size() != 4:
		return {}
	var semis: Array = [
		LeagueTie.knockout_legs(season, SECOND, "SEMI-FINAL 1", seeds[0], seeds[3], 1, true),
		LeagueTie.knockout_legs(season, SECOND, "SEMI-FINAL 2", seeds[1], seeds[2], 1, true),
	]
	var sides := LeagueTie.higher(LeagueTie.side_of([seeds[0], seeds[3]], semis[0]),
		LeagueTie.side_of([seeds[1], seeds[2]], semis[1]))
	var final := LeagueTie.knockout_legs(season, SECOND, "FINAL", sides[0], sides[1], 1, true)
	return LeaguePlayoffGate.promoted_bracket(SECOND, FORMAT, [
		{"name": "SEMI-FINALS", "ties": semis},
		{"name": "FINAL", "ties": [final]},
	], final)
