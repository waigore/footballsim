class_name LeagueTie
extends RefCounted


static func seed_for(season: LeagueSeason, competition_id: String, label: String,
		high_id: String, low_id: String) -> int:
	var key := "%s|%s|%s|%s" % [competition_id, label, high_id, low_id]
	return int(season.rng.seed) + hash_key(key)


static func hash_key(key: String) -> int:
	var h := 0
	for i in range(key.length()):
		h = int((h * 31 + key.unicode_at(i)) % 2147483647)
	return h


static func ninety(seed: int, home: String, away: String,
		conditions: Dictionary = {}) -> Vector2i:
	return PoissonModel.new(seed, home, away, str(conditions.get("weather", "clear")),
		conditions).sample()


static func extra_time_goals(seed: int, home: String, away: String,
		conditions: Dictionary, home_xi: Array = [], away_xi: Array = []) -> Vector2i:
	return PoissonModel.extra_time_goals(seed + 4177, home, away, conditions,
		str(conditions.get("weather", "clear")), home_xi, away_xi)


static func shootout(seed: int, home: String, away: String) -> Vector2i:
	return LeagueShootout.settle(seed + 7717, home, away)


static func conditions(season: LeagueSeason, key: String, venue: String = "") -> Dictionary:
	var out := FixtureConditions.of(int(season.rng.seed), key, str(season.save.current_date()))
	if venue != "":
		out["home"] = float(out.get("home", 1.0)) * LeagueCupTie.neutral_factor("home")
		out["away"] = float(out.get("away", 1.0)) * LeagueCupTie.neutral_factor("away")
	return out


static func aggregate(season: LeagueSeason, competition_id: String, label: String,
		high: Dictionary, low: Dictionary, legs: int, rules: Dictionary = {}) -> Dictionary:
	return two_legs(season, competition_id, label, high, low,
		{"legs": legs, "rules": rules})


static func two_legs(season: LeagueSeason, competition_id: String, label: String,
		high: Dictionary, low: Dictionary, options: Dictionary = {}) -> Dictionary:
	var legs := int(options.get("legs", 2))
	var high_hosts_first := bool(options.get("high_hosts_first", false))
	var rules: Dictionary = options.get("rules", {})
	var pens_law := bool(options.get("penalties", false))
	var high_id := str(high["club_id"])
	var low_id := str(low["club_id"])
	var seed := seed_for(season, competition_id, label, high_id, low_id)
	var key := str(options.get("conditions_key", "playoffs|%s|%s|%s|%s" % [competition_id, label,
		high_id, low_id]))
	var conditions := conditions(season, key)
	var played: Array = []
	var high_goals := 0
	var low_goals := 0
	var high_points := 0
	var low_points := 0
	var points_law := not rules.is_empty()
	for i in range(legs):
		var high_home := i == 0 if high_hosts_first else i == 1 or legs == 1
		var home := high_id if high_home else low_id
		var away := low_id if high_home else high_id
		var score := ninety(seed + 1301 + i * 977, home, away, conditions)
		var high_for: int = score.x if high_home else score.y
		var low_for: int = score.y if high_home else score.x
		if points_law:
			high_points += LeagueRules.points(high_for, low_for, rules)
			low_points += LeagueRules.points(low_for, high_for, rules)
		high_goals += high_for
		low_goals += low_for
		played.append({"leg": i + 1, "home": home, "away": away,
			"home_name": club_name(home), "away_name": club_name(away),
			"home_goals": score.x, "away_goals": score.y})
	var winner := ""
	var decided := "points" if points_law else "aggregate"
	var extra_time := false
	var pens := Vector2i(-1, -1)
	if points_law and high_points != low_points:
		winner = high_id if high_points > low_points else low_id
	elif high_goals != low_goals:
		winner = high_id if high_goals > low_goals else low_id
		if points_law:
			decided = "goal difference"
	else:
		var back: Dictionary = played[played.size() - 1]
		var et := extra_time_goals(seed, str(back["home"]), str(back["away"]), conditions)
		back["home_goals"] = int(back["home_goals"]) + et.x
		back["away_goals"] = int(back["away_goals"]) + et.y
		back["home_extra"] = et.x
		back["away_extra"] = et.y
		back["extra_time"] = true
		extra_time = true
		high_goals += et.x if str(back["home"]) == high_id else et.y
		low_goals += et.y if str(back["home"]) == high_id else et.x
		if high_goals != low_goals:
			winner = high_id if high_goals > low_goals else low_id
			decided = "extra time"
		elif points_law or pens_law:
			decided = "penalties"
			pens = shootout(seed, high_id, low_id)
			winner = high_id if pens.x > pens.y else low_id
		else:
			decided = "higher place"
			winner = high_id
	return tie_dict(season, label, key, high, low, played, high_goals, low_goals, extra_time,
		decided, winner, pens)


