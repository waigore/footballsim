class_name FastSquadRoster
extends RefCounted


const DEFAULT_MEDIAN := 60
const DEF_ROLES := ["RB", "RCB", "LCB", "LB"]
const MID_ROLES := ["RDM", "LDM", "CAM"]
const FWD_ROLES := ["RW", "LW", "ST"]
const BUCKETS := ["DEF", "MID", "FWD"]


static func read(fast: Array, season_key: String) -> Dictionary:
	var clubs := _clubs(fast)
	if clubs.is_empty():
		return {"clubs": [], "state": {}, "medians": {}}
	var club_ids: Array = []
	for raw in clubs: club_ids.append(str((raw as Dictionary).get("id", "")))
	var state := _rosters(_player_rows(club_ids, season_key), clubs)
	var medians := _medians(clubs, state)
	return {"clubs": clubs, "state": state, "medians": medians}


static func _clubs(fast: Array) -> Array:
	var marks := ConstraintCommon.marks(fast.size())
	var binds: Array = []
	for cid in fast: binds.append(str(cid))
	if PLDatabase.table_exists("club_seat") and PLDatabase.table_exists("manager"):
		return PLDatabase.rows(
			"SELECT c.id, c.competition_id, c.name, c.country, c.capacity, c.stub, "
			+ "m.name AS manager_name, k.name AS caretaker_name FROM club c "
			+ "LEFT JOIN club_seat s ON s.club_id = c.id "
			+ "LEFT JOIN manager m ON m.manager_id = s.manager_id "
			+ "LEFT JOIN manager k ON k.manager_id = s.caretaker_id "
			+ "WHERE c.stub = 0 AND c.competition_id IN (" + marks + ") ORDER BY c.id;",
			binds)
	# gd-tools: no cover start
	return PLDatabase.rows(
		"SELECT id, competition_id, name, country, capacity, stub FROM club "
		+ "WHERE stub = 0 AND competition_id IN (" + marks + ") ORDER BY id;", binds)
	# gd-tools: no cover end


static func _player_rows(club_ids: Array, season_key: String) -> Array:
	var marks := ConstraintCommon.marks(club_ids.size())
	var binds: Array = club_ids.duplicate()
	binds.append(season_key + "%")
	var columns := "id, club_id, name, number, role, ovr, ord"
	if LeagueSaveSchema.columns("player").has("full_name"): columns += ", full_name"
	if PlayerRoster.available(): columns += ", roster"
	return PLDatabase.rows(
		"SELECT " + columns + " FROM player WHERE club_id IN (" + marks + ") OR id LIKE ? "
		+ "ORDER BY club_id, id;", binds)


static func _rosters(players: Array, clubs: Array) -> Dictionary:
	var senior := {}
	var ovr_by := {}
	var gk := {}
	var buckets := {}
	var numbers := {}
	var names := {}
	var max_ord := {}
	var ids := {}
	for raw in players:
		var row: Dictionary = raw
		ids[str(row.get("id", ""))] = true
		var club_id := str(row.get("club_id", ""))
		if not names.has(club_id):
			names[club_id] = []
		var player_name := str(row.get("name", ""))
		if player_name != "":
			(names[club_id] as Array).append(player_name)
		var player_full := str(row.get("full_name", ""))
		if player_full != "" and player_full != player_name:
			(names[club_id] as Array).append(player_full)
		if not numbers.has(club_id):
			numbers[club_id] = {}
		var number := int(row.get("number", 0))
		if number > 0:
			(numbers[club_id] as Dictionary)[number] = true
		max_ord[club_id] = maxi(int(max_ord.get(club_id, -1)), int(row.get("ord", -1)))
		if str(row.get("roster", "senior")) != "senior": continue
		if not senior.has(club_id):
			senior[club_id] = []
		(senior[club_id] as Array).append(row)
		if not ovr_by.has(club_id):
			ovr_by[club_id] = []
		(ovr_by[club_id] as Array).append(int(row.get("ovr", 0)))
		var role := str(row.get("role", ""))
		if role == "GK":
			gk[club_id] = int(gk.get(club_id, 0)) + 1
			continue
		var bucket := _bucket_of(role)
		if bucket == "":
			continue
		if not buckets.has(club_id):
			buckets[club_id] = {"DEF": 0, "MID": 0, "FWD": 0}
		(buckets[club_id] as Dictionary)[bucket] = int(
			(buckets[club_id] as Dictionary).get(bucket, 0)) + 1
	for raw in clubs:
		var club_id := str((raw as Dictionary).get("id", ""))
		if not senior.has(club_id):
			senior[club_id] = []
		if not ovr_by.has(club_id):
			ovr_by[club_id] = []
		if not gk.has(club_id):
			gk[club_id] = 0
		if not buckets.has(club_id):
			buckets[club_id] = {"DEF": 0, "MID": 0, "FWD": 0}
		if not numbers.has(club_id):
			numbers[club_id] = {}
		if not names.has(club_id):
			names[club_id] = []
		if not max_ord.has(club_id):
			max_ord[club_id] = -1
	return {"senior": senior, "ovr": ovr_by, "gk": gk, "buckets": buckets,
		"numbers": numbers, "names": names, "max_ord": max_ord, "ids": ids}


static func _medians(clubs: Array, state: Dictionary) -> Dictionary:
	var by_competition := {}
	for raw in clubs:
		var club: Dictionary = raw
		var cid := str(club.get("competition_id", ""))
		if not by_competition.has(cid): by_competition[cid] = []
		var club_id := str(club.get("id", ""))
		(by_competition[cid] as Array).append_array(
			(state["ovr"] as Dictionary).get(club_id, []) as Array)
	var out := {}
	for cid in by_competition.keys():
		out[str(cid)] = _median(by_competition[cid] as Array)
	return out


static func _median(values: Array) -> int:
	if values.is_empty(): return DEFAULT_MEDIAN
	var sorted: Array = values.duplicate()
	sorted.sort()
	return int(sorted[sorted.size() / 2])


static func _bucket_of(role: String) -> String:
	if DEF_ROLES.has(role):
		return "DEF"
	if MID_ROLES.has(role):
		return "MID"
	if FWD_ROLES.has(role):
		return "FWD"
	return ""
