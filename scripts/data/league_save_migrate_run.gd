class_name LeagueSaveMigrateRun
extends RefCounted


const UPDATE_CHUNK := 1200


static func begin() -> Dictionary:
	return {"phase": "schema_a", "index_cursor": 0, "rowid": 0, "max_rowid": -1,
		"owner": "PL", "ok": true, "error": "", "changed": false, "done": false}


static func step(state: Dictionary, budget_usec: int = 8000) -> bool:
	if bool(state.get("done", false)):
		return true
	var phase := str(state["phase"])
	if phase == "schema_a":
		_schema_a(state)
		state["phase"] = "indexes"
		return false
	if phase == "indexes":
		_indexes(state, budget_usec)
		return false
	if phase == "rules":
		LeagueRules.migrate(str(state["owner"]))
		state["phase"] = "cols_pre"
		return false
	if phase == "cols_pre":
		_cols_pre()
		state["phase"] = "player_update"
		return false
	if phase == "player_update":
		if not _player_update(state, budget_usec):
			return false
		state["phase"] = "cols_post"
		return false
	if phase == "cols_post":
		_cols_post()
		PLDatabase.transaction("COMMIT;")
		state["phase"] = "strip"
		return false
	if phase == "strip":
		state["changed"] = LeagueSaveIsolation.drop()
		state["phase"] = "vacuum"
		return false
	if phase == "vacuum":
		return _vacuum(state, budget_usec)
	state["done"] = true
	return true


static func _schema_a(state: Dictionary) -> void:
	PLDatabase.transaction("BEGIN TRANSACTION;")
	LeagueSaveMigrate.run_tables()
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
	LeagueSaveSchema.add_column("league_player_stat", "clean_sheets",
		"INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("player_season_archive", "clean_sheets",
		"INTEGER NOT NULL DEFAULT 0")
	var hint_rows := LeagueSaveSchema.hint()
	var owner := str(hint_rows[0]) if not hint_rows.is_empty() else "PL"
	state["owner"] = owner
	for table in ["league_fixture", "league_table", "league_player_stat"]:
		LeagueSaveSchema.backfill(table, owner)
	LeagueSaveMigrate._rebuild_table_for_two_tables()
	LeagueSaveMigrate._rebuild_player_stat_for_season()
	LeagueSaveMigrate._rebuild_absence_for_competition()
	LeagueSaveMigrate._rebuild_discipline_for_competition()
	for table in LeagueSaveDdl.SEASON_TABLES:
		LeagueSaveSchema.add_column(table, "season_index", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("season_archive", "group_id", "TEXT NOT NULL DEFAULT ''")


static func _indexes(state: Dictionary, _budget_usec: int) -> void:
	var cursor := int(state["index_cursor"])
	var deferred: Array = state.get("deferred_indexes", [])
	if not state.has("deferred_indexes"):
		deferred.append(LeagueSaveDdlDevelopment.ROSTER_INDEX)
		state["deferred_indexes"] = deferred
	if cursor < LeagueSaveDdl.INDEXES.size():
		var sql := str(LeagueSaveDdl.INDEXES[cursor])
		cursor += 1
		if sql.find("ON competition_member ") >= 0:
			deferred.append(sql)
		else:
			PLDatabase.execute(sql)
	state["index_cursor"] = cursor
	if cursor >= LeagueSaveDdl.INDEXES.size():
		LeagueSaveMigrate.create_two_table_index()
		state["phase"] = "rules"


static func _cols_pre() -> void:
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
	LeagueSaveSchema.add_column("player", "full_name", "TEXT NOT NULL DEFAULT ''")
	LeagueSaveSchema.add_column("player_registration", "u21_exempt", "INTEGER NOT NULL DEFAULT 0")
	LeagueSaveSchema.add_column("player_loan", "years", "INTEGER NOT NULL DEFAULT 3")
	LeagueSaveSchema.add_column("player_loan", "return_reason", "TEXT NOT NULL DEFAULT ''")


static func _player_update(state: Dictionary, _budget_usec: int) -> bool:
	if int(state["max_rowid"]) < 0:
		state["max_rowid"] = int(PLDatabase.row(
			"SELECT COALESCE(MAX(rowid), 0) AS n FROM player;").get("n", 0))
	var max_rowid := int(state["max_rowid"])
	var rowid := int(state["rowid"])
	if rowid < max_rowid:
		var stop := mini(rowid + UPDATE_CHUNK, max_rowid)
		PLDatabase.execute(
			"UPDATE player SET homegrown_club_id = club_id WHERE homegrown_club_id = '' "
			+ "AND rowid > ? AND rowid <= ?;", [rowid, stop])
		PLDatabase.execute(
			"UPDATE player SET full_name = name WHERE TRIM(full_name) = '' "
			+ "AND rowid > ? AND rowid <= ?;", [rowid, stop])
		rowid = stop
	state["rowid"] = rowid
	return rowid >= max_rowid


static func _cols_post() -> void:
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


static func _vacuum(state: Dictionary, budget_usec: int) -> bool:
	var deferred: Array = state.get("deferred_indexes", [])
	if not bool(state["changed"]) and deferred.is_empty():
		state["phase"] = "done"
		state["done"] = true
		return true
	if not state.has("vac_thread"):
		var path := PLDatabase.current_path()
		if path == "" or PLDatabase.get_db() == null:
			state["phase"] = "done"
			state["done"] = true
			return true
		if PLDatabase._depth > 0:
			LeagueSaveMigrate.run_sqls(deferred)
			state["phase"] = "done"
			state["done"] = true
			return true
		state["vac_path"] = path
		PLDatabase.reset()
		state["vac_thread"] = LeagueSaveVacuum.start(path, deferred, bool(state["changed"]))
		return false
	var thread: Thread = state["vac_thread"]
	if budget_usec >= 0 and thread.is_alive():
		OS.delay_usec(1000)
		return false
	thread.wait_to_finish()
	state.erase("vac_thread")
	if not PLDatabase.open_path(str(state["vac_path"])):
		state["ok"] = false
		state["error"] = "cannot open %s" % str(state["vac_path"])
	state["phase"] = "done"
	state["done"] = true
	return true
