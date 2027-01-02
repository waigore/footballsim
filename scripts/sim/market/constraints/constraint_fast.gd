class_name ConstraintFast
extends RefCounted


static func ids() -> Array:
	return ["C-FAST-01"]


static func check(_ctx: Dictionary) -> Array:
	var out: Array = []
	out.append_array(_markers())
	out.append_array(_contracts())
	return out


static func _markers() -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("save_meta"):
		return out
	var row := PLDatabase.row("SELECT value FROM save_meta WHERE key = ?;",
		["fast_market_done"])
	if row.is_empty():
		return out
	var raw := str(row.get("value", ""))
	if raw == "":
		return out
	var json := JSON.new()
	if json.parse(raw) != OK or not json.data is Dictionary:
		out.append(ConstraintCommon.breach("C-FAST-01",
			"fast_market_done is not a JSON object"))
		return out
	for raw_key in (json.data as Dictionary).keys():
		var key := str(raw_key)
		var parts: PackedStringArray = key.split("|")
		if parts.size() != 2 or str(parts[0]) == "" or str(parts[1]) == "":
			out.append(ConstraintCommon.breach("C-FAST-01",
				"fast_market_done key '%s' is malformed" % key))
		var value: Variant = (json.data as Dictionary)[raw_key]
		if not (value is int or value is float) or float(value) < 0.0:
			out.append(ConstraintCommon.breach("C-FAST-01",
				"fast_market_done key '%s' has a bad count" % key))
	return out


static func _contracts() -> Array:
	var out: Array = []
	if not PLDatabase.table_exists("save_competition") \
			or not PLDatabase.table_exists("player_contract") \
			or not PLDatabase.table_exists("player"):
		return out
	var scope := (" FROM player p JOIN club c ON c.id = p.club_id "
		+ "JOIN save_competition s ON s.competition_id = c.competition_id "
		+ "WHERE s.active = 1 AND s.detail = 'fast' AND c.stub = 0"
		+ PlayerRoster.senior())
	var missing := PLDatabase.rows("SELECT p.id, p.club_id" + scope
		+ " AND NOT EXISTS (SELECT 1 FROM player_contract pc WHERE pc.player_id = p.id "
		+ "AND pc.status = 'active') ORDER BY p.id LIMIT 20;")
	for raw in missing:
		var row: Dictionary = raw
		out.append(ConstraintCommon.breach("C-FAST-01",
			"%s has no active contract at %s" % [str(row.get("id", "")),
				str(row.get("club_id", ""))]))
	var wrong := PLDatabase.rows(
		"SELECT pc.player_id, pc.club_id AS contract_club, p.club_id AS player_club"
		+ scope.replace("FROM player p", "FROM player_contract pc "
			+ "JOIN player p ON p.id = pc.player_id")
		+ " AND pc.status = 'active' AND pc.club_id <> p.club_id "
		+ (" AND NOT EXISTS (SELECT 1 FROM player_loan l WHERE l.player_id = pc.player_id "
			+ "AND l.status = 'active' AND l.parent_club_id = pc.club_id) "
			if PLDatabase.table_exists("player_loan") else "")
		+ "ORDER BY pc.player_id LIMIT 20;")
	for raw in wrong:
		var row: Dictionary = raw
		out.append(ConstraintCommon.breach("C-FAST-01",
			"%s active contract sits at %s but the player is at %s" % [
				str(row.get("player_id", "")), str(row.get("contract_club", "")),
				str(row.get("player_club", ""))]))
	var multi := PLDatabase.rows(
		"SELECT pc.player_id, COUNT(*) AS n"
		+ scope.replace("FROM player p", "FROM player_contract pc "
			+ "JOIN player p ON p.id = pc.player_id")
		+ " AND pc.status = 'active' GROUP BY pc.player_id HAVING n > 1 "
		+ "ORDER BY pc.player_id LIMIT 20;")
	for raw in multi:
		var row: Dictionary = raw
		out.append(ConstraintCommon.breach("C-FAST-01",
			"%s holds %d active contracts at %s" % [str(row.get("player_id", "")),
				int(row.get("n", 0)), str(row.get("player_club", ""))]))
	return out
