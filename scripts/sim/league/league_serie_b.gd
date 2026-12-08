class_name LeagueSerieB
extends RefCounted


const FORMAT := "serie_b_six"


static func format(rules: Dictionary) -> bool:
	return str(rules.get("playoff_format", "")) == FORMAT


static func skips(season: LeagueSeason, competition_id: String, rules: Dictionary) -> bool:
	var gap := int(rules.get("promotion_skip_gap", 0))
	if gap <= 0 or season == null or season.record == null:
		return false
	var table: Array = season.record.standings.table(competition_id)
	var up := int(rules.get("promotion_places", 0))
	if table.size() < up + 2:
		return false
	var third := int((table[up] as Dictionary)["points"])
	var fourth := int((table[up + 1] as Dictionary)["points"])
	return third - fourth > gap


static func build(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	var up := int(rules.get("promotion_places", 0))
	var seeds := LeagueTie.seeds(season, competition_id, up,
		int(rules.get("promotion_playoff_places", 0)))
	if seeds.size() < 6:
		return {}
	if skips(season, competition_id, rules):
		return _skipped(season, competition_id, seeds)
	var rounds: Array = []
	var prelims := [
		_preliminary(season, competition_id, "PRELIMINARY 1", seeds[2], seeds[5]),
		_preliminary(season, competition_id, "PRELIMINARY 2", seeds[3], seeds[4]),
	]
	rounds.append({"name": "PRELIMINARIES", "ties": prelims})
	var semis := [
		_two_legs(season, competition_id, rules, "SEMI-FINAL 1", seeds[0],
			_side(seeds, prelims[1]), false),
		_two_legs(season, competition_id, rules, "SEMI-FINAL 2", seeds[1],
			_side(seeds, prelims[0]), false),
	]
	rounds.append({"name": "SEMI-FINALS", "ties": semis})
	var sides: Array = LeagueTie.higher(LeagueTie.side_of(seeds, semis[0]),
		LeagueTie.side_of(seeds, semis[1]))
	var high: Dictionary = sides[0]
	var low: Dictionary = sides[1]
	var final := _two_legs(season, competition_id, rules, "FINAL", high, low,
		int(high["points"]) == int(low["points"]))
	rounds.append({"name": "FINAL", "ties": [final]})
	return LeagueTie.bracket(competition_id, FORMAT, rounds, str(final["winner_club_id"]))


static func playout(season: LeagueSeason, competition_id: String, rules: Dictionary) -> Dictionary:
	if season == null or season.record == null or season.save == null:
		return {}
	if season.save.actives.is_empty() or not season.save.actives.has(competition_id):
		return {}
	if int(rules.get("playout_places", 0)) < 2:
		return {}
	if season.record.fixtures.unplayed() > 0:
		return {}
	var table: Array = season.record.standings.table(competition_id)
	var down := int(rules.get("relegation_places", 0))
	var playout := int(rules.get("playout_places", 0))
	var first := table.size() - down - playout
	if first < 0:
		return {}
	var high: Dictionary = table[first]
	var low: Dictionary = table[first + 1]
	var legs: Array = []
	var high_goals := 0
	var low_goals := 0
	var seed := int(season.rng.seed) + LeagueTie.hash_key("playout|" + competition_id)
	var conditions := LeagueTie.conditions(season, "playout|" + competition_id)
	for i in range(2):
		var high_home := i == 1
		var home := str(high["club_id"]) if high_home else str(low["club_id"])
		var away := str(low["club_id"]) if high_home else str(high["club_id"])
		var score := LeagueTie.ninety(seed + 2063 + i * 883, home, away, conditions)
		legs.append({
			"leg": i + 1, "home": home, "away": away,
			"home_name": LeagueTie.club_name(home), "away_name": LeagueTie.club_name(away),
			"home_goals": score.x, "away_goals": score.y,
		})
		high_goals += score.x if high_home else score.y
		low_goals += score.y if high_home else score.x
	var survivor := str(high["club_id"]) if high_goals >= low_goals else str(low["club_id"])
	var relegated := str(low["club_id"]) if survivor == str(high["club_id"]) else str(high["club_id"])
	var decided := "aggregate" if high_goals != low_goals else "higher place"
	return {
		"id": "playout:" + competition_id,
		"competition": competition_id,
		"name": "%s — PLAY-OUT" % LeagueTie.competition_name(competition_id),
		"high_club_id": str(high["club_id"]),
		"high_club": str(high["club_name"]),
		"high_position": int(high["position"]),
		"low_club_id": str(low["club_id"]),
		"low_club": str(low["club_name"]),
		"low_position": int(low["position"]),
		"legs": legs,
		"high_goals": high_goals,
		"low_goals": low_goals,
		"decided_by": decided,
		"winner_club_id": survivor,
		"winner_club": _club_name(survivor),
		"relegated_club_id": relegated,
		"relegated_club": _club_name(relegated),
		"relegated_position": int(low["position"]) if relegated == str(low["club_id"]) \
			else int(high["position"]),
		"text": "%s %d – %d %s — %s %s" % [
			str(high["club_name"]), high_goals, low_goals, str(low["club_name"]),
			_club_name(relegated), "relegated",
		],
	}


static func playouts(season: LeagueSeason) -> Dictionary:
	var out := {}
	if season == null or season.save == null:
		return out
	for cid in season.save.actives:
		var tie := playout(season, str(cid), season.save.rules_for(str(cid)))
		if not tie.is_empty():
			out[str(cid)] = tie
	return out


static func _skipped(season: LeagueSeason, competition_id: String, seeds: Array) -> Dictionary:
	var third: Dictionary = seeds[0]
	var fourth: Dictionary = seeds[1]
	var club_id := str(third["club_id"])
	return {
		"id": "playoffs:" + competition_id,
		"competition": competition_id,
		"format": FORMAT,
		"skipped": true,
		"name": "%s — PLAY-OFFS" % LeagueTie.competition_name(competition_id),
		"rounds": [],
		"winner_club_id": club_id,
		"winner_club": _club_name(club_id),
		"runner_up_club_id": str(fourth["club_id"]),
		"runner_up_club": _club_name(str(fourth["club_id"])),
		"text": "%s go up on the 14-point rule" % _club_name(club_id),
	}


static func _preliminary(season: LeagueSeason, competition_id: String,
		label: String, high: Dictionary, low: Dictionary) -> Dictionary:
	return LeagueTie.one_leg(season, competition_id, label, high, low)


static func _two_legs(season: LeagueSeason, competition_id: String, rules: Dictionary,
		label: String, high: Dictionary, low: Dictionary, equal_points: bool) -> Dictionary:
	if not equal_points:
		return LeagueTie.aggregate(season, competition_id, label, high, low, 2, rules)
	var key := "serie_b|%s|%s|%s|%s" % [competition_id, label, str(high["club_id"]),
		str(low["club_id"])]
	return LeagueTie.two_legs(season, competition_id, label, high, low,
		{"rules": rules, "penalties": true, "conditions_key": key})


static func _side(seeds: Array, tie: Dictionary) -> Dictionary:
	return LeagueTie.side_of(seeds, tie)


static func _club_name(club_id: String) -> String:
	return LeagueTie.club_name(club_id)