static func knockout_legs(season: LeagueSeason, competition_id: String, label: String,
		high: Dictionary, low: Dictionary, legs: int, extra_time: bool,
		first_home: String = "", venue: String = "") -> Dictionary:
	var high_id := str(high["club_id"])
	var low_id := str(low["club_id"])
	var key := "playoffs|%s|%s|%s|%s" % [competition_id, label, high_id, low_id]
	var seed := seed_for(season, competition_id, label, high_id, low_id)
	var conditions := conditions(season, key, venue)
	var played: Array = []
	var high_goals := 0
	var low_goals := 0
	for pair in leg_pairings(high_id, low_id, legs, first_home):
		var home := str((pair as Array)[0])
		var away := str((pair as Array)[1])
		var score := ninety(seed + 1301 + played.size() * 977, home, away, conditions)
		played.append({"leg": played.size() + 1, "home": home, "away": away,
			"home_name": club_name(home), "away_name": club_name(away),
			"home_goals": int(score.x), "away_goals": int(score.y)})
		if home == high_id:
			high_goals += int(score.x)
			low_goals += int(score.y)
		else:
			high_goals += int(score.y)
			low_goals += int(score.x)
	var decided := "aggregate" if legs > 1 else "ninety"
	var played_extra := false
	var pens := Vector2i(-1, -1)
	if high_goals == low_goals and extra_time:
		var back: Dictionary = played[played.size() - 1]
		var et := extra_time_goals(seed, str(back["home"]), str(back["away"]), conditions)
		back["home_goals"] = int(back["home_goals"]) + et.x
		back["away_goals"] = int(back["away_goals"]) + et.y
		back["home_extra"] = et.x
		back["away_extra"] = et.y
		back["extra_time"] = true
		played_extra = true
		if str(back["home"]) == high_id:
			high_goals += et.x
			low_goals += et.y
		else:
			high_goals += et.y
			low_goals += et.x
		decided = "extra time"
	if high_goals == low_goals:
		pens = shootout(seed, high_id, low_id)
		decided = "penalties"
	var winner := high_id if high_goals > low_goals else low_id
	if pens.x >= 0:
		winner = high_id if pens.x > pens.y else low_id
	return tie_dict(season, label, key, high, low, played, high_goals, low_goals,
		played_extra, decided, winner, pens)


static func leg_pairings(high_id: String, low_id: String, legs: int,
		first_home: String) -> Array:
	var first := first_home
	if first == "":
		first = high_id if legs == 1 else low_id
	var second := low_id if first == high_id else high_id
	var out: Array = []
	for i in range(legs):
		out.append([first, second] if i % 2 == 0 else [second, first])
	return out


static func one_leg(season: LeagueSeason, competition_id: String, label: String,
		high: Dictionary, low: Dictionary) -> Dictionary:
	var seed := seed_for(season, competition_id, label, str(high["club_id"]),
		str(low["club_id"]))
	var conditions := conditions(season, "playoffs|%s|%s|%s|%s" % [competition_id, label,
		str(high["club_id"]), str(low["club_id"])])
	var score := ninety(seed + 1301, str(high["club_id"]), str(low["club_id"]), conditions)
	var high_goals: int = score.x
	var low_goals: int = score.y
	var extra_time := false
	var decided := "ninety"
	if high_goals == low_goals:
		var et := extra_time_goals(seed, str(high["club_id"]), str(low["club_id"]), conditions)
		high_goals += et.x
		low_goals += et.y
		extra_time = true
		decided = "extra time" if high_goals != low_goals else "higher place"
	var winner := str(high["club_id"]) if high_goals >= low_goals else str(low["club_id"])
	var done := tie_dict(season, label, "playoffs|%s|%s|%s|%s" % [competition_id, label,
		str(high["club_id"]), str(low["club_id"])], high, low, [], high_goals, low_goals,
		extra_time, decided, winner, Vector2i(-1, -1))
	var leg := {"leg": 1, "home": str(high["club_id"]), "away": str(low["club_id"]),
		"home_name": club_name(str(high["club_id"])),
		"away_name": club_name(str(low["club_id"])),
		"home_goals": high_goals, "away_goals": low_goals}
	if extra_time:
		leg["extra_time"] = true
		leg["home_extra"] = high_goals - score.x
		leg["away_extra"] = low_goals - score.y
	done["legs"] = [leg]
	return done


