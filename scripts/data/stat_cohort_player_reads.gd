class_name StatCohortPlayerReads
extends RefCounted

const PLAYER_SELECT := (
	"SELECT id, club_id, name, role, pos, ovr, pac, sho, pas, dri, def, phy, "
	+ "gk_div, gk_han, gk_kic, gk_ref, gk_spd, age, subs FROM player WHERE"
)


static func clean_sheets_available(kind: String) -> bool:
	if not PLDatabase.table_exists("league_player_stat"):
		return false
	if not LeagueSaveSchema.columns("league_player_stat").has("clean_sheets"):
		return false
	if kind == "career" and PLDatabase.table_exists("player_season_archive") \
			and not LeagueSaveSchema.columns("player_season_archive").has("clean_sheets"):
		return false
	return true


static func player_base(club_ids: Array, include_free: bool) -> Dictionary:
	var out := {}
	for row in PLDatabase.select_in(PLAYER_SELECT, "club_id", club_ids):
		out[str(row.get("id", ""))] = row
	if include_free:
		for row in PLDatabase.rows(PLAYER_SELECT + " club_id = '';"):
			out[str(row.get("id", ""))] = row
	return out


static func player_detailed(key: String, club_ids: Array,
		include_free: bool) -> Dictionary:
	var out := {}
	var sql := "SELECT id, json_extract(subs, '$.\"%s\"') AS v FROM player WHERE" % key
	var rows := PLDatabase.select_in(sql, "club_id", club_ids)
	if include_free:
		rows.append_array(PLDatabase.rows(sql + " club_id = '';"))
	for row in rows:
		var value: Variant = row.get("v", null)
		if value != null:
			out[str(row.get("id", ""))] = float(value)
	return out


static func contracts() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_contract"):
		return out
	for row in PLDatabase.rows(
			"SELECT player_id, wage, end_date FROM player_contract "
			+ "WHERE status = 'active' ORDER BY player_id, start_date DESC;"):
		var pid := str(row.get("player_id", ""))
		if out.has(pid):
			continue
		out[pid] = {"wage": float(row.get("wage", 0)),
			"end_date": str(row.get("end_date", ""))}
	return out


static func season_stats() -> Dictionary:
	var out := {}
	if LeagueSave.current != null:
		if not PLDatabase.table_exists("league_player_stat"):
			return out
		var clean := "COALESCE(SUM(clean_sheets), 0) AS clean_sheets" \
			if LeagueSaveSchema.columns("league_player_stat").has("clean_sheets") \
			else "0 AS clean_sheets"
		var sql := "SELECT player_id, COALESCE(SUM(apps), 0) AS apps, "
		sql += "COALESCE(SUM(goals), 0) AS goals, COALESCE(SUM(assists), 0) AS assists, "
		sql += "COALESCE(SUM(yellow), 0) AS yellow, COALESCE(SUM(red), 0) AS red, "
		sql += clean
		sql += " FROM league_player_stat WHERE season_index = ? GROUP BY player_id;"
		for row in PLDatabase.rows(sql, [LeagueSave.current.season_index()]):
			out[str(row.get("player_id", ""))] = _stat_line(row)
		return out
	if not PLDatabase.table_exists("season_stat"):
		return out
	for row in PLDatabase.rows(
			"SELECT player_id, matches, starts, minutes, goals, assists, yellow, red "
			+ "FROM season_stat;"):
		var line := _stat_line(row)
		line["starts"] = float(row.get("starts", 0))
		line["minutes"] = float(row.get("minutes", 0))
		out[str(row.get("player_id", ""))] = line
	return out


