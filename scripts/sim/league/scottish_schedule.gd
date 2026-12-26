class_name ScottishSchedule
extends RefCounted


const SPL := "SPL"
const SCH := "SCH"
const SL1 := "SL1"
const SL2 := "SL2"


static func handles(competition_id: String) -> bool:
	return competition_id == SPL or competition_id == SCH \
		or competition_id == SL1 or competition_id == SL2


static func is_split(competition_id: String) -> bool:
	return competition_id == SPL


static func build(mode: String, rules: Dictionary, seed: int,
		competition_id: String) -> Array:
	if not handles(competition_id):
		return []
	var rows: Array = []
	if mode == "real":
		rows = FixtureCalendar.real_rows(competition_id)
		if is_split(competition_id):
			rows = pre_split(rows)
	if rows.is_empty():
		var ids := TeamData.team_ids(competition_id)
		if is_split(competition_id):
			rows = split_pre_split(ids, rules, seed, competition_id)
		else:
			rows = quadruple(ids, rules, seed, competition_id)
	return rows


static func pre_split(rows: Array) -> Array:
	var out: Array = []
	for row in rows:
		if int((row as Dictionary).get("matchday", 0)) <= 33:
			out.append(row)
	return out


static func split_pre_split(ids: Array, rules: Dictionary, seed: int,
		competition_id: String) -> Array:
	var clubs := shuffled(ids, seed)
	if clubs.size() < 2:
		return []
	var single := balanced(pairings(clubs))
	var rounds: Array = []
	rounds.append_array(single)
	rounds.append_array(mirror(single))
	rounds.append_array(single)
	return _dated(rounds, rules, competition_id)


static func quadruple(ids: Array, rules: Dictionary, seed: int,
		competition_id: String) -> Array:
	var clubs := shuffled(ids, seed)
	if clubs.size() < 2:
		return []
	var single := pairings(clubs)
	var rounds: Array = []
	rounds.append_array(single)
	rounds.append_array(mirror(single))
	rounds.append_array(single)
	rounds.append_array(mirror(single))
	return _dated(rounds, rules, competition_id)


static func pairings(clubs: Array) -> Array:
	var pool := clubs.duplicate()
	if pool.size() % 2 == 1:
		pool.append("BYE")
	var n := pool.size()
	var rotation := pool.duplicate()
	var rounds: Array = []
	for r in range(n - 1):
		var pairs: Array = []
		for i in range(n / 2):
			var a := str(rotation[i])
			var b := str(rotation[n - 1 - i])
			if a == "BYE" or b == "BYE":
				continue
			pairs.append([a, b])
		rounds.append(pairs)
		var rest: Array = rotation.slice(1)
		rest.push_front(rest.pop_back())
		rotation = [rotation[0]]
		rotation.append_array(rest)
	return rounds


static func balanced(rounds: Array) -> Array:
	var capacity := {}
	var clubs: Array = []
	for round in rounds:
		for pair in (round as Array):
			for side in pair:
				if not capacity.has(str(side)):
					capacity[str(side)] = 0
					clubs.append(str(side))
	var target := (clubs.size() + 1) / 2
	for club_id in clubs:
		capacity[club_id] = target
	var matches: Array = []
	for r in range(rounds.size() - 1, -1, -1):
		for pair in (rounds[r] as Array):
			matches.append(pair)
	var home_of := {}
	for pair in matches:
		var a := str((pair as Array)[0])
		var b := str((pair as Array)[1])
		var home := a
		if int(capacity[b]) > int(capacity[a]) or \
				(int(capacity[b]) == int(capacity[a]) and b < a):
			home = b
		capacity[home] = int(capacity[home]) - 1
		home_of[a + "|" + b] = home
	var out: Array = []
	for round in rounds:
		var oriented: Array = []
		for pair in (round as Array):
			var a := str((pair as Array)[0])
			var b := str((pair as Array)[1])
			var home := str(home_of.get(a + "|" + b, a))
			oriented.append([home, b if home == a else a])
		out.append(oriented)
	return out


static func mirror(rounds: Array) -> Array:
	var out: Array = []
	for round in rounds:
		var flipped: Array = []
		for pair in (round as Array):
			flipped.append([str((pair as Array)[1]), str((pair as Array)[0])])
		out.append(flipped)
	return out


static func shuffled(ids: Array, seed: int) -> Array:
	var clubs := ids.duplicate()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in range(clubs.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var swap = clubs[i]
		clubs[i] = clubs[j]
		clubs[j] = swap
	return clubs


static func _dated(rounds: Array, rules: Dictionary, competition_id: String) -> Array:
	var dates := FixtureCalendar.round_dates(
		str(rules.get("season_start", LeagueRules.DEFAULTS["season_start"])),
		str(rules.get("season_end", LeagueRules.DEFAULTS["season_end"])),
		rounds.size(),
		int(rules.get("midweek_matchdays", 0)),
	)
	var tag := competition_id.to_lower() + "-"
	var out: Array = []
	for r in range(rounds.size()):
		var date: String = dates[mini(r, dates.size() - 1)]
		for k in range((rounds[r] as Array).size()):
			var pair: Array = rounds[r][k]
			out.append({
				"id": tag + "gw%02d-%s-%s" % [r + 1, str(pair[0]), str(pair[1])],
				"matchday": r + 1,
				"kickoff": date,
				"kickoff_time": FixtureCalendar.KICKOFF_TIMES[k % FixtureCalendar.KICKOFF_TIMES.size()],
				"home": str(pair[0]),
				"away": str(pair[1]),
			})
	return out
