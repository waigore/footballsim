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
	var second_id := str(second["club_id"])
	var top_id := str(top["club_id"])
	var key := "playoffs|%s|BARRAGE|%s|%s" % [SECOND, top_id, second_id]
	var seed := LeagueTie.seed_for(season, SECOND, "BARRAGE", top_id, second_id)
	var conditions := LeagueTie.conditions(season, key)
	var pairings := [[second_id, top_id], [top_id, second_id]]
	var legs: Array = []
	var top_goals := 0
	var second_goals := 0
	for i in range(pairings.size()):
		var home := str(pairings[i][0])
		var away := str(pairings[i][1])
		var model := PoissonModel.new(seed + 1301 + i * 977, home, away,
			str(conditions.get("weather", "clear")), conditions)
		var score := model.sample()
		legs.append({"leg": i + 1, "home": home, "away": away, "home_name": _club_name(home),
			"away_name": _club_name(away), "home_goals": int(score.x), "away_goals": int(score.y)})
		if home == top_id:
			top_goals += int(score.x)
			second_goals += int(score.y)
		else:
			top_goals += int(score.y)
			second_goals += int(score.x)
	var winner := ""
	var decided := "aggregate"
	var pens := Vector2i(-1, -1)
	var extra_time := false
	if top_goals == second_goals:
		var back: Dictionary = legs[legs.size() - 1]
		var et := PoissonModel.extra_time_goals(seed + 4177, str(back["home"]),
			str(back["away"]), conditions, str(conditions.get("weather", "clear")))
		back["home_goals"] = int(back["home_goals"]) + et.x
		back["away_goals"] = int(back["away_goals"]) + et.y
		back["home_extra"] = et.x
		back["away_extra"] = et.y
		back["extra_time"] = true
		extra_time = true
		if str(back["home"]) == top_id:
			top_goals += et.x
			second_goals += et.y
		else:
			top_goals += et.y
			second_goals += et.x
		if top_goals != second_goals:
			winner = top_id if top_goals > second_goals else second_id
			decided = "extra time"
		else:
			pens = LeagueShootout.settle(seed + 7717, top_id, second_id)
			winner = top_id if pens.x > pens.y else second_id
			decided = "penalties"
	else:
		winner = top_id if top_goals > second_goals else second_id
	return LeagueTie.tie_dict(season, "BARRAGE", key, top, second, legs, top_goals,
		second_goals, extra_time, decided, winner, pens)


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