static func career_stats() -> Dictionary:
	var out := {}
	if LeagueSave.current != null:
		var parts: Array = []
		for table in ["league_player_stat", "player_season_archive"]:
			if PLDatabase.table_exists(table):
				var clean := "clean_sheets" \
					if LeagueSaveSchema.columns(table).has("clean_sheets") else "0 AS clean_sheets"
				parts.append("SELECT player_id, apps, goals, assists, yellow, red, %s FROM %s"
					% [clean, table])
		if parts.is_empty():
			return out
		var sql := "SELECT player_id, COALESCE(SUM(apps), 0) AS apps, "
		sql += "COALESCE(SUM(goals), 0) AS goals, COALESCE(SUM(assists), 0) AS assists, "
		sql += "COALESCE(SUM(yellow), 0) AS yellow, COALESCE(SUM(red), 0) AS red, "
		sql += "COALESCE(SUM(clean_sheets), 0) AS clean_sheets FROM ("
		sql += " UNION ALL ".join(PackedStringArray(parts)) + ") GROUP BY player_id;"
		for row in PLDatabase.rows(sql):
			out[str(row.get("player_id", ""))] = _stat_line(row)
		return out
	if not PLDatabase.table_exists("career_stat"):
		return out
	for row in PLDatabase.rows("SELECT player_id, matches, goals, assists FROM career_stat;"):
		out[str(row.get("player_id", ""))] = _stat_line(row)
	return out


static func forms() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_form"):
		return out
	for row in PLDatabase.rows(
			"SELECT player_id, AVG(rating) AS avg FROM player_form GROUP BY player_id;"):
		var avg: Variant = row.get("avg", null)
		if avg == null:
			continue
		out[str(row.get("player_id", ""))] = clampf(float(avg), PlayerForm.FLOOR,
			PlayerForm.CEILING)
	return out


static func potentials() -> Dictionary:
	var out := {}
	if not PLDatabase.table_exists("player_development"):
		return out
	for row in PLDatabase.rows("SELECT player_id, potential FROM player_development;"):
		out[str(row.get("player_id", ""))] = int(row.get("potential", 0))
	return out


static func market_values(players: Dictionary, contracts_by_player: Dictionary,
		season: Dictionary, potentials: Dictionary = {}) -> Dictionary:
	var out := {}
	var date := _valuation_date()
	for raw_id in players.keys():
		var pid := str(raw_id)
		var player := _valuation_doc(players[raw_id], season.get(pid, {}))
		out[pid] = float(MarketValuation.value(player, contracts_by_player.get(pid, {}), date,
			int(potentials.get(pid, 0))))
	return out


static func base_values(players: Dictionary, contracts_by_player: Dictionary,
		season: Dictionary) -> Dictionary:
	var out := {}
	var date := _valuation_date()
	for raw_id in players.keys():
		var pid := str(raw_id)
		var player := _valuation_doc(players[raw_id], season.get(pid, {}))
		out[pid] = float(MarketValuation.base_value(player,
			contracts_by_player.get(pid, {}), date))
	return out


static func _valuation_date() -> String:
	if LeagueSave.current == null:
		return ""
	return LeagueSave.current.current_date()


static func _valuation_doc(raw: Variant, raw_season: Variant) -> Dictionary:
	var row: Dictionary = raw if raw is Dictionary else {}
	var season_line: Dictionary = raw_season if raw_season is Dictionary else {}
	var age: Variant = row.get("age", null)
	return {
		"ovr": int(row.get("ovr", 0)), "age": int(age) if age != null else 0,
		"pos": str(row.get("pos", row.get("role", ""))),
		"season": {"matches": int(season_line.get("apps", 0)),
			"goals": int(season_line.get("goals", 0)),
			"assists": int(season_line.get("assists", 0))},
	}


static func _stat_line(row: Dictionary) -> Dictionary:
	var apps: Variant = row.get("apps", null)
	if apps == null:
		apps = row.get("matches", 0)
	return {"apps": float(apps), "goals": float(row.get("goals", 0)),
		"assists": float(row.get("assists", 0)), "yellow": float(row.get("yellow", 0)),
		"red": float(row.get("red", 0)), "clean_sheets": float(row.get("clean_sheets", 0))}
