class_name LeagueAfcTable
extends RefCounted


const FAIR_PLAY := {"yellow": 1, "second_yellow": 3, "red": 4}


static func played(competition_id: String, stage: String) -> Array:
	return PLDatabase.rows(
		"SELECT id, home_club_id, away_club_id, home_goals, away_goals FROM league_fixture "
		+ "WHERE competition_id = ? AND stage = ? AND status = 'played';",
		[competition_id, stage])


static func tally(clubs: Array, fixtures: Array) -> Dictionary:
	var acc := {}
	for club in clubs:
		acc[str(club)] = {"club_id": str(club), "played": 0, "won": 0, "drawn": 0, "lost": 0,
			"gf": 0, "ga": 0, "points": 0}
	for fx in fixtures:
		var home := str(fx["home_club_id"])
		var away := str(fx["away_club_id"])
		if not acc.has(home) or not acc.has(away):
			continue
		_add(acc[home], int(fx["home_goals"]), int(fx["away_goals"]))
		_add(acc[away], int(fx["away_goals"]), int(fx["home_goals"]))
	return acc


static func _add(row: Dictionary, scored: int, conceded: int) -> void:
	row["played"] = int(row["played"]) + 1
	row["gf"] = int(row["gf"]) + scored
	row["ga"] = int(row["ga"]) + conceded
	if scored > conceded:
		row["won"] = int(row["won"]) + 1
		row["points"] = int(row["points"]) + 3
	elif scored == conceded:
		row["drawn"] = int(row["drawn"]) + 1
		row["points"] = int(row["points"]) + 1
	else:
		row["lost"] = int(row["lost"]) + 1


static func league(competition_id: String, stage: String, clubs: Array) -> Array:
	var fixtures := played(competition_id, stage)
	var acc := tally(clubs, fixtures)
	var fair := fair_play(competition_id, stage, clubs)
	var lots := _lots(competition_id, clubs)
	var rows: Array = acc.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		for key in ["points", "gd", "gf", "won"]:
			var diff := _value(a, key) - _value(b, key)
			if diff != 0:
				return diff > 0
		return _tail(a, b, fair, lots))
	return _number(rows)


static func group(competition_id: String, stage: String, clubs: Array) -> Array:
	var fixtures := played(competition_id, stage)
	var acc := tally(clubs, fixtures)
	var fair := fair_play(competition_id, stage, clubs)
	var lots := _lots(competition_id, clubs)
	var rows: Array = acc.values()
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["points"]) > int(b["points"]))
	var out: Array = []
	var start := 0
	while start < rows.size():
		var stop := start + 1
		while stop < rows.size() and int(rows[stop]["points"]) == int(rows[start]["points"]):
			stop += 1
		out.append_array(_h2h(rows.slice(start, stop), fixtures, fair, lots))
		start = stop
	return _number(out)


static func _h2h(block: Array, fixtures: Array, fair: Dictionary, lots: Dictionary) -> Array:
	if block.size() < 2:
		return block
	var ids: Array = []
	for row in block:
		ids.append(str(row["club_id"]))
	var mini := tally(ids, fixtures)
	var keyed: Array = []
	for row in block:
		keyed.append({"row": row, "mini": mini[str(row["club_id"])]})
	keyed.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var left := _mini_key(a)
		var right := _mini_key(b)
		for i in range(left.size()):
			if int(left[i]) != int(right[i]):
				return int(left[i]) > int(right[i])
		return false)
	var out: Array = []
	var start := 0
	while start < keyed.size():
		var stop := start + 1
		while stop < keyed.size() and _mini_key(keyed[stop]) == _mini_key(keyed[start]):
			stop += 1
		var level: Array = []
		for item in keyed.slice(start, stop):
			level.append(item["row"])
		if level.size() > 1 and level.size() < block.size():
			level = _h2h(level, fixtures, fair, lots)
		elif level.size() > 1:
			level.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				for key in ["gd", "gf"]:
					var diff := _value(a, key) - _value(b, key)
					if diff != 0:
						return diff > 0
				return _tail(a, b, fair, lots))
		out.append_array(level)
		start = stop
	return out


static func _mini_key(item: Dictionary) -> Array:
	var mini: Dictionary = item["mini"]
	return [int(mini["points"]), int(mini["gf"]) - int(mini["ga"]), int(mini["gf"])]


static func _value(row: Dictionary, key: String) -> int:
	if key == "gd":
		return int(row["gf"]) - int(row["ga"])
	return int(row[key])


static func _tail(a: Dictionary, b: Dictionary, fair: Dictionary, lots: Dictionary) -> bool:
	var fa := int(fair.get(str(a["club_id"]), 0))
	var fb := int(fair.get(str(b["club_id"]), 0))
	if fa != fb:
		return fa < fb
	return int(lots[str(a["club_id"])]) < int(lots[str(b["club_id"])])


static func _number(rows: Array) -> Array:
	for i in range(rows.size()):
		var row: Dictionary = rows[i]
		row["position"] = i + 1
		row["gd"] = int(row["gf"]) - int(row["ga"])
	return rows


static func _lots(competition_id: String, clubs: Array) -> Dictionary:
	var out := {}
	for club in clubs:
		var rng := LeagueAfcSeeds.rng_for(LeagueSave.current, "lots|%s|%s" % [competition_id, club])
		out[str(club)] = rng.randi()
	return out


static func fair_play(competition_id: String, stage: String, clubs: Array) -> Dictionary:
	var out := {}
	if clubs.is_empty():
		return out
	var marks := ",".join(PackedStringArray(clubs.map(func(_c): return "?")))
	var binds: Array = [int(FAIR_PLAY["yellow"]),
		int(FAIR_PLAY["second_yellow"]) - int(FAIR_PLAY["yellow"]), int(FAIR_PLAY["red"]),
		competition_id, stage]
	binds.append_array(clubs)
	for row in PLDatabase.rows(
			"SELECT e.club_id, SUM(CASE WHEN e.kind = 'yellow' THEN ? "
			+ "WHEN e.kind = 'red' AND e.second_yellow = 1 THEN ? "
			+ "WHEN e.kind = 'red' THEN ? ELSE 0 END) AS points "
			+ "FROM match_event e JOIN league_fixture f ON f.id = e.fixture_id "
			+ "WHERE f.competition_id = ? AND f.stage = ? AND e.club_id IN (" + marks + ") "
			+ "GROUP BY e.club_id;", binds):
		out[str(row["club_id"])] = int(row.get("points", 0))
	return out
