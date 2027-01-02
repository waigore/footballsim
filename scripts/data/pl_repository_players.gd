class_name PLRepositoryPlayers
extends "res://scripts/data/pl_repository_doors.gd"

static var _players_shared: PLRepositoryPlayers = null


static func shared() -> PLRepositoryPlayers:
	if _players_shared == null:
		_players_shared = PLRepositoryPlayers.new()
	return _players_shared


func team(club_id: String) -> Dictionary:
	_sync_epoch()
	if _teams.has(club_id):
		return _teams[club_id]
	var base := club(club_id)
	if base.is_empty():
		return {}
	var starters: Array = []
	var bench: Array = []
	for p in squad(club_id):
		var item := {
			"id": p["id"], "name": p["name"], "number": p["number"], "role": p["role"],
			"pos": p["pos"], "ovr": p["ovr"], "pac": p["pac"], "sho": p["sho"],
			"pas": p["pas"], "dri": p["dri"], "def": p["def"], "phy": p["phy"],
			"sta": p["sta"], "height": p["height"], "gk": p.get("gk", {}),
			"subs": p.get("subs", {}),
		}
		if str(p["squad"]) == "bench":
			bench.append(item)
		else:
			var seated := item.duplicate()
			seated["shirt"] = starters.size() + 1
			starters.append(seated)
	var out := base.duplicate()
	out["starters"] = starters
	out["bench"] = bench
	out.erase("table")
	_teams[club_id] = out
	return out


func squad(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM player WHERE club_id = ?" + PlayerRoster.senior() + " ORDER BY ord;",
			[club_id]):
		out.append(_player_row(row))
	return out


func academy(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT * FROM player WHERE club_id = ?" + PlayerRoster.academy() + " ORDER BY ord;",
			[club_id]):
		out.append(_player_row(row))
	return out


func _player_row(row: Dictionary) -> Dictionary:
	var gk := {}
	if row.get("gk_div") != null:
		gk = {
			"div": int(row["gk_div"]), "han": int(row["gk_han"]), "kic": int(row["gk_kic"]),
			"ref": int(row["gk_ref"]), "spd": int(row["gk_spd"]),
		}
	var subs := _json_field(row.get("subs"))
	var phy := int(row["phy"])
	var sta := int(subs.get("stamina", phy))
	if sta <= 0:
		sta = maxi(phy, 1)
	var full := str(row.get("full_name", "")).strip_edges()
	if full == "":
		full = str(row["name"])
	return {
		"id": str(row["id"]), "club_id": str(row["club_id"]), "name": str(row["name"]),
		"full_name": full,
		"number": int(row["number"]), "role": str(row["role"]), "pos": str(row["pos"]),
		"ovr": int(row["ovr"]), "pac": int(row["pac"]), "sho": int(row["sho"]),
		"pas": int(row["pas"]), "dri": int(row["dri"]), "def": int(row["def"]),
		"phy": phy, "sta": sta, "height": int(row["height"]), "gk": gk,
		"squad": str(row["squad"]), "age": int(row["age"]), "nationality": str(row["nationality"]),
		"date_of_birth": str(row["date_of_birth"]), "espn_id": str(row["espn_id"]),
		"subs": subs,
		"extras": _json_field(row.get("extras")),
		"roster": str(row.get("roster", "senior")),
		"homegrown_club_id": str(row.get("homegrown_club_id", "")),
		"ratings_matched": int(row.get("ratings_matched", 0)) == 1,
	}


func leaders(limit: int = 6, stat: String = "goals", competition_id: String = "") -> Array:
	if not LeagueLedger.bound():
		return super.leaders(limit, stat, competition_id)
	var out: Array = []
	for row in LeagueLedger.leaders(limit, competition_id, stat):
		var line: Dictionary = row.duplicate()
		line["matches"] = int(row.get("apps", 0))
		out.append(line)
	return out