static func tie_text(high: Dictionary, low: Dictionary, high_goals: int, low_goals: int,
		extra_time: bool, decided: String, pens: Vector2i) -> String:
	var text := "%s %d – %d %s" % [str(high["name"]), high_goals, low_goals,
		str(low["name"])]
	if pens.x >= 0:
		text += " (%d–%d pens)" % [pens.x, pens.y]
	elif decided == "higher place":
		text += " (higher place)"
	elif extra_time:
		text += " (extra time)"
	return text


static func tie_dict(season: LeagueSeason, label: String, conditions_key: String,
		high: Dictionary, low: Dictionary, legs: Array, high_goals: int, low_goals: int,
		extra_time: bool, decided: String, winner: String, pens: Vector2i) -> Dictionary:
	var loser := str(low["club_id"]) if winner == str(high["club_id"]) else str(high["club_id"])
	return {
		"label": label, "home": str(high["club_id"]), "away": str(low["club_id"]),
		"home_name": str(high["name"]), "away_name": str(low["name"]),
		"home_position": int(high["position"]), "away_position": int(low["position"]),
		"legs": legs, "home_goals": high_goals, "away_goals": low_goals,
		"pens_home": pens.x, "pens_away": pens.y, "extra_time": extra_time,
		"decided_by": decided, "winner_club_id": winner, "winner_club": club_name(winner),
		"loser_club_id": loser, "loser_club": club_name(loser),
		"conditions_key": conditions_key,
		"text": tie_text(high, low, high_goals, low_goals, extra_time, decided, pens),
	}


static func side(seeds: Array, club_id: String) -> Dictionary:
	for seed in seeds:
		if str((seed as Dictionary)["club_id"]) == club_id:
			return seed
	return seeds[seeds.size() - 1]


static func side_of(seeds: Array, tie: Dictionary) -> Dictionary:
	return side(seeds, str(tie["winner_club_id"]))


static func higher(one: Dictionary, two: Dictionary) -> Array:
	var high := one if int(one["position"]) < int(two["position"]) else two
	var low := two if high == one else one
	return [high, low]


static func seed_at(table: Array, index: int) -> Dictionary:
	var row: Dictionary = table[maxi(0, mini(index, table.size() - 1))]
	return {"club_id": str(row["club_id"]), "name": str(row.get("club_name", "")),
		"position": int(row.get("position", index + 1)), "points": int(row.get("points", 0))}


static func seed_by_club_id(table: Array, club_id: String,
		extra: Dictionary = {}) -> Dictionary:
	var seed := {"club_id": club_id, "name": club_name(club_id), "position": 99, "points": 0}
	for row in table:
		if str((row as Dictionary)["club_id"]) != club_id:
			continue
		seed = {"club_id": club_id, "name": str((row as Dictionary)["club_name"]),
			"position": int((row as Dictionary).get("position", 0)),
			"points": int((row as Dictionary).get("points", 0))}
		break
	seed.merge(extra, true)
	return seed


static func seeds(season: LeagueSeason, competition_id: String, up: int,
		places: int) -> Array:
	var out: Array = []
	if season == null or season.record == null:
		return out
	var table: Array = season.record.standings.table(competition_id)
	for i in range(up, mini(up + places, table.size())):
		var row: Dictionary = table[i]
		out.append({"club_id": str(row["club_id"]), "name": str(row["club_name"]),
			"position": i + 1, "points": int(row["points"])})
	return out


static func seed_row(table: Array, index: int) -> Dictionary:
	return seed_at(table, index)


static func bracket(competition_id: String, format: String, rounds: Array,
		winner: String) -> Dictionary:
	var loser := ""
	var last: Array = (rounds[rounds.size() - 1] as Dictionary)["ties"]
	if not last.is_empty():
		var final_tie: Dictionary = last[0]
		loser = str(final_tie["home"]) if str(final_tie["winner_club_id"]) \
			== str(final_tie["away"]) else str(final_tie["away"])
	return {
		"id": "playoffs:" + competition_id,
		"competition": competition_id,
		"format": format,
		"name": "%s — PLAY-OFFS" % competition_name(competition_id),
		"rounds": rounds,
		"winner_club_id": winner,
		"winner_club": club_name(winner),
		"runner_up_club_id": loser,
		"runner_up_club": club_name(loser),
		"text": "%s beat %s in the final" % [club_name(winner), club_name(loser)],
	}


static func competition_name(competition_id: String) -> String:
	return PLRepository.shared().competition_name(competition_id)


static func club_name(club_id: String) -> String:
	var found := PLRepository.shared().club_name(club_id)
	return found if found != "" else club_id