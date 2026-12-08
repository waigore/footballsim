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
	var seed := LeagueTie.seed_for(season, SECOND, "PLAY-OFF", top_id, second_id)
	var second_hosts_first := _drawn_order(season, seed)
	var tie := LeagueTie.aggregate(season, SECOND, "PLAY-OFF", top, second, 2, {}, {
		"shootout": true,
		"first_home": second_id if second_hosts_first else top_id,
	})
	tie["leg_order"] = "LP2 HOSTS LEG ONE" if second_hosts_first else "LP1 HOSTS LEG ONE"
	return tie


static func _drawn_order(season: LeagueSeason, seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng.randi_range(0, 1) == 0


static func _club_name(club_id: String) -> String:
	return str(PLRepository.shared().club(club_id).get("name", club_id))