func fixtures(club_id: String = "", limit: int = 8, competition_id: String = "") -> Array:
	if not LeagueLedger.bound():
		return super.fixtures(club_id, limit, competition_id)
	if competition_id == "" or PLCompetitions.season_owns(competition_id):
		return LeagueLedger.fixtures(club_id, limit, competition_id)
	return []


func upcoming(club_id: String = "", limit: int = 6, competition_id: String = "") -> Array:
	if not LeagueLedger.bound():
		return super.upcoming(club_id, limit, competition_id)
	if competition_id == "" or PLCompetitions.season_owns(competition_id):
		return LeagueLedger.upcoming(club_id, limit, competition_id)
	return []


func player(player_id: String) -> Dictionary:
	_sync_epoch()
	if _players.has(player_id):
		return _players[player_id]
	var row := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return {}
	var out := _player_row(row)
	if LeagueLedger.bound():
		out["season"] = _save_season_line(player_id)
		out["career"] = _save_career_line(player_id)
	else:
		var season := PLDatabase.row("SELECT * FROM season_stat WHERE player_id = ?;", [player_id])
		out["season"] = season
		out["career"] = PLDatabase.row("SELECT * FROM career_stat WHERE player_id = ?;", [player_id])
	out["sim"] = sim_player(player_id)
	_players[player_id] = out
	return out


static func _save_season_index() -> int:
	if not PLDatabase.table_exists("save_meta"):
		return 0
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'season_index';")
	return int(str(row.get("value", "0")))


static func _save_meta_value(key: String) -> String:
	if not PLDatabase.table_exists("save_meta"):
		return ""
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;", [key])
	return str(row.get("value", ""))


static func _save_season_line(player_id: String) -> Dictionary:
	if player_id == "" or not PLDatabase.table_exists("league_player_stat"):
		return {}
	var row := PLDatabase.row(
		"SELECT COALESCE(SUM(apps), 0) AS apps, COALESCE(SUM(goals), 0) AS goals, "
		+ "COALESCE(SUM(assists), 0) AS assists, COALESCE(SUM(yellow), 0) AS yellow, "
		+ "COALESCE(SUM(red), 0) AS red FROM league_player_stat "
		+ "WHERE player_id = ? AND season_index = ?;", [player_id, _save_season_index()])
	var apps := int(row.get("apps", 0))
	if apps <= 0:
		return {}
	return {
		"matches": apps, "apps": apps, "starts": 0, "minutes": 0,
		"goals": int(row.get("goals", 0)),
		"assists": int(row.get("assists", 0)), "yellow": int(row.get("yellow", 0)),
		"red": int(row.get("red", 0)), "season_label": _save_meta_value("season_label"),
	}


static func _save_career_line(player_id: String) -> Dictionary:
	if player_id == "":
		return {}
	var parts: Array = []
	var bindings: Array = []
	for table in ["league_player_stat", "player_season_archive"]:
		if PLDatabase.table_exists(table):
			parts.append("SELECT apps, goals, assists, yellow, red FROM %s WHERE player_id = ?" % table)
			bindings.append(player_id)
	if parts.is_empty():
		return {}
	var row := PLDatabase.row(
		"SELECT COALESCE(SUM(apps), 0) AS apps, COALESCE(SUM(goals), 0) AS goals, "
		+ "COALESCE(SUM(assists), 0) AS assists, COALESCE(SUM(yellow), 0) AS yellow, "
		+ "COALESCE(SUM(red), 0) AS red FROM (" + " UNION ALL ".join(parts) + ");", bindings)
	var apps := int(row.get("apps", 0))
	if apps <= 0:
		return {}
	return {
		"matches": apps, "apps": apps, "goals": int(row.get("goals", 0)),
		"assists": int(row.get("assists", 0)), "yellow": int(row.get("yellow", 0)),
		"red": int(row.get("red", 0)),
	}


func player_by_name(club_id: String, name: String) -> Dictionary:
	var row := PLDatabase.row("SELECT id FROM player WHERE club_id = ? AND name = ?;", [club_id, name])
	return player(str(row["id"])) if not row.is_empty() else {}
