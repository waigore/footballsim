class_name PortugalPlayoff
extends RefCounted


const FORMAT := "portugal_playoff"
const TOP := "LP1"
const SECOND := "LP2"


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


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second_table: Array = season.record.standings.table(SECOND)
	var top_table: Array = season.record.standings.table(TOP)
	var auto := int(rules.get("promotion_places", 2))
	var top_rules := season.save.rules_for(TOP)
	var top_size := int(top_rules.get("clubs", 18))
	var direct_down := int(top_rules.get("relegation_places", 2))
	if second_table.size() < auto + 1 or top_table.size() < top_size:
		return {}
	var challenger := _next_eligible(second_table, auto)
	if challenger.is_empty():
		return {}
	var top_club := _seed(top_table, top_size - direct_down - 1)
	var playoff := _two_legs(season, challenger, top_club)
	var promoted := str(playoff["winner_club_id"])
	var relegated := str(playoff["loser_club_id"])
	var rounds: Array = [
		{"name": "PLAY-OFF", "ties": [playoff]},
	]
	var bracket := LeagueTie.bracket(SECOND, FORMAT, rounds, promoted)
	var second_won := promoted == str(challenger["club_id"])
	bracket["promoted_club_id"] = promoted if second_won else ""
	bracket["relegated_club_id"] = relegated if second_won else ""
	bracket["playoff_winner_club_id"] = promoted
	bracket["leg_order"] = str(playoff.get("leg_order", ""))
	return bracket


static func _seed(table: Array, index: int) -> Dictionary:
	var row: Dictionary = table[maxi(0, mini(index, table.size() - 1))]
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", index + 1)), "points": int(row.get("points", 0))}


static func _next_eligible(table: Array, start: int) -> Dictionary:
	var index := maxi(start, 0)
	while index < table.size():
		var row: Dictionary = table[index]
		if _eligible(str(row["club_id"])):
			return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
				"position": int(row.get("position", index + 1)),
				"points": int(row.get("points", 0))}
		index += 1
	return {}


static func _two_legs(season: LeagueSeason, second: Dictionary, top: Dictionary) -> Dictionary:
	var second_id := str(second["club_id"])
	var top_id := str(top["club_id"])
	var key := "playoffs|%s|PLAY-OFF|%s|%s" % [SECOND, top_id, second_id]
	var seed := LeagueTie.seed_for(season, SECOND, "PLAY-OFF", top_id, second_id)
	var conditions := LeagueTie.conditions(season, key)
	var second_hosts_first := _drawn_order(season, seed)
	var pairings: Array = [[second_id, top_id], [top_id, second_id]]
	if not second_hosts_first:
		pairings = [[top_id, second_id], [second_id, top_id]]
	var legs: Array = []
	var top_goals := 0
	var second_goals := 0
	for i in range(pairings.size()):
		var home := str((pairings[i] as Array)[0])
		var away := str((pairings[i] as Array)[1])
		var model := PoissonModel.new(seed + 1301 + i * 977, home, away,
			str(conditions.get("weather", "clear")), conditions)
		var score := model.sample()
		legs.append({"leg": i + 1, "home": home, "away": away,
			"home_name": _club_name(home), "away_name": _club_name(away),
			"home_goals": int(score.x), "away_goals": int(score.y)})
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
	var tie := LeagueTie.tie_dict(season, "PLAY-OFF", key, top, second, legs, top_goals,
		second_goals, extra_time, decided, winner, pens)
	tie["leg_order"] = "LP2 HOSTS LEG ONE" if second_hosts_first else "LP1 HOSTS LEG ONE"
	return tie


static func _drawn_order(season: LeagueSeason, seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng.randi_range(0, 1) == 0


static func _club_name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))
