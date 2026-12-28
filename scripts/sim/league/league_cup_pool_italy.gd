class_name LeagueCupPoolItaly
extends RefCounted


static func rows(played_index: int, winners: Dictionary, runners: Dictionary) -> Array:
	var rows: Array = []
	var used := {}
	var sa := LeagueCupPoolRows.tier("SA", played_index)
	var seeded := LeagueCupPoolRows.head(sa, 8)
	for club_id in sa:
		var club := str(club_id)
		rows.append(LeagueCupPoolRows.row("CI", club, "R16" if seeded.has(club) else "R1",
			"SERIE A" if seeded.has(club) else "SERIE A R1"))
		used[club] = true
	var sb: Array = []
	var sb_tier := LeagueCupPoolRows.tier("SB", played_index)
	for club_id in sb_tier:
		if not _is_u23(str(club_id)):
			sb.append(str(club_id))
	var sb_short := _active("SB") and sb.size() < sb_tier.size()
	var low := LeagueCupPoolRows.tail(sb, 4)
	for club_id in sb:
		rows.append(LeagueCupPoolRows.row("CI", club_id, "PR" if low.has(club_id) else "R1",
			"SERIE B"))
		used[club_id] = true
	var sc3 := _sc3_ranked(played_index)
	var index := 0
	for i in range(mini(4, sc3.size())):
		var club := str(sc3[i])
		if not used.has(club):
			rows.append(LeagueCupPoolRows.row("CI", club, "PR", "SERIE C"))
			used[club] = true
		index = i + 1
	while sb_short and rows.size() < 44 and index < sc3.size():
		var club := str(sc3[index])
		index += 1
		if used.has(club):
			continue
		rows.append(LeagueCupPoolRows.row("CI", club, "R1", "SERIE C"))
		used[club] = true
	rows.append_array(LeagueCupPoolRows.pair("SCI", played_index, winners, runners))
	return rows


static func _is_u23(club_id: String) -> bool:
	return ReserveBTeams.is_filial(club_id)


static func _active(competition_id: String) -> bool:
	if PLDatabase.table_exists("save_competition"):
		for row in PLDatabase.rows(
				"SELECT competition_id FROM save_competition WHERE active = 1;"):
			if str(row["competition_id"]) == competition_id:
				return true
		return false
	return int(PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;",
		[competition_id]).get("n", 0)) > 0


static func _sc3_ranked(played_index: int) -> Array:
	if _active("SC3"):
		var rows := SeasonArchive.table(played_index, "SC3")
		if not rows.is_empty():
			return _sc3_from_archive(rows)
	return _sc3_fallback()


static func _sc3_from_archive(rows: Array) -> Array:
	var ids: Array = []
	for raw in rows:
		ids.append(str((raw as Dictionary).get("club_id", "")))
	var info := {}
	for raw in PLDatabase.select_in(
			"SELECT id, competition_id, reserve_of FROM club WHERE", "id", ids):
		var row: Dictionary = raw
		info[str(row["id"])] = row
	var eligible: Array = []
	for raw in rows:
		var row: Dictionary = raw
		var club := str(row.get("club_id", ""))
		var club_info: Dictionary = info.get(club, {})
		if club_info.is_empty():
			continue
		if str(club_info.get("competition_id", "")) != "SC3":
			continue
		if str(club_info.get("reserve_of", "")) != "":
			continue
		eligible.append({
			"club_id": club, "group": str(row.get("group_id", "")),
			"position": int(row.get("position", 0)), "points": int(row.get("points", 0)),
			"gf": int(row.get("gf", 0)), "ga": int(row.get("ga", 0)),
		})
	var out: Array = []
	var picked_groups := {}
	var picked := {}
	for raw in eligible:
		var row: Dictionary = raw
		var group := str(row["group"])
		if picked_groups.has(group):
			continue
		picked_groups[group] = true
		out.append(str(row["club_id"]))
		picked[str(row["club_id"])] = true
	var rest: Array = []
	for raw in eligible:
		var row: Dictionary = raw
		if not picked.has(str(row["club_id"])):
			rest.append(row)
	rest.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["position"]) != int(b["position"]):
			return int(a["position"]) < int(b["position"])
		if int(a["points"]) != int(b["points"]):
			return int(a["points"]) > int(b["points"])
		var gd_a := int(a["gf"]) - int(a["ga"])
		var gd_b := int(b["gf"]) - int(b["ga"])
		if gd_a != gd_b:
			return gd_a > gd_b
		if int(a["gf"]) != int(b["gf"]):
			return int(a["gf"]) > int(b["gf"])
		if str(a["group"]) != str(b["group"]):
			return str(a["group"]) < str(b["group"])
		return str(a["club_id"]) < str(b["club_id"])
	)
	for raw in rest:
		out.append(str((raw as Dictionary)["club_id"]))
	return out


static func _sc3_fallback() -> Array:
	var pool: Array = []
	for row in PLDatabase.rows(
			"SELECT id, name FROM club WHERE competition_id = 'SC3' AND stub = 0 "
			+ "AND reserve_of = '' ORDER BY name;"):
		pool.append({"id": str(row["id"]), "name": str(row["name"])})
	var out: Array = []
	var used := {}
	for wanted in ["Catania", "Potenza", "Ravenna", "Union Brescia"]:
		for raw in pool:
			var row: Dictionary = raw
			if str(row["name"]) == wanted and not used.has(str(row["id"])):
				out.append(str(row["id"]))
				used[str(row["id"])] = true
				break
	for raw in pool:
		var row: Dictionary = raw
		if not used.has(str(row["id"])):
			out.append(str(row["id"]))
			used[str(row["id"])] = true
	return out
