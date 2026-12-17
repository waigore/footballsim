class_name TurkeyPlayoff
extends RefCounted


const FORMAT := "turkey_playoff"
const TOP := "TSL"
const SECOND := "TL1"
const FINAL_VENUE := "Atatürk Olympic Stadium"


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
	var want := int(rules.get("promotion_playoff_places", 5))
	if want < 5 or table.size() < auto + want:
		return {}
	var seeds: Array = []
	for i in range(auto, auto + want):
		seeds.append(_seed(table[i]))
	var third: Dictionary = seeds[0]
	var fourth: Dictionary = seeds[1]
	var fifth: Dictionary = seeds[2]
	var sixth: Dictionary = seeds[3]
	var seventh: Dictionary = seeds[4]
	var qf_one := LeagueTie.knockout_legs(season, SECOND, "QUARTER-FINAL 1", fourth, seventh,
		1, true, str(fourth["club_id"]))
	var qf_two := LeagueTie.knockout_legs(season, SECOND, "QUARTER-FINAL 2", fifth, sixth,
		1, true, str(fifth["club_id"]))
	var qf_one_winner := LeagueTie.side_of(seeds, qf_one)
	var qf_two_winner := LeagueTie.side_of(seeds, qf_two)
	var semi_sides := LeagueTie.higher(qf_one_winner, qf_two_winner)
	var semi := LeagueTie.two_legs(season, SECOND, "SEMI-FINAL", semi_sides[0], semi_sides[1],
		{"penalties": true, "high_hosts_first": false})
	var semi_winner := LeagueTie.side_of(seeds, semi)
	var final := LeagueTie.knockout_legs(season, SECOND, "FINAL", third, semi_winner,
		1, true, str(third["club_id"]), true)
	final["venue"] = FINAL_VENUE
	final["neutral"] = true
	var winner := str(final["winner_club_id"])
	var rounds: Array = [
		{"name": "QUARTER-FINALS", "ties": [qf_one, qf_two]},
		{"name": "SEMI-FINAL", "ties": [semi]},
		{"name": "FINAL", "ties": [final]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner)
	bracket["promoted_club_id"] = winner
	bracket["relegated_club_id"] = ""
	bracket["playoff_winner_club_id"] = winner
	return bracket


static func _seed(row: Dictionary) -> Dictionary:
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", 0)), "points": int(row.get("points", 0))}
