class_name PortugalPlayoff
extends RefCounted


const FORMAT := "portugal_playoff"


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func runs(season: LeagueSeason, competition_id: String) -> bool:
	return LeaguePlayoffGate.above_runs(season, competition_id)


static func _eligible(club_id: String) -> bool:
	return str(PLRepository.shared().club(club_id).get("reserve_of", "")) == ""


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if not format(rules) or not runs(season, competition_id):
		return {}
	var second := competition_id
	var top := LeagueTiers.above(second)
	var second_table: Array = season.record.standings.table(second)
	var top_table: Array = season.record.standings.table(top)
	var auto := int(rules.get("promotion_places", 2))
	var top_rules := season.save.rules_for(top)
	var top_size := int(top_rules.get("clubs", 18))
	var direct_down := int(top_rules.get("relegation_places", 2))
	if second_table.size() < auto + 1 or top_table.size() < top_size:
		return {}
	var challenger := _next_eligible(second_table, auto)
	if challenger.is_empty():
		return {}
	var top_club := LeagueTie.seed_at(top_table, top_size - direct_down - 1)
	var playoff := _two_legs(season, challenger, top_club, second, top)
	var promoted := str(playoff["winner_club_id"])
	var relegated := str(playoff["loser_club_id"])
	var rounds: Array = [
		{"name": "PLAY-OFF", "ties": [playoff]},
	]
	var bracket := LeagueTie.bracket(second, FORMAT, rounds, promoted)
	var second_won := promoted == str(challenger["club_id"])
	bracket["promoted_club_id"] = promoted if second_won else ""
	bracket["relegated_club_id"] = relegated if second_won else ""
	bracket["playoff_winner_club_id"] = promoted
	bracket["leg_order"] = str(playoff.get("leg_order", ""))
	return bracket


static func _next_eligible(table: Array, start: int) -> Dictionary:
	var index := maxi(start, 0)
	while index < table.size():
		if _eligible(str((table[index] as Dictionary)["club_id"])):
			return LeagueTie.seed_at(table, index)
		index += 1
	return {}


static func _two_legs(season: LeagueSeason, second: Dictionary, top: Dictionary,
		league_id: String = "", upper_id: String = "") -> Dictionary:
	var high_id := str(top["club_id"])
	var low_id := str(second["club_id"])
	var league := league_id if league_id != "" else _league_of(second)
	var upper := upper_id if upper_id != "" else _league_of(top)
	var seed := LeagueTie.seed_for(season, league, "PLAY-OFF", high_id, low_id)
	var second_hosts_first := _drawn_order(season, seed)
	var tie := LeagueTie.two_legs(season, league, "PLAY-OFF", top, second,
		{"high_hosts_first": not second_hosts_first, "penalties": true})
	tie["leg_order"] = "%s HOSTS LEG ONE" % (league if second_hosts_first else upper)
	return tie


static func _league_of(row: Dictionary) -> String:
	var league := PLRepository.competition_of(str(row.get("club_id", "")))
	if league != "":
		return league
	return "LP2" if int(row.get("position", 99)) != 1 else "LP1"


static func _drawn_order(_season: LeagueSeason, seed: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	return rng.randi_range(0, 1) == 0
