class_name LeagueContinentalDrops
extends RefCounted


static func losers(competition_id: String, round_id: String) -> Array:
	var cached: Variant = LeagueTieStore.QuietCache.losers_for(competition_id, round_id)
	if cached != null:
		return (cached as Array).duplicate()
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT home_club_id, away_club_id, winner_club_id FROM cup_tie "
			+ "WHERE competition_id = ? AND round_id = ? AND winner_club_id <> '' "
			+ "ORDER BY tie_index;", [competition_id, round_id]):
		var winner := str(row["winner_club_id"])
		out.append(str(row["away_club_id"]) if winner == str(row["home_club_id"])
			else str(row["home_club_id"]))
	return out


static func losers_by_round(competition_ids: Array) -> Dictionary:
	var out := {}
	if competition_ids.is_empty():
		return out
	for row in PLDatabase.select_in(
			"SELECT competition_id, round_id, home_club_id, away_club_id, winner_club_id "
			+ "FROM cup_tie WHERE", "competition_id", competition_ids,
			" AND winner_club_id <> '' ORDER BY competition_id, round_id, tie_index;"):
		var competition_id := str(row["competition_id"])
		var round_id := str(row["round_id"])
		var winner := str(row["winner_club_id"])
		var by_round: Dictionary = out.get(competition_id, {})
		var losers_row: Array = by_round.get(round_id, [])
		losers_row.append(str(row["away_club_id"]) if winner == str(row["home_club_id"])
			else str(row["home_club_id"]))
		by_round[round_id] = losers_row
		out[competition_id] = by_round
	return out


static func dropped_into(competition_id: String, round_id: String) -> Array:
	return LeagueMembership.members(competition_id, "drop:" + round_id)


static func add_drop(competition_id: String, round_id: String, club_id: String) -> void:
	LeagueMembership.add_roles([[competition_id, club_id, "drop:" + round_id]], false)


static func route(competition_id: String, round_id: String, rules: Array) -> void:
	route_clubs(rules, losers(competition_id, round_id))


static func route_clubs(rules: Array, out_goers: Array) -> void:
	var at := 0
	for row in rules:
		var target := str((row as Dictionary).get("to", ""))
		var target_round := str((row as Dictionary).get("round", ""))
		var count := int((row as Dictionary).get("count", 0))
		for i in range(count):
			if at >= out_goers.size():
				break
			add_drop(target, target_round, str(out_goers[at]))
			at += 1


static func pool(competition_id: String, round_id: String, rule: Dictionary,
		entrants: Array) -> Array:
	var pool: Array = []
	for feeder in (rule.get("feeds", []) as Array):
		pool.append_array(LeagueTieStore.winners(competition_id, str(feeder)))
	pool.append_array(entrants)
	pool.append_array(dropped_into(competition_id, round_id))
	return pool
