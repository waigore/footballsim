class_name SeasonMidseasonWrite
extends RefCounted


const MAX_BINDS := 20000


static func fixtures(rows: Array) -> void:
	if rows.is_empty():
		return
	var per := MAX_BINDS / 8
	var full := rows.size() / per
	if full > 0:
		var sql := "WITH j(id, home_goals, away_goals, pens_home, pens_away, extra_time, "
		sql += "tie_winner, result_kind) AS (VALUES "
		sql += _repeat("(?,?,?,?,?,?,?,?)", per) + ") "
		sql += "UPDATE league_fixture SET home_goals = j.home_goals, "
		sql += "away_goals = j.away_goals, status = 'played', summary_only = 1, "
		sql += "pens_home = j.pens_home, pens_away = j.pens_away, "
		sql += "extra_time = j.extra_time, tie_winner = j.tie_winner, "
		sql += "result_kind = j.result_kind FROM j WHERE league_fixture.id = j.id;"
		var batches: Array = []
		for b in range(full):
			batches.append(_fixture_binds(rows, b * per, (b + 1) * per))
		PLDatabase.update_many(sql, batches)
	var start := full * per
	if start < rows.size():
		var sql := "WITH j(id, home_goals, away_goals, pens_home, pens_away, extra_time, "
		sql += "tie_winner, result_kind) AS (VALUES "
		sql += _repeat("(?,?,?,?,?,?,?,?)", rows.size() - start) + ") "
		sql += "UPDATE league_fixture SET home_goals = j.home_goals, "
		sql += "away_goals = j.away_goals, status = 'played', summary_only = 1, "
		sql += "pens_home = j.pens_home, pens_away = j.pens_away, "
		sql += "extra_time = j.extra_time, tie_winner = j.tie_winner, "
		sql += "result_kind = j.result_kind FROM j WHERE league_fixture.id = j.id;"
		PLDatabase.execute(sql, _fixture_binds(rows, start, rows.size()))


static func _fixture_binds(rows: Array, start: int, stop: int) -> Array:
	var binds: Array = []
	for r in range(start, stop):
		var row: Array = rows[r]
		binds.append(row[0])
		binds.append(row[3])
		binds.append(row[4])
		binds.append(row[5])
		binds.append(row[6])
		binds.append(row[7])
		binds.append(row[8])
		binds.append(row[9])
	return binds


static func ties(rows: Array) -> void:
	if rows.is_empty():
		return
	var per := MAX_BINDS / 9
	var full := rows.size() / per
	if full > 0:
		var sql := "WITH j(cid, round_id, tie_index, home_goals, away_goals, winner, "
		sql += "pens_home, pens_away, extra_time) AS (VALUES "
		sql += _repeat("(?,?,?,?,?,?,?,?,?)", per) + ") "
		sql += "UPDATE cup_tie SET home_goals = j.home_goals, away_goals = j.away_goals, "
		sql += "winner_club_id = j.winner, pens_home = j.pens_home, "
		sql += "pens_away = j.pens_away, extra_time = j.extra_time FROM j "
		sql += "WHERE cup_tie.competition_id = j.cid AND cup_tie.round_id = j.round_id "
		sql += "AND cup_tie.tie_index = j.tie_index;"
		var batches: Array = []
		for b in range(full):
			batches.append(_tie_binds(rows, b * per, (b + 1) * per))
		PLDatabase.update_many(sql, batches)
	var start := full * per
	if start < rows.size():
		var sql := "WITH j(cid, round_id, tie_index, home_goals, away_goals, winner, "
		sql += "pens_home, pens_away, extra_time) AS (VALUES "
		sql += _repeat("(?,?,?,?,?,?,?,?,?)", rows.size() - start) + ") "
		sql += "UPDATE cup_tie SET home_goals = j.home_goals, away_goals = j.away_goals, "
		sql += "winner_club_id = j.winner, pens_home = j.pens_home, "
		sql += "pens_away = j.pens_away, extra_time = j.extra_time FROM j "
		sql += "WHERE cup_tie.competition_id = j.cid AND cup_tie.round_id = j.round_id "
		sql += "AND cup_tie.tie_index = j.tie_index;"
		PLDatabase.execute(sql, _tie_binds(rows, start, rows.size()))


static func _tie_binds(rows: Array, start: int, stop: int) -> Array:
	var binds: Array = []
	for r in range(start, stop):
		var row: Dictionary = rows[r]
		binds.append(row["cid"])
		binds.append(row["round_id"])
		binds.append(row["tie_index"])
		binds.append(row["home_goals"])
		binds.append(row["away_goals"])
		binds.append(row["winner"])
		binds.append(row["pens_home"])
		binds.append(row["pens_away"])
		binds.append(row["extra_time"])
	return binds


static func tables(rows: Array, fields: Array) -> void:
	_tables(rows, fields, false)


static func tables_additive(rows: Array, fields: Array) -> void:
	_tables(rows, fields, true)


