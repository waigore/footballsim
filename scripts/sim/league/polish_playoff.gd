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
	var table: Array = season.record.standings.table(SECOND)
	var auto := int(rules.get("promotion_places", 2))
	var places := int(rules.get("promotion_playoff_places", 4))
	if places != 4 or table.size() < auto + places:
		return {}
	var third := LeagueTie.seed_at(table, auto)
	var fourth := LeagueTie.seed_at(table, auto + 1)
	var fifth := LeagueTie.seed_at(table, auto + 2)
	var sixth := LeagueTie.seed_at(table, auto + 3)
	var semi_one := LeagueTie.knockout_legs(season, SECOND, "SEMI-FINAL 1", third, sixth, 1, true)
	var semi_two := LeagueTie.knockout_legs(season, SECOND, "SEMI-FINAL 2", fourth, fifth, 1, true)
	var final_sides := LeagueTie.higher(LeagueTie.side_of([third, sixth], semi_one),
		LeagueTie.side_of([fourth, fifth], semi_two))
	var final := LeagueTie.knockout_legs(season, SECOND, "FINAL", final_sides[0],
		final_sides[1], 1, true)
	var winner := str(final["winner_club_id"])
	var rounds: Array = [
		{"name": "SEMI-FINALS", "ties": [semi_one, semi_two]},
		{"name": "FINAL", "ties": [final]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner)
	bracket["promoted_club_id"] = winner
	bracket["playoff_winner_club_id"] = winner
	return bracket
