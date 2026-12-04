class_name LeagueSegunda
extends RefCounted


const FORMAT := "segunda_four_two_leg"
const PLACES := 4


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String, rules: Dictionary) -> bool:
	if not format(rules):
		return false
	return LeaguePlayoffs.runs(season, competition_id)


static func eligible(season: LeagueSeason, competition_id: String) -> Array:
	var out: Array = []
	if season == null or season.record == null:
		return out
	for row in season.record.standings.table(competition_id):
		var club: Dictionary = row
		var club_id := str(club["club_id"])
		if str(PLRepository.shared().club(club_id).get("reserve_of", "")) != "":
			continue
		out.append({
			"club_id": club_id, "name": str(club["club_name"]),
			"position": int(club["position"]), "points": int(club["points"]),
		})
	return out


static func automatic(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Array:
	var out: Array = []
	for seed in ladder(season, competition_id, rules)["automatic"]:
		out.append(str((seed as Dictionary)["club_id"]))
	return out


static func ladder(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	var seeds := eligible(season, competition_id)
	var up := mini(int(rules.get("promotion_places", 0)), seeds.size())
	var places := mini(up + int(rules.get("promotion_playoff_places", 0)), seeds.size())
	return {"automatic": seeds.slice(0, up), "playoff": seeds.slice(up, places)}


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not runs(season, competition_id, rules):
		return {}
	var up := int(rules.get("promotion_places", 0))
	var places := int(rules.get("promotion_playoff_places", 0))
	if places < PLACES:
		return {}
	var seeds := eligible(season, competition_id)
	if seeds.size() < up + PLACES:
		return {}
	var four: Array = seeds.slice(up, up + PLACES)
	var semis := [
		_tie(season, competition_id, "SEMI-FINAL 1", four[0], four[3]),
		_tie(season, competition_id, "SEMI-FINAL 2", four[1], four[2]),
	]
	var rounds: Array = [{"name": "SEMI-FINALS", "ties": semis}]
	var sides: Array = LeagueTie.higher(LeagueTie.side_of(four, semis[0]),
		LeagueTie.side_of(four, semis[1]))
	var final := _tie(season, competition_id, "FINAL", sides[0], sides[1])
	rounds.append({"name": "FINAL", "ties": [final]})
	return LeagueTie.bracket(competition_id, FORMAT, rounds, str(final["winner_club_id"]))


static func _tie(season: LeagueSeason, competition_id: String, label: String,
		high: Dictionary, low: Dictionary) -> Dictionary:
	return LeagueTie.aggregate(season, competition_id, label, high, low, 2)


static func _side(seeds: Array, club_id: String) -> Dictionary:
	return LeagueTie.side(seeds, club_id)
