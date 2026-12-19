class_name TurkeyPlayoff
extends RefCounted


const FORMAT := "turkey_playoff"
const TOP := "TSL"
const SECOND := "TL1"
const VENUE := "Atatürk Olympic Stadium"


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null or season.record == null:
		return false
	if competition_id != SECOND:
		return false
	if not season.save.actives.has(TOP) or not season.save.actives.has(SECOND):
		return false
	return season.record.fixtures.unplayed() == 0


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var table: Array = season.record.standings.table(SECOND)
	var auto := int(rules.get("promotion_places", 2))
	var places := int(rules.get("promotion_playoff_places", 5))
	if table.size() < auto + places:
		return {}
	var third := LeagueTie.seed_at(table, auto)
	var fourth := LeagueTie.seed_at(table, auto + 1)
	var fifth := LeagueTie.seed_at(table, auto + 2)
	var sixth := LeagueTie.seed_at(table, auto + 3)
	var seventh := LeagueTie.seed_at(table, auto + 4)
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
	var winner := str(final["winner_club_id"])
	var rounds: Array = [
		{"name": "QUARTER-FINALS", "ties": [qf_high, qf_low]},
		{"name": "SEMI-FINAL", "ties": [semi]},
		{"name": "FINAL", "ties": [final]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner)
	bracket["promoted_club_id"] = winner
	bracket["playoff_winner_club_id"] = winner
	return bracket