static func _tables(rows: Array, fields: Array, additive: bool) -> void:
	if rows.is_empty():
		return
	var columns := PackedStringArray(["club_id", "competition_id", "season_index"])
	for field in fields:
		columns.append(str(field))
	var updates := PackedStringArray(["season_index = excluded.season_index"])
	for field in fields:
		if additive:
			updates.append("%s = league_table.%s + excluded.%s" % [str(field), str(field),
				str(field)])
		else:
			updates.append("%s = excluded.%s" % [str(field), str(field)])
	var width := fields.size() + 3
	var placeholder := "(" + ",".join(_blanks(width)) + ")"
	var suffix := " ON CONFLICT(club_id, competition_id) DO UPDATE SET "
	suffix += ", ".join(updates) + ";"
	var prefix := "INSERT INTO league_table (" + ", ".join(columns) + ") VALUES "
	var per := MAX_BINDS / width
	var full := rows.size() / per
	if full > 0:
		var batches: Array = []
		for b in range(full):
			batches.append(_table_binds(rows, fields, b * per, (b + 1) * per))
		PLDatabase.update_many(prefix + _repeat(placeholder, per) + suffix, batches)
	var start := full * per
	if start < rows.size():
		PLDatabase.execute(prefix + _repeat(placeholder, rows.size() - start) + suffix,
			_table_binds(rows, fields, start, rows.size()))


static func _table_binds(rows: Array, fields: Array, start: int, stop: int) -> Array:
	var binds: Array = []
	for r in range(start, stop):
		var row: Dictionary = rows[r]
		binds.append(row["club"])
		binds.append(row["comp"])
		binds.append(row["season"])
		for field in fields:
			binds.append(row[field])
	return binds


static func _blanks(count: int) -> PackedStringArray:
	var out := PackedStringArray()
	for _i in range(count):
		out.append("?")
	return out


static func _repeat(group: String, count: int) -> String:
	var out := PackedStringArray()
	for _i in range(count):
		out.append(group)
	return ", ".join(out)


static func rounds(fresh: Array, updates: Array) -> void:
	if not fresh.is_empty():
		var cols := ["competition_id", "round_id", "position", "status", "season_index"]
		var values: Array = []
		for raw in fresh:
			var row: Dictionary = raw
			values.append([str(row["cid"]), str(row["rid"]), int(row["position"]),
				str(row["status"]), int(row["season_index"])])
		PLDatabase.insert_many("cup_round", cols, values, "REPLACE")
	if not updates.is_empty():
		var sql := "UPDATE cup_round SET status = 'complete' FROM (SELECT "
		sql += "json_extract(value,'$.cid') AS cid, json_extract(value,'$.rid') AS rid "
		sql += "FROM json_each(?)) AS j WHERE cup_round.competition_id = j.cid "
		sql += "AND cup_round.round_id = j.rid;"
		PLDatabase.execute(sql, [JSON.stringify(updates)])


static func stats(rows: Array) -> void:
	if rows.is_empty():
		return
	var sql := "INSERT INTO league_player_stat (player_id, competition_id, club_id, "
	sql += "season_index, apps, goals, assists, yellow, red, clean_sheets, summary_goals) SELECT "
	sql += "json_extract(value,'$[0]'), json_extract(value,'$[1]'), "
	sql += "json_extract(value,'$[2]'), json_extract(value,'$[3]'), "
	sql += "json_extract(value,'$[4]'), json_extract(value,'$[5]'), "
	sql += "json_extract(value,'$[6]'), 0, 0, COALESCE(json_extract(value,'$[8]'), 0), "
	sql += "json_extract(value,'$[7]') "
	sql += "FROM json_each(?) WHERE true ON CONFLICT(player_id, competition_id, club_id) "
	sql += "DO UPDATE SET season_index = excluded.season_index, "
	sql += "apps = league_player_stat.apps + excluded.apps, "
	sql += "goals = league_player_stat.goals + excluded.goals, "
	sql += "assists = league_player_stat.assists + excluded.assists, "
	sql += "clean_sheets = league_player_stat.clean_sheets + excluded.clean_sheets, "
	sql += "summary_goals = league_player_stat.summary_goals + excluded.summary_goals;"
	_write_json(sql, rows)


static func forms(rows: Array, plain: bool = false) -> void:
	if rows.is_empty():
		return
	var sql := "INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, "
	sql += "rating, goals, assists, yellow, red, own_goal, result) SELECT "
	sql += "json_extract(value,'$[0]'), json_extract(value,'$[1]'), "
	sql += "json_extract(value,'$[2]'), json_extract(value,'$[3]'), "
	sql += "json_extract(value,'$[4]'), json_extract(value,'$[5]'), "
	sql += "json_extract(value,'$[6]'), 0, 0, 0, json_extract(value,'$[7]') "
	sql += "FROM json_each(?) WHERE true"
	if plain:
		sql += ";"
	else:
		sql += " ON CONFLICT(player_id, fixture_id) DO UPDATE SET "
		sql += "kickoff = excluded.kickoff, season_index = excluded.season_index, "
		sql += "rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, "
		sql += "yellow = excluded.yellow, red = excluded.red, own_goal = excluded.own_goal, "
		sql += "result = excluded.result;"
	_write_json(sql, rows)


static func _write_json(sql: String, rows: Array) -> void:
	var batches: Array = []
	var i := 0
	while i < rows.size():
		var stop := mini(i + 3000, rows.size())
		batches.append([JSON.stringify(rows.slice(i, stop))])
		i = stop
	PLDatabase.update_many(sql, batches)


static func prune_forms() -> void:
	PLDatabase.execute(
		"DELETE FROM player_form WHERE rowid IN (SELECT rowid FROM (SELECT rowid, "
		+ "ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY kickoff DESC, fixture_id DESC) "
		+ "AS rn FROM player_form) WHERE rn > ?);", [PlayerForm.LIMIT])
