class_name FriendliesQuery
extends RefCounted


static func is_tournament(competition_id: String) -> bool:
	if not Friendlies.is_friendly(competition_id) or competition_id == Friendlies.ONE_OFF_ID:
		return false
	return Friendlies.format(competition_id) != Friendlies.FORMAT_ONEOFF


static func has_fixture(competition_id: String) -> bool:
	if competition_id == "" or PLDatabase.get_db() == null:
		return false
	return not PLDatabase.row(
		"SELECT 1 AS n FROM league_fixture WHERE competition_id = ? LIMIT 1;",
		[competition_id]).is_empty()


static func tournament_ids() -> Array:
	var out: Array = []
	for cid in Friendlies.competition_ids():
		if is_tournament(str(cid)):
			out.append(str(cid))
	return out


static func tournaments_with_fixtures() -> Array:
	var ids := tournament_ids()
	if ids.is_empty() or PLDatabase.get_db() == null:
		return []
	var out: Array = []
	for row in PLDatabase.select_in(
			"SELECT DISTINCT competition_id FROM league_fixture WHERE",
			"competition_id", ids):
		out.append(str(row["competition_id"]))
	return out


static func fixtures_by_tournament() -> Dictionary:
	var ids := tournament_ids()
	var out: Dictionary = {}
	if ids.is_empty() or PLDatabase.get_db() == null:
		return out
	for row in PLDatabase.select_in(
			"SELECT f.*, h.name AS home_name, a.name AS away_name FROM league_fixture f "
			+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id WHERE",
			"f.competition_id", ids, " ORDER BY f.competition_id, f.kickoff, f.kickoff_time, f.id"):
		var cid := str(row.get("competition_id", ""))
		var bucket: Array = out.get(cid, [])
		bucket.append(row)
		out[cid] = bucket
	return out


static func tournament_fixtures(competition_id: String) -> Array:
	if competition_id == "" or PLDatabase.get_db() == null:
		return []
	return PLDatabase.rows(
		"SELECT f.*, h.name AS home_name, a.name AS away_name FROM league_fixture f "
		+ "JOIN club h ON h.id = f.home_club_id JOIN club a ON a.id = f.away_club_id "
		+ "WHERE f.competition_id = ? ORDER BY f.kickoff, f.kickoff_time, f.id;",
		[competition_id])
