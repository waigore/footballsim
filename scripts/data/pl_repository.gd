class_name PLRepository
extends "res://scripts/data/pl_repository_catalogue.gd"


const CANONICAL_ROLES := ["GK", "RB", "RCB", "LCB", "LB", "RDM", "LDM", "RW", "CAM", "LW", "ST"]

static var _shared: PLRepository = null


static func shared() -> PLRepository:
	if _shared == null:
		_shared = PLRepository.new()
	return _shared


func meta() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT key, value FROM metadata;"):
		out[str(row["key"])] = str(row["value"])
	return out


static func competition_of(club_id: String) -> String:
	return shared()._cached_competition_of(club_id)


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
			starters.append(item)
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
	return {
		"id": str(row["id"]), "club_id": str(row["club_id"]), "name": str(row["name"]),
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


func player(player_id: String) -> Dictionary:
	_sync_epoch()
	if _players.has(player_id):
		return _players[player_id]
	var row := PLDatabase.row("SELECT * FROM player WHERE id = ?;", [player_id])
	if row.is_empty():
		return {}
	var out := _player_row(row)
	var season := PLDatabase.row("SELECT * FROM season_stat WHERE player_id = ?;", [player_id])
	out["season"] = season
	out["career"] = PLDatabase.row("SELECT * FROM career_stat WHERE player_id = ?;", [player_id])
	out["sim"] = sim_player(player_id)
	_players[player_id] = out
	return out

func player_by_name(club_id: String, name: String) -> Dictionary:
	var row := PLDatabase.row("SELECT id FROM player WHERE club_id = ? AND name = ?;", [club_id, name])
	return player(str(row["id"])) if not row.is_empty() else {}
