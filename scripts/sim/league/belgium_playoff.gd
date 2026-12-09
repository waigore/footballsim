class_name BelgiumPlayoff
extends RefCounted


const FORMAT := "belgium_playoff"
const TOP := "JP"
const SECOND := "CPL"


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


static func _eligible(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) == ""


static func _eligible_order(table: Array) -> Array:
	var out: Array = []
	for row in table:
		if _eligible(str((row as Dictionary)["club_id"])):
			out.append(row)
	return out


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var table: Array = season.record.standings.table(SECOND)
	if table.size() < 5:
		return {}
	var eligible := _eligible_order(table)
	var auto := int(rules.get("promotion_places", 1))
	var want := int(rules.get("promotion_playoff_places", 4))
	if eligible.size() < auto + want:
		return {}
	var seeds: Array = []
	for i in range(auto, auto + want):
		seeds.append(_seed(eligible[i]))
	var semis: Array = [
		_legs(season, "SEMI-FINAL 1", seeds[0], seeds[3]),
		_legs(season, "SEMI-FINAL 2", seeds[1], seeds[2]),
	]
	var finalists := LeagueTie.higher(LeagueTie.side_of(seeds, semis[0]),
		LeagueTie.side_of(seeds, semis[1]))
	var final := _legs(season, "FINAL", finalists[0], finalists[1])
	var promoted := str(final["winner_club_id"])
	var rounds: Array = [
		{"name": "SEMI-FINALS", "ties": semis},
		{"name": "FINAL", "ties": [final]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, promoted)
	bracket["promoted_club_id"] = promoted
	bracket["relegated_club_id"] = ""
	bracket["playoff_winner_club_id"] = promoted
	return bracket


static func _seed(row: Dictionary) -> Dictionary:
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", 0)), "points": int(row.get("points", 0))}


static func _legs(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	return LeagueTie.two_legs(season, SECOND, label, high, low, {"penalties": true})
