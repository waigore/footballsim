class_name LeagueGroupStage
extends RefCounted


const STAGE := "GS"


static func groups(competition_id: String) -> int:
	return int(LeagueConmebol.group_stage(competition_id).get("groups", 8))


static func size(competition_id: String) -> int:
	return int(LeagueConmebol.group_stage(competition_id).get("size", 4))


static func pots(competition_id: String) -> int:
	return int(LeagueConmebol.group_stage(competition_id).get("pots", 4))


static func field(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, STAGE]):
		out.append(str(row["member_id"]))
	return out


static func draw(season: LeagueSeason, competition_id: String) -> bool:
	if season == null or season.save == null:
		return false
	if has_stage(competition_id):
		return false
	var clubs := field(competition_id)
	var group_count := groups(competition_id)
	var group_size := size(competition_id)
	if clubs.size() != group_count * group_size:
		return false
	var ranked := _ranked(clubs)
	var pots_of := _pots(ranked, pots(competition_id))
	var groups := _assign(pots_of, group_count, group_size, competition_id)
	_install(season, competition_id, groups)
	return true


static func has_stage(competition_id: String) -> bool:
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? AND stage = ? LIMIT 1;",
		[competition_id, STAGE]).is_empty()


static func _ranked(clubs: Array) -> Array:
	var ranking := {}
	for row in PLDatabase.rows(
			"SELECT club_id, score FROM conmebol_club_ranking;"):
		ranking[str(row["club_id"])] = float(row["score"])
	var ranked := clubs.duplicate()
	ranked.sort_custom(func(a: String, b: String) -> bool:
		var sa := float(ranking.get(a, 0.0))
		var sb := float(ranking.get(b, 0.0))
		if not is_equal_approx(sa, sb):
			return sa > sb
		return a < b)
	return ranked


static func _pots(ranked: Array, count: int) -> Array:
	var out: Array = []
	var n := ranked.size()
	var band := int(ceil(float(n) / float(max(count, 1))))
	for p in range(count):
		var slice: Array = []
		for i in range(p * band, mini((p + 1) * band, n)):
			slice.append(str(ranked[i]))
		if not slice.is_empty():
			out.append(slice)
	return out


static func _assign(pots_of: Array, group_count: int, group_size: int,
		competition_id: String) -> Array:
	var groups: Array = []
	for g in range(group_count):
		groups.append([])
	var association := {}
	for club in field(competition_id):
		association[club] = str(PLRepository.shared().club(club).get("country", ""))
	var rng := RandomNumberGenerator.new()
	rng.seed = _seed(competition_id)
	for pot_index in range(pots_of.size()):
		var pot: Array = (pots_of[pot_index] as Array).duplicate()
		_shuffle(pot, rng)
		for club in pot:
			var placed := false
			for g in range(group_count):
				if (groups[g] as Array).size() >= group_size:
					continue
				if pot_index < pots_of.size() - 1 and _clashes(groups[g], str(club), association):
					continue
				(groups[g] as Array).append(str(club))
				placed = true
				break
			if not placed:
				for g in range(group_count):
					if (groups[g] as Array).size() < group_size:
						(groups[g] as Array).append(str(club))
						break
	return groups


static func _clashes(group: Array, club: String, association: Dictionary) -> bool:
	var want := str(association.get(club, ""))
	for other in group:
		if str(association.get(str(other), "")) == want:
			return true
	return false


static func _install(season: LeagueSeason, competition_id: String, groups: Array) -> void:
	var fixtures: Array = []
	var anchors := _anchors(competition_id)
	for g in range(groups.size()):
		var clubs: Array = groups[g]
		var pairs := _double_round_robin(clubs)
		for r in range(pairs.size()):
			var date := str(anchors[mini(r, anchors.size() - 1)])
			var round_pairs: Array = pairs[r]
			for slot in range(round_pairs.size()):
				var pair: Array = round_pairs[slot]
				fixtures.append({
					"id": "%s-%s-%d-%02d-%d" % [competition_id, STAGE, g, r + 1, slot],
					"matchday": r + 1, "kickoff": date,
					"kickoff_time": str(FixtureCalendar.KICKOFF_TIMES[slot % 3]),
					"home": str(pair[0]), "away": str(pair[1]), "stage": STAGE,
				})
	LeagueGroupFixtures.install(competition_id, groups, fixtures)


static func _double_round_robin(clubs: Array) -> Array:
	var first := FixtureCalendar.pairings(clubs)
	var out: Array = first.duplicate()
	for round_rows in first:
		var flipped: Array = []
		for pair in round_rows:
			flipped.append([str(pair[1]), str(pair[0])])
		out.append(flipped)
	return out


static func _anchors(competition_id: String) -> Array:
	var rule := LeagueConmebol.round_rule(competition_id, STAGE)
	var start := str(rule.get("date", "2026-04-07"))
	return FixtureCalendar.round_dates(start, FixtureCalendar.add_days(start, 84), 6, 0)


static func _seed(competition_id: String) -> int:
	var save := LeagueSave.current
	var base := 0
	if save != null:
		base = int(str(save.meta.get("seed", "0")))
	var rng := RandomNumberGenerator.new()
	rng.seed = base + hash(competition_id)
	return rng.seed


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp
