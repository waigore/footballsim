class_name FrenchLigue2Ladder
extends RefCounted


const FORMAT := "french_ligue2_ladder"
const TOP := "FL"
const SECOND := "FL2"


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
	var second_table: Array = season.record.standings.table(SECOND)
	var top_table: Array = season.record.standings.table(TOP)
	var auto := int(rules.get("promotion_places", 2))
	var places := int(rules.get("promotion_playoff_places", 3))
	if second_table.size() < auto + places:
		return {}
	var third := _seed(second_table, auto)
	var fourth := _seed(second_table, auto + 1)
	var fifth := _seed(second_table, auto + 2)
	var first_playoff := _single(season, "PLAY-OFF 1", fourth, fifth)
	var winner := _side([fourth, fifth], first_playoff)
	var second_playoff := _single(season, "PLAY-OFF 2", third, winner)
	var top_rules := season.save.rules_for(TOP)
	var barrage_place := int(top_rules.get("clubs", 18)) - int(top_rules.get("relegation_places", 2))
	if top_table.size() < barrage_place:
		return {}
	var top_club := _seed(top_table, barrage_place - 1)
	var ladder_winner := _side([third, fourth, fifth], second_playoff)
	var barrage := _barrage(season, ladder_winner, top_club)
	var rounds: Array = [
		{"name": "PLAY-OFF 1", "ties": [first_playoff]},
		{"name": "PLAY-OFF 2", "ties": [second_playoff]},
		{"name": "BARRAGE", "ties": [barrage]},
	]
	var winner_id := str(barrage["winner_club_id"])
	var top_id := str(top_club["club_id"])
	var second_id := str(ladder_winner["club_id"])
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, winner_id)
	var ladder_wins := winner_id == second_id
	bracket["promoted_club_id"] = second_id if ladder_wins else ""
	bracket["relegated_club_id"] = top_id if ladder_wins else ""
	bracket["barrage_winner_club_id"] = winner_id
	return bracket


static func _single(season: LeagueSeason, label: String, high: Dictionary,
		low: Dictionary) -> Dictionary:
	var high_id := str(high["club_id"])
	var low_id := str(low["club_id"])
	var key := "playoffs|%s|%s|%s|%s" % [SECOND, label, high_id, low_id]
	var seed := LeagueTie.seed_for(season, SECOND, label, high_id, low_id)
	var conditions := LeagueTie.conditions(season, key)
	var score := LeagueTie.ninety(seed + 1301, high_id, low_id, conditions)
	var high_goals: int = score.x
	var low_goals: int = score.y
	var pens := Vector2i(-1, -1)
	var winner := high_id
	var decided := "ninety"
	if high_goals == low_goals:
		pens = LeagueShootout.settle(seed + 7717, high_id, low_id)
		winner = high_id if pens.x > pens.y else low_id
		decided = "penalties"
	else:
		winner = high_id if high_goals > low_goals else low_id
	var tie := LeagueTie.tie_dict(season, label, key, high, low, [], high_goals, low_goals,
		false, decided, winner, pens)
	tie["legs"] = [{
		"leg": 1, "home": high_id, "away": low_id, "home_name": _club_name(high_id),
		"away_name": _club_name(low_id), "home_goals": high_goals, "away_goals": low_goals,
	}]
	return tie


static func _barrage(season: LeagueSeason, second: Dictionary, top: Dictionary) -> Dictionary:
	return LeagueTie.aggregate(season, SECOND, "BARRAGE", top, second, 2, {},
		{"shootout": true})


static func _side(seeds: Array, tie: Dictionary) -> Dictionary:
	var winner := str(tie.get("winner_club_id", ""))
	for seed in seeds:
		if str((seed as Dictionary)["club_id"]) == winner:
			return seed
	return seeds[seeds.size() - 1]


static func _seed(table: Array, index: int) -> Dictionary:
	var row: Dictionary = table[maxi(0, mini(index, table.size() - 1))]
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", index + 1)), "points": int(row.get("points", 0))}


static func _club_name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))
