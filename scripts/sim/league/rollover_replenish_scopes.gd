class_name RolloverReplenishScopes
extends RefCounted


static func context(save: LeagueSave, competitions: Array, season_index: int, date: String,
		scoped: bool = false) -> Dictionary:
	var out := {"clubs": [], "players": []}
	if save == null or not save.ensure_open():
		return out
	var fast := _fast_ids(save, competitions, scoped)
	if fast.is_empty():
		return out
	var clubs := _clubs(fast)
	if clubs.is_empty():
		return out
	var club_ids: Array = []
	for raw in clubs:
		club_ids.append(str((raw as Dictionary).get("id", "")))
	var counts := _counts(club_ids)
	for raw in clubs:
		var club: Dictionary = raw
		var club_id := str(club.get("id", ""))
		var held: Dictionary = counts.get(club_id, {})
		(out["clubs"] as Array).append({
			"id": club_id, "stub": int(club.get("stub", 0)),
			"senior": int(held.get("senior", 0)), "gk": int(held.get("gk", 0)),
		})
	out["players"] = _players(club_ids, season_index, date)
	return out


static func _fast_ids(save: LeagueSave, competitions: Array, scoped: bool) -> Array:
	var source: Array = competitions if scoped else save.fast_competition_ids()
	var out: Array = []
	var seen := {}
	for raw in source:
		var cid := str(raw)
		if seen.has(cid):
			continue
		seen[cid] = true
		if save.is_fast(cid):
			out.append(cid)
	return out


static func _clubs(fast: Array) -> Array:
	var binds: Array = []
	for raw in fast:
		binds.append(str(raw))
	return PLDatabase.rows(
		"SELECT id, competition_id, stub FROM club WHERE competition_id IN ("
		+ ConstraintCommon.marks(fast.size()) + ") ORDER BY id;", binds)


static func _counts(club_ids: Array) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT p.club_id AS club_id, COUNT(*) AS senior, "
			+ "COALESCE(SUM(CASE WHEN p.role = 'GK' THEN 1 ELSE 0 END), 0) AS gk "
			+ "FROM player p WHERE p.club_id IN ("
			+ ConstraintCommon.marks(club_ids.size()) + ")"
			+ PlayerRoster.senior() + " GROUP BY p.club_id;", club_ids.duplicate()):
		var row: Dictionary = raw
		out[str(row.get("club_id", ""))] = {"senior": int(row.get("senior", 0)),
			"gk": int(row.get("gk", 0))}
	return out


static func _players(club_ids: Array, season_index: int, date: String) -> Array:
	var prefix := "R%d-" % season_index
	var dup_ids := _duplicate_ids(club_ids, prefix)
	var dup_numbers := _duplicate_numbers(club_ids)
	var active := _active_contracts(prefix)
	var binds: Array = club_ids.duplicate()
	binds.append(prefix + "%")
	var out: Array = []
	for raw in PLDatabase.rows(
			"SELECT p.id AS id, p.club_id AS club_id, c.stub AS stub, p.age AS age, "
			+ "p.date_of_birth AS dob, p.height AS height, p.role AS role, "
			+ "p.number AS number, p.subs AS subs, p.ovr AS ovr FROM player p "
			+ "JOIN club c ON c.id = p.club_id WHERE p.club_id IN ("
			+ ConstraintCommon.marks(club_ids.size()) + ") AND p.id LIKE ? ORDER BY p.id;",
			binds):
		var row: Dictionary = raw
		var player_id := str(row.get("id", ""))
		var club_id := str(row.get("club_id", ""))
		var role := str(row.get("role", ""))
		var subs: Variant = JSON.parse_string(str(row.get("subs", "")))
		var number := int(row.get("number", 0))
		var age := int(row.get("age", 0))
		out.append({
			"id": player_id, "club_id": club_id, "stub": int(row.get("stub", 0)),
			"unique_id": not dup_ids.has(player_id),
			"age": age, "dob_ok": _dob_ok(str(row.get("dob", "")), age, date),
			"height": int(row.get("height", 0)), "role": role, "number": number,
			"number_unique": not dup_numbers.has("%s|%d" % [club_id, number]),
			"subs_ok": _subs_ok(subs), "ovr_ok": _ovr_ok(subs, role, int(row.get("ovr", 0))),
			"contract": active.has(player_id),
		})
	return out


static func _duplicate_ids(club_ids: Array, prefix: String) -> Dictionary:
	var binds: Array = club_ids.duplicate()
	binds.append(prefix + "%")
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT p.id AS id FROM player p WHERE p.club_id IN ("
			+ ConstraintCommon.marks(club_ids.size()) + ") OR p.id LIKE ? "
			+ "GROUP BY p.id HAVING COUNT(*) > 1;", binds):
		out[str((raw as Dictionary).get("id", ""))] = true
	return out


static func _duplicate_numbers(club_ids: Array) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT p.club_id AS club_id, p.number AS number FROM player p "
			+ "WHERE p.club_id IN (" + ConstraintCommon.marks(club_ids.size()) + ") "
			+ "AND p.number > 0 GROUP BY p.club_id, p.number HAVING COUNT(*) > 1;",
			club_ids.duplicate()):
		var row: Dictionary = raw
		out["%s|%d" % [str(row.get("club_id", "")), int(row.get("number", 0))]] = true
	return out


static func _active_contracts(prefix: String) -> Dictionary:
	var out := {}
	for raw in PLDatabase.rows(
			"SELECT player_id FROM player_contract WHERE status = 'active' "
			+ "AND player_id LIKE ?;", [prefix + "%"]):
		out[str((raw as Dictionary).get("player_id", ""))] = true
	return out


static func _dob_ok(dob: String, age: int, date: String) -> bool:
	if dob.length() < 10 or date.length() < 10:
		return false
	var born := int(dob.substr(0, 4))
	var month := int(dob.substr(5, 2))
	var day := int(dob.substr(8, 2))
	var year := int(date.substr(0, 4))
	var date_month := int(date.substr(5, 2))
	var date_day := int(date.substr(8, 2))
	var at := year - born
	if month > date_month or (month == date_month and day > date_day):
		at -= 1
	return at == age


static func _subs_ok(subs: Variant) -> bool:
	if not subs is Dictionary:
		return false
	var keys := FCRatings.sub_stat_keys()
	if keys.is_empty():
		return not (subs as Dictionary).is_empty()
	for raw in keys:
		var key := str(raw)
		if not (subs as Dictionary).has(key):
			return false
		var value := int((subs as Dictionary)[key])
		if value < 1 or value > FCRatings.MAX:
			return false
	return true


static func _ovr_ok(subs: Variant, role: String, ovr: int) -> bool:
	if not subs is Dictionary:
		return false
	if role != "GK" and not FastSquadRoster.DEF_ROLES.has(role) \
			and not FastSquadRoster.MID_ROLES.has(role) \
			and not FastSquadRoster.FWD_ROLES.has(role):
		return true
	return FCRatings.overall(subs as Dictionary, role, 1) == ovr
