class_name SeasonMidseasonWrite
extends RefCounted


static func fixtures(rows: Array) -> void:
	var sql := "UPDATE league_fixture SET home_goals = j.home_goals, away_goals = j.away_goals, "
	sql += "status = 'played', summary_only = 1, pens_home = j.pens_home, "
	sql += "pens_away = j.pens_away, extra_time = j.extra_time, tie_winner = j.tie_winner, "
	sql += "result_kind = j.result_kind FROM (SELECT json_extract(value,'$[0]') AS id, "
	sql += "json_extract(value,'$[3]') AS home_goals, "
	sql += "json_extract(value,'$[4]') AS away_goals, "
	sql += "json_extract(value,'$[5]') AS pens_home, "
	sql += "json_extract(value,'$[6]') AS pens_away, "
	sql += "json_extract(value,'$[7]') AS extra_time, "
	sql += "json_extract(value,'$[8]') AS tie_winner, "
	sql += "json_extract(value,'$[9]') AS result_kind FROM json_each(?)) AS j "
	sql += "WHERE league_fixture.id = j.id;"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


static func ties(rows: Array) -> void:
	var sql := "UPDATE cup_tie SET home_goals = j.home_goals, away_goals = j.away_goals, "
	sql += "winner_club_id = j.winner, pens_home = j.pens_home, pens_away = j.pens_away, "
	sql += "extra_time = j.extra_time FROM (SELECT json_extract(value,'$.cid') AS cid, "
	sql += "json_extract(value,'$.round_id') AS round_id, "
	sql += "json_extract(value,'$.tie_index') AS tie_index, "
	sql += "json_extract(value,'$.home_goals') AS home_goals, "
	sql += "json_extract(value,'$.away_goals') AS away_goals, "
	sql += "json_extract(value,'$.winner') AS winner, "
	sql += "json_extract(value,'$.pens_home') AS pens_home, "
	sql += "json_extract(value,'$.pens_away') AS pens_away, "
	sql += "json_extract(value,'$.extra_time') AS extra_time FROM json_each(?)) AS j "
	sql += "WHERE cup_tie.competition_id = j.cid AND cup_tie.round_id = j.round_id "
	sql += "AND cup_tie.tie_index = j.tie_index;"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


static func tables(rows: Array, fields: Array) -> void:
	var columns := PackedStringArray(["club_id", "competition_id", "season_index"])
	for field in fields:
		columns.append(str(field))
	var select_fields := PackedStringArray()
	for field in ["club", "comp", "season"]:
		select_fields.append("json_extract(value,'$.%s')" % str(field))
	for field in fields:
		select_fields.append("json_extract(value,'$.%s')" % str(field))
	var updates := PackedStringArray(["season_index = excluded.season_index"])
	for field in fields:
		updates.append("%s = excluded.%s" % [str(field), str(field)])
	var sql := "INSERT INTO league_table (" + ", ".join(columns) + ") SELECT "
	sql += ", ".join(select_fields) + " FROM json_each(?) WHERE true "
	sql += "ON CONFLICT(club_id, competition_id) DO UPDATE SET " + ", ".join(updates) + ";"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


static func tables_additive(rows: Array, fields: Array) -> void:
	var columns := PackedStringArray(["club_id", "competition_id", "season_index"])
	for field in fields:
		columns.append(str(field))
	var select_fields := PackedStringArray()
	for field in ["club", "comp", "season"]:
		select_fields.append("json_extract(value,'$.%s')" % str(field))
	for field in fields:
		select_fields.append("json_extract(value,'$.%s')" % str(field))
	var updates := PackedStringArray(["season_index = excluded.season_index"])
	for field in fields:
		updates.append("%s = league_table.%s + excluded.%s" % [str(field), str(field),
			str(field)])
	var sql := "INSERT INTO league_table (" + ", ".join(columns) + ") SELECT "
	sql += ", ".join(select_fields) + " FROM json_each(?) WHERE true "
	sql += "ON CONFLICT(club_id, competition_id) DO UPDATE SET " + ", ".join(updates) + ";"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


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
	var sql := "INSERT INTO league_player_stat (player_id, competition_id, club_id, "
	sql += "season_index, apps, goals, assists, yellow, red, summary_goals) SELECT "
	sql += "json_extract(value,'$[0]'), json_extract(value,'$[1]'), "
	sql += "json_extract(value,'$[2]'), json_extract(value,'$[3]'), "
	sql += "json_extract(value,'$[4]'), json_extract(value,'$[5]'), "
	sql += "json_extract(value,'$[6]'), 0, 0, json_extract(value,'$[7]') "
	sql += "FROM json_each(?) WHERE true ON CONFLICT(player_id, competition_id, club_id) "
	sql += "DO UPDATE SET season_index = excluded.season_index, "
	sql += "apps = league_player_stat.apps + excluded.apps, "
	sql += "goals = league_player_stat.goals + excluded.goals, "
	sql += "assists = league_player_stat.assists + excluded.assists, "
	sql += "summary_goals = league_player_stat.summary_goals + excluded.summary_goals;"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


static func forms(rows: Array) -> void:
	var sql := "INSERT INTO player_form (player_id, fixture_id, kickoff, season_index, rating, "
	sql += "goals, assists, yellow, red, own_goal, result) SELECT "
	sql += "json_extract(value,'$[0]'), json_extract(value,'$[1]'), "
	sql += "json_extract(value,'$[2]'), json_extract(value,'$[3]'), "
	sql += "json_extract(value,'$[4]'), json_extract(value,'$[5]'), "
	sql += "json_extract(value,'$[6]'), 0, 0, 0, json_extract(value,'$[7]') "
	sql += "FROM json_each(?) WHERE true "
	sql += "ON CONFLICT(player_id, fixture_id) DO UPDATE SET "
	sql += "kickoff = excluded.kickoff, season_index = excluded.season_index, "
	sql += "rating = excluded.rating, goals = excluded.goals, assists = excluded.assists, "
	sql += "yellow = excluded.yellow, red = excluded.red, own_goal = excluded.own_goal, "
	sql += "result = excluded.result;"
	PLDatabase.execute(sql, [JSON.stringify(rows)])


static func prune_forms() -> void:
	PLDatabase.execute(
		"DELETE FROM player_form WHERE rowid IN (SELECT rowid FROM (SELECT rowid, "
		+ "ROW_NUMBER() OVER (PARTITION BY player_id ORDER BY kickoff DESC, fixture_id DESC) "
		+ "AS rn FROM player_form) WHERE rn > ?);", [PlayerForm.LIMIT])
