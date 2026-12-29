class_name PLCompetitions
extends RefCounted


static func active_ids() -> Array:
	return ActiveCompetitions.active_ids()


static func active() -> Array:
	return ActiveCompetitions.active()


static func all() -> Array:
	var rows := PLDatabase.rows(
		"SELECT id, name, short_name, season_label FROM competition ORDER BY name;")
	var counts := {}
	for row in PLDatabase.rows(
			"SELECT competition_id, COUNT(*) AS n FROM club WHERE stub = 0 GROUP BY competition_id;"):
		counts[str(row["competition_id"])] = int(row.get("n", 0))
	var out: Array = []
	for row in rows:
		var id := str(row["id"])
		if PLRepository.shared().competition_kind(id) != "league":
			continue
		out.append({
			"id": id,
			"name": str(row["name"]),
			"short_name": str(row["short_name"]),
			"season_label": str(row["season_label"]),
			"clubs": int(counts.get(id, 0)),
		})
	return out


static func one(competition_id: String) -> Dictionary:
	if competition_id == "":
		return {}
	var row := PLDatabase.row(
		"SELECT id, name, short_name, season_label FROM competition WHERE id = ?;",
		[competition_id],
	)
	if row.is_empty():
		return {}
	row["id"] = str(row["id"])
	row["clubs"] = clubs(row["id"])
	return row

static func exists(competition_id: String) -> bool:
	return not one(competition_id).is_empty()


static func clubs(competition_id: String) -> int:
	var row := PLDatabase.row(
		"SELECT COUNT(*) AS n FROM club WHERE competition_id = ? AND stub = 0;", [competition_id])
	return int(row.get("n", 0))


static func default_id() -> String:
	if exists("PL"):
		return "PL"
	var row := PLDatabase.row("SELECT id FROM competition ORDER BY name LIMIT 1;")
	return str(row.get("id", ""))


static func season_owns(competition_id: String) -> bool:
	if not LeagueLedger.bound():
		return false
	var id := competition_id if competition_id != "" else default_id()
	if id == "":
		return false
	return not PLDatabase.row(
		"SELECT t.club_id FROM league_table t "
		+ "WHERE t.competition_id = ? LIMIT 1;",
		[id],
	).is_empty()
