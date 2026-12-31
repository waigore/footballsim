class_name FriendliesScopeQueries
extends RefCounted


static func friendly_ids() -> Array:
	return Friendlies.competition_ids()


static func friendly_fixtures() -> Array:
	var ids := friendly_ids()
	if ids.is_empty():
		return []
	return PLDatabase.select_in(
		"SELECT * FROM league_fixture WHERE", "competition_id", ids,
		" ORDER BY kickoff, id;")


static func comp_fixtures(cid: String) -> Array:
	return PLDatabase.rows(
		"SELECT * FROM league_fixture WHERE competition_id = ? ORDER BY kickoff, id;", [cid])


static func active_leagues() -> Array:
	var out: Array = []
	var has_rows := false
	for row in PLDatabase.rows(
			"SELECT competition_id, detail FROM save_competition WHERE active = 1 "
			+ "ORDER BY position, competition_id;"):
		has_rows = true
		if str(row.get("detail", "full")) == "fast":
			continue
		out.append(str(row["competition_id"]))
	if not has_rows:
		var meta := PLDatabase.row("SELECT value FROM save_meta WHERE key = 'competitions';")
		for part in str(meta.get("value", "")).split(",", false):
			if part != "":
				out.append(part)
	if not has_rows and out.is_empty():
		for row in PLDatabase.rows("SELECT id, rules FROM competition ORDER BY rowid;"):
			var parsed: Variant = JSON.parse_string(str(row.get("rules", "{}")))
			if parsed is Dictionary \
					and str((parsed as Dictionary).get("kind", "league")) == "league":
				out.append(str(row["id"]))
	return out


static func active_clubs() -> Array:
	var leagues := active_leagues()
	if leagues.is_empty():
		return []
	var out: Array = []
	for row in PLDatabase.select_in(
			"SELECT id FROM club WHERE stub = 0 AND", "competition_id", leagues,
			" ORDER BY id;"):
		out.append(str(row["id"]))
	return out


static func non_stub_clubs() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows(
			"SELECT id, competition_id FROM club WHERE stub = 0 ORDER BY id;"):
		out[str(row["id"])] = str(row["competition_id"])
	return out


static func club_leagues() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id, competition_id FROM club ORDER BY id;"):
		out[str(row["id"])] = str(row["competition_id"])
	return out


static func known_clubs() -> Dictionary:
	var out := {}
	for row in PLDatabase.rows("SELECT id FROM club;"):
		out[str(row["id"])] = true
	return out


static func fixture_club_counts(fixtures: Array) -> Dictionary:
	var counts := {}
	for raw in fixtures:
		var fx: Dictionary = raw
		for key in ["home_club_id", "away_club_id"]:
			var club := str(fx.get(key, ""))
			counts[club] = int(counts.get(club, 0)) + 1
	return counts
