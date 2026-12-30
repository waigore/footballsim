class_name LeagueSaveMigrate
extends RefCounted


static func run() -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for sql in LeagueSaveDdl.TABLES:
		PLDatabase.execute(sql)
	LeagueSaveSchema.add_column("save_competition", "detail", "TEXT NOT NULL DEFAULT 'full'")
	LeagueSaveSchema.add_column("save_competition", "pending_detail",
		"TEXT NOT NULL DEFAULT ''")
	for table in ["league_fixture", "league_table", "league_player_stat"]:
		LeagueSaveSchema.add_column(table, "competition_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "stage", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "leg", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "extra_time", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "pens_home", "INTEGER NOT NULL DEFAULT -1")
	LeagueSaveSchema.add_column("league_fixture", "pens_away", "INTEGER NOT NULL DEFAULT -1")
	LeagueSaveSchema.add_column("league_fixture", "tie_winner", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "result_kind", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "home_manager_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "away_manager_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "job_accrued", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "watch_choice", "TEXT NOT NULL DEFAULT 'unset'")
	LeagueSaveSchema.add_column("league_fixture", "venue", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "summary_only", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_player_stat", "summary_goals",
		"INTEGER NOT NULL DEFAULT 0")
	var hint_rows := LeagueSaveSchema.hint()
	var owner := str(hint_rows[0]) if not hint_rows.is_empty() else "PL"
	for table in ["league_fixture", "league_table", "league_player_stat"]:
		LeagueSaveSchema.backfill(table, owner)
	_rebuild_table_for_two_tables()
	_rebuild_player_stat_for_season()
	_rebuild_absence_for_competition()
	_rebuild_discipline_for_competition()
	for table in LeagueSaveDdl.SEASON_TABLES:
		LeagueSaveSchema.add_column(table, "season_index", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("season_archive", "group_id", "TEXT NOT NULL DEFAULT ''")
	for sql in LeagueSaveDdl.INDEXES:
		PLDatabase.execute(sql)
	create_two_table_index()
	LeagueRules.migrate(owner)
	LeagueSaveSchema.add_column("club", "reserve_of", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("uefa_access_binding", "slot_kind", "TEXT NOT NULL DEFAULT 'place'")
	LeagueSaveSchema.add_column("club", "preferred_formation", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club", "second_formation", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club", "formation_source", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club", "formation_note", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club", "formation_profile", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("club", "away_kits", "TEXT NOT NULL DEFAULT '[]'")
	LeagueSaveSchema.add_column("player", "homegrown_club_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("player", "roster", "TEXT NOT NULL DEFAULT 'senior'")
	LeagueSaveSchema.add_column("player_registration", "u21_exempt", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("player_loan", "years", "INTEGER NOT NULL DEFAULT 3")
	LeagueSaveSchema.add_column("player_loan", "return_reason", "TEXT NOT NULL DEFAULT ''")
	PLDatabase.execute(
		"UPDATE player SET homegrown_club_id = club_id WHERE homegrown_club_id = '';")
	LeagueSaveSchema.add_column("player_registration", "homegrown_club_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("player_registration", "association", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("player_registration", "permit_state", "TEXT NOT NULL DEFAULT 'ok'")
	LeagueSaveSchema.add_column("player_registration", "permit_reason", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("deal", "war_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("deal", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("market_bid", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("player_loan", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("market_news", "war_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club_finance", "in_arrears")
	LeagueSaveSchema.add_column("club_finance", "ffp_state", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("season_penalty", "voided")
	LeagueSaveSchema.add_column("season_penalty", "voided_on", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("season_penalty", "god", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("market_news", "points")
	PLDatabase.transaction("COMMIT;")
	LeagueSaveIsolation.strip()


static func ensure(save: LeagueSave) -> void:
	if not save.ensure_open():
		return
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for sql in LeagueSaveDdl.TABLES:
		PLDatabase.execute(sql)
	LeagueSaveSchema.add_column("save_competition", "detail", "TEXT NOT NULL DEFAULT 'full'")
	LeagueSaveSchema.add_column("save_competition", "pending_detail",
		"TEXT NOT NULL DEFAULT ''")
	for column in LeagueSaveDdl.SIDE_COLUMNS:
		LeagueSaveSchema.add_column("league_table", column)
	for table in ["league_fixture", "league_table", "league_player_stat"]:
		LeagueSaveSchema.add_column(table, "competition_id", "TEXT NOT NULL DEFAULT ''")
		LeagueSaveSchema.backfill(table, str(save.actives[0]) if not save.actives.is_empty() else "")


	LeagueSaveSchema.add_column("match_event", "penalty")
	LeagueSaveSchema.add_column("match_event", "second_yellow")
	LeagueSaveSchema.add_column("season_archive", "group_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("match_event", "own_goal")
	LeagueSaveSchema.add_column("goal_highlight", "penalty")
	LeagueSaveSchema.add_column("goal_highlight", "own_goal")
	LeagueSaveSchema.add_column("league_fixture", "stage", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "leg", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "extra_time", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "pens_home", "INTEGER NOT NULL DEFAULT -1")
	LeagueSaveSchema.add_column("league_fixture", "pens_away", "INTEGER NOT NULL DEFAULT -1")
	LeagueSaveSchema.add_column("league_fixture", "tie_winner", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "result_kind", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "home_manager_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "away_manager_id", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "job_accrued", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_fixture", "watch_choice", "TEXT NOT NULL DEFAULT 'unset'")
	LeagueSaveSchema.add_column("league_fixture", "venue", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("league_fixture", "summary_only", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("league_player_stat", "summary_goals",
		"INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("club", "reserve_of", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("club", "away_kits", "TEXT NOT NULL DEFAULT '[]'")
	LeagueSaveSchema.add_column("player", "roster", "TEXT NOT NULL DEFAULT 'senior'")
	LeagueSaveSchema.add_column("uefa_access_binding", "slot_kind", "TEXT NOT NULL DEFAULT 'place'")
	LeagueSaveSchema.add_column("deal", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("market_bid", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("player_loan", "rationale", "TEXT NOT NULL DEFAULT '{}'")
	LeagueSaveSchema.add_column("player_loan", "return_reason", "TEXT NOT NULL DEFAULT ''")
	if PLDatabase.table_exists("league_rules"):
		LeagueSaveSchema.add_column("league_rules", "afc", "TEXT NOT NULL DEFAULT ''")
	for cid in save.actives:
		PLDatabase.execute(
			"INSERT INTO save_competition (competition_id, active, position) VALUES (?, 1, ?) "
			+ "ON CONFLICT(competition_id) DO UPDATE SET active = 1;",
			[str(cid), save.actives.find(cid)])
	for sql in LeagueSaveDdl.INDEXES:
		PLDatabase.execute(sql)
	PLDatabase.transaction("COMMIT;")


static func create_two_table_index() -> void:
	PLDatabase.execute(
		"CREATE UNIQUE INDEX IF NOT EXISTS league_table_pair_idx "
		+ "ON league_table (club_id, competition_id);")


static func _rebuild_table_for_two_tables() -> void:
	var row := PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'league_table';")
	if row.is_empty():
		return
	var sql := str(row.get("sql", ""))
	if "PRIMARY KEY (club_id, competition_id)" in sql:
		return
	var have := {}
	for column in PLDatabase.rows("PRAGMA table_info(league_table);"):
		have[str(column["name"])] = true
	if not have.has("competition_id"):
		return
	var carried := ["club_id", "competition_id"]
	var core := ["played", "won", "drawn", "lost", "gf", "ga", "points"]
	for column in core + LeagueSaveDdl.SIDE_COLUMNS:
		if have.has(column):
			carried.append(column)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("ALTER TABLE league_table RENAME TO league_table_pre_two;")
	PLDatabase.execute(LeagueSaveDdl.create_sql("league_table"))
	PLDatabase.execute(
		"INSERT INTO league_table (" + ", ".join(carried) + ") SELECT "
		+ ", ".join(carried) + " FROM league_table_pre_two;")
	PLDatabase.execute("DROP TABLE league_table_pre_two;")
	PLDatabase.transaction("COMMIT;")


static func _rebuild_player_stat_for_season() -> void:
	var row := PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = 'league_player_stat';")
	if row.is_empty():
		return
	var sql := str(row.get("sql", ""))
	if "PRIMARY KEY (player_id, competition_id, club_id)" in sql:
		return
	var carried := []
	for column in ["player_id", "competition_id", "club_id", "apps", "goals", "assists",
			"yellow", "red"]:
		carried.append(column)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("ALTER TABLE league_player_stat RENAME TO league_player_stat_pre_season;")
	PLDatabase.execute(LeagueSaveDdl.player_stat_table())
	var sets := carried.duplicate()
	if LeagueSaveSchema.columns("league_player_stat_pre_season").has("season_index"):
		sets.append("season_index")
	sets.append("summary_goals")
	PLDatabase.execute(
		"INSERT INTO league_player_stat (" + ", ".join(sets) + ") SELECT "
		+ ", ".join(sets) + " FROM league_player_stat_pre_season;")
	PLDatabase.execute("DROP TABLE league_player_stat_pre_season;")
	PLDatabase.transaction("COMMIT;")


static func _rebuild_absence_for_competition() -> void:
	if not _needs_competition_key("league_absence"):
		return
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("ALTER TABLE league_absence RENAME TO league_absence_pre_comp;")
	PLDatabase.execute(LeagueSaveDdl.create_sql("league_absence"))
	PLDatabase.execute(
		"INSERT INTO league_absence (player_id, competition_id, club_id, kind, grade, "
		+ "days_left, matches_left, started_on, due_on, rate) "
		+ "SELECT a.player_id, CASE WHEN a.kind = 'injury' THEN '' ELSE "
		+ _club_competition("a") + " END, a.club_id, a.kind, a.grade, a.days_left, "
		+ "a.matches_left, a.started_on, a.due_on, a.rate FROM league_absence_pre_comp a;")
	PLDatabase.execute("DROP TABLE league_absence_pre_comp;")
	PLDatabase.transaction("COMMIT;")


static func _rebuild_discipline_for_competition() -> void:
	if not _needs_competition_key("league_discipline"):
		return
	PLDatabase.transaction("BEGIN TRANSACTION;")
	PLDatabase.execute("ALTER TABLE league_discipline RENAME TO league_discipline_pre_comp;")
	PLDatabase.execute(LeagueSaveDdl.create_sql("league_discipline"))
	PLDatabase.execute(
		"INSERT INTO league_discipline (player_id, competition_id, club_id, yellows, yellow_mark) "
		+ "SELECT d.player_id, " + _club_competition("d") + ", d.club_id, "
		+ "COALESCE((SELECT SUM(s.yellow) FROM league_player_stat s "
		+ "WHERE s.player_id = d.player_id AND s.competition_id = "
		+ _club_competition("d") + "), 0), d.yellow_mark "
		+ "FROM league_discipline_pre_comp d;")
	PLDatabase.execute("DROP TABLE league_discipline_pre_comp;")
	PLDatabase.transaction("COMMIT;")


static func _needs_competition_key(table: String) -> bool:
	var row := PLDatabase.row(
		"SELECT sql FROM sqlite_master WHERE type = 'table' AND name = ?;", [table])
	if row.is_empty():
		return false
	return not ("PRIMARY KEY (player_id, competition_id)" in str(row.get("sql", "")))


static func _club_competition(alias: String) -> String:
	return ("COALESCE((SELECT c.competition_id FROM club c WHERE c.id = %s.club_id), '')"
		% alias)
