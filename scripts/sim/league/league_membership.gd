class_name LeagueMembership
extends RefCounted


static var quiet_cache := false
static var _quiet_epoch := -1
static var _quiet_cache: Dictionary = {}


static func _member_key(competition_id: String, role: String) -> String:
	return competition_id + "\u001f" + role


static func _ensure_quiet() -> void:
	if _quiet_epoch != PLDatabase.db_epoch:
		_quiet_cache.clear()
		_quiet_epoch = PLDatabase.db_epoch


static func clear_quiet_cache() -> void:
	_quiet_cache.clear()
	_quiet_epoch = -1


static func prime_all() -> void:
	if not quiet_cache:
		return
	_quiet_epoch = PLDatabase.db_epoch
	_quiet_cache.clear()
	for row in PLDatabase.rows(
			"SELECT competition_id, member_id, role FROM competition_member "
			+ "WHERE member_kind = 'club' ORDER BY competition_id, role, member_id;"):
		var key := _member_key(str(row["competition_id"]), str(row["role"]))
		if not _quiet_cache.has(key):
			_quiet_cache[key] = []
		(_quiet_cache[key] as Array).append(str(row["member_id"]))


static func members(competition_id: String, role: String) -> Array:
	if quiet_cache:
		_ensure_quiet()
		var key := _member_key(competition_id, role)
		if _quiet_cache.has(key):
			return (_quiet_cache[key] as Array).duplicate()
		return []
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ? ORDER BY member_id;",
			[competition_id, role]):
		out.append(str(row["member_id"]))
	return out


static func _invalidate_role(competition_id: String, role: String) -> void:
	if quiet_cache:
		_ensure_quiet()
		_quiet_cache[_member_key(competition_id, role)] = []


static func members_by_role(competition_id: String) -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT role, member_id FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' ORDER BY role, member_id;", [competition_id]):
		var role := str(row["role"])
		if not out.has(role):
			out[role] = []
		(out[role] as Array).append(str(row["member_id"]))
	return out


static func add_roles(entries: Array, overwrite: bool = true) -> bool:
	if entries.is_empty():
		return true
	var rows: Array = []
	for entry in entries:
		var trio: Array = entry
		rows.append([str(trio[0]), "club", str(trio[1]), str(trio[2])])
	if quiet_cache:
		_ensure_quiet()
		for entry in entries:
			var trio2: Array = entry
			var key := _member_key(str(trio2[0]), str(trio2[2]))
			var list: Array = (_quiet_cache.get(key, []) as Array).duplicate()
			var club := str(trio2[1])
			if not list.has(club):
				list.append(club)
				list.sort()
			_quiet_cache[key] = list
		LeagueTieStore.QuietCache.buffer_member_rows(rows)
		return true
	return PLDatabase.insert_many("competition_member",
		["competition_id", "member_kind", "member_id", "role"], rows,
		"REPLACE" if overwrite else "IGNORE")


static func replace_role(competition_id: String, role: String, clubs: Array) -> bool:
	_clear_role(competition_id, role)
	if clubs.is_empty():
		return true
	var entries: Array = []
	for club in clubs:
		entries.append([competition_id, str(club), role])
	return add_roles(entries)


static func clear_club(club_id: String, keep_cups: bool = false) -> void:
	if quiet_cache:
		clear_quiet_cache()
	if not keep_cups:
		PLDatabase.execute(
			"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ?;",
			[club_id])
		return
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE member_kind = 'club' AND member_id = ? "
		+ "AND competition_id NOT IN (SELECT id FROM competition "
		+ "WHERE json_extract(rules, '$.kind') IN ('cup', 'supercup'));", [club_id])


static func clear_competitions(competition_ids: Array, clubs_only: bool = true) -> void:
	if quiet_cache:
		clear_quiet_cache()
	var rows: Array = []
	for cid in competition_ids:
		rows.append([str(cid)])
	if rows.is_empty():
		return
	var where := " AND member_kind = 'club'" if clubs_only else ""
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ?" + where + ";", rows)


static func clear_members(pairs: Array) -> void:
	if quiet_cache:
		clear_quiet_cache()
	if pairs.is_empty():
		return
	PLDatabase.update_many(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
		+ "AND member_id = ?;", pairs)


static func clear_drops(keep_competition_ids: Array = []) -> void:
	if quiet_cache:
		clear_quiet_cache()
	if keep_competition_ids.is_empty():
		PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%';")
		return
	var filters: Array = []
	for _competition_id in keep_competition_ids:
		filters.append("competition_id != ?")
	PLDatabase.execute("DELETE FROM competition_member WHERE role LIKE 'drop:%' "
		+ "AND (%s);" % " AND ".join(filters), keep_competition_ids)


static func move_club(club_id: String, competition_id: String, keep_cups: bool = false) -> void:
	var duals := _dual_leagues(club_id)
	clear_club(club_id, keep_cups)
	add_roles([[competition_id, club_id, "member"]])
	var kept: Array = []
	for cid in duals:
		if str(cid) != competition_id:
			kept.append([str(cid), club_id, "member"])
	add_roles(kept, false)
	PLDatabase.execute("UPDATE club SET competition_id = ? WHERE id = ?;",
		[competition_id, club_id])


static func apply_deferred(blob: Dictionary) -> void:
	var clears: Array = blob.get("member_clears", [])
	if not clears.is_empty():
		PLDatabase.update_many(
			"DELETE FROM competition_member WHERE competition_id = ? "
			+ "AND member_kind = 'club' AND role = ?;", clears)
	var adds: Array = blob.get("member_adds", [])
	if not adds.is_empty():
		PLDatabase.insert_many("competition_member",
			["competition_id", "member_kind", "member_id", "role"], adds, "REPLACE")


static func _dual_leagues(club_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT competition_id FROM competition_member WHERE member_kind = 'club' "
			+ "AND member_id = ? AND role = 'member' AND competition_id LIKE ? "
			+ "AND competition_id != COALESCE((SELECT competition_id FROM club WHERE id = ?), '');",
			[club_id, CustomCompetitionSchema.CUSTOM_PREFIX + "%", club_id]):
		out.append(str(row["competition_id"]))
	return out


static func _clear_role(competition_id: String, role: String) -> void:
	_invalidate_role(competition_id, role)
	if quiet_cache:
		LeagueTieStore.QuietCache.buffer_member_clear(competition_id, role)
		return
	PLDatabase.execute(
		"DELETE FROM competition_member WHERE competition_id = ? AND member_kind = 'club' "
		+ "AND role = ?;", [competition_id, role])
