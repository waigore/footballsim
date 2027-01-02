class_name SeasonArchive
extends RefCounted


const LIVE_TABLES := [
	"league_fixture", "league_table", "league_player_stat",
	"league_discipline", "match_event", "goal_highlight", "cup_round", "cup_tie",
	"job_fixture_stat",
]


static func write(season: LeagueSeason, season_index: int) -> Dictionary:
	if season == null or season.save == null or season.record == null:
		return {"clubs": 0, "players": 0}
	var clubs := 0
	var comps: Array = []
	for row in PLDatabase.rows(
			"SELECT DISTINCT competition_id FROM league_table ORDER BY competition_id;"):
		comps.append(str(row["competition_id"]))
	for cid in comps:
		for raw in season.record.standings.table(str(cid)):
			var row: Dictionary = raw
			var ok := PLDatabase.execute(
				"INSERT OR REPLACE INTO season_archive (season_index, competition_id, club_id, "
				+ "club_name, position, played, won, drawn, lost, gf, ga, points, group_id) "
				+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
				[season_index, str(cid), str(row.get("club_id", "")),
				 str(row.get("club_name", "")), int(row.get("position", 0)),
				 int(row.get("played", 0)), int(row.get("won", 0)), int(row.get("drawn", 0)),
				 int(row.get("lost", 0)), int(row.get("gf", 0)), int(row.get("ga", 0)),
				 int(row.get("points", 0)), str(row.get("group", ""))])
			clubs += 1 if ok else 0
	var players := 0
	for row in PLDatabase.rows(
			"SELECT s.*, p.name AS player_name FROM league_player_stat s "
			+ "LEFT JOIN player p ON p.id = s.player_id;"):
		var ok := PLDatabase.execute(
			"INSERT OR REPLACE INTO player_season_archive (season_index, player_id, "
			+ "player_name, competition_id, club_id, apps, goals, assists, yellow, red, "
			+ "clean_sheets) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
			[season_index, str(row.get("player_id", "")), str(row.get("player_name", "")),
			 str(row.get("competition_id", "")), str(row.get("club_id", "")),
			 int(row.get("apps", 0)), int(row.get("goals", 0)), int(row.get("assists", 0)),
			 int(row.get("yellow", 0)), int(row.get("red", 0)),
			 int(row.get("clean_sheets", 0))])
		players += 1 if ok else 0
	return {"clubs": clubs, "players": players}


static func archive_cycle(season: LeagueSeason, comps: Array, played_index: int) -> int:
	if season == null or comps.is_empty():
		return 0
	var written := 0
	var rows: Array = []
	for cid in comps:
		for raw in season.record.standings.table(str(cid)):
			var row: Dictionary = raw
			rows.append([played_index, str(cid), str(row.get("club_id", "")),
				str(row.get("club_name", "")), int(row.get("position", 0)),
				int(row.get("played", 0)), int(row.get("won", 0)), int(row.get("drawn", 0)),
				int(row.get("lost", 0)), int(row.get("gf", 0)), int(row.get("ga", 0)),
				int(row.get("points", 0)), str(row.get("group", ""))])
			written += 1
	PLDatabase.insert_many("season_archive", ["season_index", "competition_id", "club_id",
		"club_name", "position", "played", "won", "drawn", "lost", "gf", "ga", "points",
		"group_id"], rows, "REPLACE")
	return written


static func archive_players(season: LeagueSeason, comps: Array, played_index: int) -> int:
	if season == null or season.save == null or comps.is_empty():
		return 0
	var rows := PLDatabase.select_in(
		"SELECT s.player_id, COALESCE(p.name, '') AS player_name, s.competition_id, "
		+ "s.club_id, s.apps, s.goals, s.assists, s.yellow, s.red, s.clean_sheets "
		+ "FROM league_player_stat s LEFT JOIN player p ON p.id = s.player_id WHERE",
		"s.competition_id", comps)
	var binds: Array = []
	for raw in rows:
		var row: Dictionary = raw
		binds.append([played_index, str(row.get("player_id", "")),
			str(row.get("player_name", "")), str(row.get("competition_id", "")),
			str(row.get("club_id", "")), int(row.get("apps", 0)), int(row.get("goals", 0)),
			int(row.get("assists", 0)), int(row.get("yellow", 0)), int(row.get("red", 0)),
			int(row.get("clean_sheets", 0))])
	if binds.is_empty():
		return 0
	PLDatabase.insert_many("player_season_archive", ["season_index", "player_id",
		"player_name", "competition_id", "club_id", "apps", "goals", "assists",
		"yellow", "red", "clean_sheets"], binds, "REPLACE")
	return binds.size()


static func clear_match_events(competition_ids: Array) -> void:
	if competition_ids.is_empty():
		return
	var binds: Array = []
	for cid in competition_ids:
		binds.append([str(cid)])
	PLDatabase.update_many(
		"DELETE FROM match_event WHERE fixture_id IN (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ?);", binds)
	PLDatabase.update_many(
		"DELETE FROM goal_highlight WHERE fixture_id IN (SELECT id FROM league_fixture "
		+ "WHERE competition_id = ?);", binds)


static func clear_live(season: LeagueSeason) -> bool:
	if season == null or season.save == null or not season.save.ensure_open():
		return false
	AvailabilityBoundarySnapshot.snapshot_boundary_prior(season)
	LeagueSplits.clear(season)
	PLDatabase.transaction("BEGIN TRANSACTION;")
	for table in LIVE_TABLES:
		PLDatabase.execute("DELETE FROM %s;" % table)
	PLDatabase.transaction("COMMIT;")
	BanScope.rescope_leagues_all()
	BanScope.boundary()
	return true


static func settle_bans() -> Dictionary:
	if not BanScope.available():
		return {"rescoped": 0, "lapsed": 0}
	BanScope.rescope_leagues_all()
	return BanScope.boundary()


static func table(season_index: int, competition_id: String) -> Array:
	var sql := ("SELECT * FROM season_archive WHERE season_index = ?")
	var bindings: Array = [season_index]
	if competition_id != "":
		sql += " AND competition_id = ?"
		bindings.append(competition_id)
	return PLDatabase.rows(
		sql + " ORDER BY competition_id, group_id, position ASC;", bindings)
