class_name ArgentinaSchedule
extends RefCounted


static func is_zoned(competition_id: String, rules: Dictionary = {}) -> bool:
	return int(rules.get("zones", 0)) >= 2 and zones(competition_id).size() >= 2


static func zones(competition_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT zone FROM club_zone WHERE competition_id = ? AND zone <> '' "
			+ "ORDER BY zone;", [competition_id]):
		out.append(str(row["zone"]))
	return out


static func clubs_in_zone(competition_id: String, zone: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT club_id FROM club_zone WHERE competition_id = ? AND zone = ? ORDER BY club_id;",
			[competition_id, zone]):
		out.append(str(row["club_id"]))
	return out


static func build(competition_id: String, rules: Dictionary, seed: int) -> Array:
	if int(rules.get("annual_matchdays", 0)) > 0:
		return _build_halves(competition_id, rules, seed)
	return _build_zones(competition_id, rules, seed)


static func _build_halves(competition_id: String, rules: Dictionary, seed: int) -> Array:
	var groups := zones(competition_id)
	var fixtures: Array = []
	var start := str(rules.get("season_start", "2026-01-25"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for half in [0, 1]:
		var tag := "apertura" if half == 0 else "clausura"
		var half_start := _half_start(start, half)
		var rounds: Array = []
		for zone in groups:
			var clubs := clubs_in_zone(competition_id, str(zone))
			_shuffle(clubs, rng)
			rounds.append(FixtureCalendar.pairings(clubs))
		var per_zone := int((rounds[0] as Array).size()) if not rounds.is_empty() else 0
		rounds.append(_interzonal(competition_id, groups))
		var matchdays := maxi(per_zone, rounds.size())
		var dates := FixtureCalendar.round_dates(half_start,
			FixtureCalendar.add_days(half_start, 112), per_zone + 1, 3)
		for r in range(per_zone):
			var date := str(dates[mini(r, dates.size() - 1)])
			for i in range(groups.size()):
				var zone_round: Array = (rounds[i] as Array)
				if r >= zone_round.size():
					continue
				_emit(fixtures, "%s-%s-%s-%02d" % [competition_id, tag, _zone_tag(str(groups[i]), i), r + 1],
					r + 1 + half * 100, date, zone_round[r])
		var inter: Array = rounds[rounds.size() - 1]
		if not inter.is_empty():
			var idate := str(dates[dates.size() - 1])
			_emit(fixtures, "%s-%s-inter" % [competition_id, tag], per_zone + 1 + half * 100, idate, inter)
	_playoff_placeholders(fixtures, rules, seed)
	return fixtures


static func _build_zones(competition_id: String, rules: Dictionary, seed: int) -> Array:
	var groups := zones(competition_id)
	var fixtures: Array = []
	var start := str(rules.get("season_start", "2026-01-25"))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var per_zone := 0
	var zone_rounds: Array = []
	for zone in groups:
		var clubs := clubs_in_zone(competition_id, str(zone))
		_shuffle(clubs, rng)
		var first := FixtureCalendar.pairings(clubs)
		per_zone = first.size()
		var full: Array = first.duplicate()
		full.append_array(_mirror(first))
		zone_rounds.append(full)
	var dates := FixtureCalendar.round_dates(start, FixtureCalendar.add_days(start, 300),
		per_zone * 2, 4)
	for r in range(per_zone * 2):
		var date := str(dates[mini(r, dates.size() - 1)])
		for i in range(groups.size()):
			var zone_round: Array = (zone_rounds[i] as Array)
			if r >= zone_round.size():
				continue
			_emit(fixtures, "%s-%s-%02d" % [competition_id, _zone_tag(str(groups[i]), i), r + 1],
				r + 1, date, zone_round[r])
	return fixtures


static func _emit(fixtures: Array, id: String, matchday: int, date: String, pairs: Array) -> void:
	for slot in range(pairs.size()):
		var pair: Array = pairs[slot]
		fixtures.append({
			"id": "%s-%d" % [id, slot],
			"matchday": matchday, "kickoff": date,
			"kickoff_time": str(FixtureCalendar.KICKOFF_TIMES[slot % FixtureCalendar.KICKOFF_TIMES.size()]),
			"home": str(pair[0]), "away": str(pair[1]),
		})


static func _mirror(rounds: Array) -> Array:
	var out: Array = []
	for round_rows in rounds:
		var flipped: Array = []
		for pair in round_rows:
			flipped.append([str(pair[1]), str(pair[0])])
		out.append(flipped)
	return out


static func _interzonal(competition_id: String, groups: Array) -> Array:
	if groups.size() < 2:
		return []
	var a := clubs_in_zone(competition_id, str(groups[0]))
	var b := clubs_in_zone(competition_id, str(groups[1]))
	var out: Array = []
	var n := mini(a.size(), b.size())
	for i in range(n):
		out.append([str(a[i]), str(b[i])])
	return out


static func _zone_tag(zone: String, index: int) -> String:
	var letter := zone.strip_edges().right(1).to_upper()
	if letter == "" or not letter.is_valid_identifier():
		letter = char(65 + index)
	return letter


static func _half_start(start: String, half: int) -> String:
	if half == 0:
		return start
	var mid := FixtureCalendar.add_days(start, 150)
	return maxi_date(mid, start)


static func maxi_date(a: String, b: String) -> String:
	return a if a >= b else b


static func _shuffle(ids: Array, rng: RandomNumberGenerator) -> void:
	for i in range(ids.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Variant = ids[i]
		ids[i] = ids[j]
		ids[j] = tmp


static func _playoff_placeholders(_fixtures: Array, _rules: Dictionary, _seed: int) -> void:
	pass
