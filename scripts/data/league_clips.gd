class_name LeagueClips
extends RefCounted


var save: LeagueSave = null

func _init(owner: LeagueSave) -> void:
	save = owner


func add(rows: Array) -> void:
	save.ensure_open()
	var binds: Array = []
	for row in rows:
		var fixture_id := str(row.get("fixture_id", ""))
		if fixture_id == "":
			continue
		binds.append(
			[
				fixture_id, int(row.get("goal_index", 0)), int(row.get("match_event_id", 0)),
				int(row.get("minute", 0)), str(row.get("club_id", "")),
				str(row.get("scorer_id", "")), str(row.get("scorer_name", "")),
				str(row.get("assist_id", "")), str(row.get("assist_name", "")),
				str(row.get("commentary", "")), str(row.get("source", "auto")),
				str(row.get("codec", "")), int(row.get("version", 0)),
				str(row.get("home_club_id", "")), str(row.get("away_club_id", "")),
				row.get("bytes", PackedByteArray()),
				1 if bool(row.get("penalty", false)) else 0,
				1 if bool(row.get("own_goal", false)) else 0,
			],
		)
	PLDatabase.update_many(
		"INSERT INTO goal_highlight (fixture_id, goal_index, match_event_id, minute, "
		+ "club_id, scorer_id, scorer_name, assist_id, assist_name, commentary, source, "
		+ "codec, version, home_club_id, away_club_id, bytes, penalty, own_goal) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(fixture_id, goal_index) DO UPDATE SET "
		+ "match_event_id = excluded.match_event_id, minute = excluded.minute, "
		+ "club_id = excluded.club_id, scorer_id = excluded.scorer_id, "
		+ "scorer_name = excluded.scorer_name, assist_id = excluded.assist_id, "
		+ "assist_name = excluded.assist_name, commentary = excluded.commentary, "
		+ "source = excluded.source, codec = excluded.codec, version = excluded.version, "
		+ "home_club_id = excluded.home_club_id, away_club_id = excluded.away_club_id, "
		+ "bytes = excluded.bytes, penalty = excluded.penalty, own_goal = excluded.own_goal;",
		binds,
	)


func list(fixture_id: String) -> Array:
	save.ensure_open()
	return PLDatabase.rows(
		"SELECT fixture_id, goal_index, match_event_id, minute, club_id, scorer_id, "
		+ "scorer_name, assist_id, assist_name, commentary, source, codec, version, penalty, "
		+ "own_goal FROM goal_highlight WHERE fixture_id = ? ORDER BY goal_index;",
		[fixture_id],
	)


func clip_row(fixture_id: String, goal_index: int) -> Dictionary:
	save.ensure_open()
	return PLDatabase.row(
		"SELECT * FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture_id, goal_index],
	)


func store_pack(fixture_id: String, goal_index: int, bytes: PackedByteArray,
		version: int) -> void:
	save.ensure_open()
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = ?, version = ? WHERE fixture_id = ? AND goal_index = ?;",
		[bytes, version, fixture_id, goal_index],
	)


func save_seed() -> int:
	save.ensure_open()
	return int(str(save.meta.get("seed", "0")))


func score_after(fixture_id: String, index: int, home: String) -> Array:
	save.ensure_open()
	var score := [0, 0]
	for row in PLDatabase.rows(
		"SELECT goal_index, club_id FROM goal_highlight WHERE fixture_id = ? ORDER BY goal_index;",
		[fixture_id],
	):
		if str(row.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		if int(row.get("goal_index", -1)) >= index:
			break
	return [int(score[0]), int(score[1])]


func clear(fixture_id: String) -> void:
	save.ensure_open()
	PLDatabase.execute("DELETE FROM goal_highlight WHERE fixture_id = ?;", [fixture_id])
