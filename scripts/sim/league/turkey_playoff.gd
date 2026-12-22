class_name TurkeyPlayoff
extends RefCounted


const FORMAT := "turkey_playoff"
const TOP := "TSL"
const SECOND := "TL1"
const VENUE := "Atatürk Olympic Stadium"


static func format(rules: Dictionary) -> bool:
	return LeaguePlayoffGate.format(rules, FORMAT)


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.pair_runs(season, competition_id, SECOND, TOP)


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var seeds := LeaguePlayoffGate.seeds(season, SECOND, rules, 5)
	if seeds.size() < 5:
		return {}
	var third: Dictionary = seeds[0]
	var fourth: Dictionary = seeds[1]
	var fifth: Dictionary = seeds[2]
	var sixth: Dictionary = seeds[3]
	var seventh: Dictionary = seeds[4]
	var qf_high := LeagueTie.knockout_legs(season, SECOND, "QUARTER-FINAL 1",
		fourth, seventh, 1, true)
	var qf_low := LeagueTie.knockout_legs(season, SECOND, "QUARTER-FINAL 2",
		fifth, sixth, 1, true)
	var winners: Array = [
		LeagueTie.side_of([fourth, seventh], qf_high),
		LeagueTie.side_of([fifth, sixth], qf_low),
	]
	var sides := LeagueTie.higher(winners[0], winners[1])
	var semi := LeagueTie.two_legs(season, SECOND, "SEMI-FINAL", sides[0], sides[1],
		{"penalties": true})
	var semi_winner := LeagueTie.side_of(sides, semi)
	var final_sides := LeagueTie.higher(third, semi_winner)
	var final := LeagueTie.knockout_legs(season, SECOND, "FINAL", final_sides[0],
		final_sides[1], 1, true, "", VENUE)
	final["venue"] = VENUE
	return LeaguePlayoffGate.promoted_bracket(SECOND, FORMAT, [
		{"name": "QUARTER-FINALS", "ties": [qf_high, qf_low]},
		{"name": "SEMI-FINAL", "ties": [semi]},
		{"name": "FINAL", "ties": [final]},
	], final)
