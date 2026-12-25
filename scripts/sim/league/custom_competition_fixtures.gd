class_name CustomCompetitionFixtures
extends RefCounted


static func custom_fixtures(_mode: String, rules: Dictionary, seed: int,
		competition_id: String) -> Array:
	var clubs := LeagueMembership.members(competition_id, "member")
	if clubs.is_empty():
		return []
	if ArgentinaSchedule.is_zoned(competition_id, rules):
		return ArgentinaSchedule.build(competition_id, rules, seed)
	if LeagueGroups.grouped(rules):
		var split := group_split(competition_id, rules)
		return _group_fixtures(competition_id, rules, seed, split)
	if RulesSplit.handles(competition_id, rules):
		var after := int(rules.get("split_after", 0))
		var capped := rules.duplicate(true)
		capped["fill_to_matchdays"] = true
		capped["matchdays"] = after
		var out: Array = []
		for row in FixtureCalendar.generate(clubs, capped, seed, competition_id):
			if int((row as Dictionary).get("matchday", 0)) <= after:
				out.append(row)
		return out
	return FixtureCalendar.generate(clubs, rules, seed, competition_id)


static func group_split(competition_id: String, rules: Dictionary) -> Array:
	var clubs := LeagueMembership.members(competition_id, "member")
	return LeagueGroups.split(clubs, maxi(int(rules.get("groups", 1)), 1))


static func _group_fixtures(competition_id: String, rules: Dictionary, seed: int,
		split: Array) -> Array:
	var count := maxi(int(rules.get("groups", 1)), 1)
	var letter_of := LeagueGroups.letters(count)
	var fixtures: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var start := str(rules.get("season_start", "2026-08-21"))
	var end := str(rules.get("season_end", "2027-05-30"))
	var midweek := int(rules.get("midweek_matchdays", 6))
	for g in range(count):
		var ids: Array = (split[g] as Array).duplicate()
		_shuffle_ids(ids, rng)
		var pairs := FixtureCalendar.pairings(ids)
		var rounds: Array = pairs.duplicate(true)
		for pair in pairs:
			var mirrored: Array = []
			for seat in pair:
				mirrored.append([str((seat as Array)[1]), str((seat as Array)[0])])
			rounds.append(mirrored)
		var dates := FixtureCalendar.round_dates(start, end, rounds.size(), midweek)
		for r in range(rounds.size()):
			var round_pairs: Array = rounds[r]
			var date: String = dates[mini(r, dates.size() - 1)]
			for k in range(round_pairs.size()):
				var match: Array = round_pairs[k]
				fixtures.append({
					"id": "%s-%s-%02d-%d" % [competition_id.to_lower(), letter_of[g], r + 1, k],
					"matchday": r + 1, "kickoff": date,
					"kickoff_time": str(FixtureCalendar.KICKOFF_TIMES[k
						% FixtureCalendar.KICKOFF_TIMES.size()]),
					"home": str(match[0]), "away": str(match[1]),
				})
	fixtures.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a["kickoff"]) != str(b["kickoff"]):
			return str(a["kickoff"]) < str(b["kickoff"])
		return str(a["id"]) < str(b["id"]))
	return fixtures


static func _shuffle_ids(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp
