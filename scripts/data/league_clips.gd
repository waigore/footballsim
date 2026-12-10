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


func pack(fixture_id: String, goal_index: int) -> Dictionary:
	save.ensure_open()
	var row := PLDatabase.row(
		"SELECT * FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture_id, goal_index],
	)
	if row.is_empty():
		return {}
	var bytes = row.get("bytes", PackedByteArray())
	if bytes is PackedByteArray and not (bytes as PackedByteArray).is_empty():
		var stored := GoalHighlight.unpack(bytes)
		if not stored.is_empty():
			return stored
	if str(row.get("source", "auto")) != "auto":
		return {}
	var drawn := _draw(row)
	if drawn.is_empty():
		return {}
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = ?, version = ? WHERE fixture_id = ? AND goal_index = ?;",
		[drawn, GoalHighlight.VERSION, fixture_id, goal_index],
	)
	return GoalHighlight.unpack(drawn)


func _draw(row: Dictionary) -> PackedByteArray:
	var recipe := _prepare(row)
	if recipe.is_empty():
		return PackedByteArray()
	var request := GoalHighlight.request_of(recipe["fields"])
	var clip := GoalHighlight.build(recipe["fields"], recipe["sides"], int(recipe["seed"]))
	ConstraintOracles.after("clip_draw", {"pack": clip, "request": request})
	return GoalHighlight.pack(clip)


func _prepare(row: Dictionary) -> Dictionary:
	var fixture_id := str(row.get("fixture_id", ""))
	var index := int(row.get("goal_index", 0))
	var home := str(row.get("home_club_id", ""))
	var away := str(row.get("away_club_id", ""))
	if fixture_id == "" or home == "" or away == "":
		return {}
	var club := str(row.get("club_id", home))
	var fields := {
		"fixture_id": fixture_id, "goal_index": index,
		"minute": int(row.get("minute", 0)), "home": home, "away": away, "club_id": club,
		"player_id": str(row.get("scorer_id", "")),
		"player_name": str(row.get("scorer_name", "")),
		"assist_id": str(row.get("assist_id", "")),
		"assist_name": str(row.get("assist_name", "")),
		"club_short": LeagueHighlights.short_name(club),
		"opp_short": LeagueHighlights.short_name(away if club == home else home),
		"score_after": _score_after(fixture_id, index, home, club),
		"source": str(row.get("source", "auto")),
		"commentary": str(row.get("commentary", "")),
		"penalty": int(row.get("penalty", 0)) == 1,
		"own_goal": int(row.get("own_goal", 0)) == 1,
	}
	var sides := {
		"home": LineupSelection.pick(TeamData.get_team(home)),
		"away": LineupSelection.pick(TeamData.get_team(away)),
	}
	var seed := GoalHighlight.seed_for(int(str(save.meta.get("seed", "0"))), fixture_id, index)
	return {"fields": fields, "sides": sides, "seed": seed}


func cached(fixture_id: String, goal_index: int) -> bool:
	save.ensure_open()
	var row := PLDatabase.row(
		"SELECT bytes FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture_id, goal_index],
	)
	if row.is_empty():
		return false
	var bytes = row.get("bytes", PackedByteArray())
	if not (bytes is PackedByteArray) or (bytes as PackedByteArray).is_empty():
		return false
	return not GoalHighlight.unpack(bytes).is_empty()


func begin_build(fixture_id: String, goal_index: int) -> Object:
	save.ensure_open()
	var row := PLDatabase.row(
		"SELECT * FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture_id, goal_index],
	)
	if row.is_empty() or str(row.get("source", "auto")) != "auto":
		return null
	var recipe := _prepare(row)
	if recipe.is_empty():
		return null
	var build := GoalClipBuild.new()
	build.begin(GoalHighlight.request_of(recipe["fields"]), recipe["sides"], int(recipe["seed"]))
	return build


func finish_build(fixture_id: String, goal_index: int, build: Object) -> bool:
	save.ensure_open()
	var row := PLDatabase.row(
		"SELECT * FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture_id, goal_index],
	)
	if row.is_empty() or build == null or str(row.get("source", "auto")) != "auto":
		return false
	var recipe := _prepare(row)
	if recipe.is_empty():
		return false
	var request := GoalHighlight.request_of(recipe["fields"])
	var clip := GoalHighlight.assemble(recipe["fields"], recipe["sides"], int(recipe["seed"]),
		build.result())
	ConstraintOracles.after("clip_draw", {"pack": clip, "request": request})
	var bytes := GoalHighlight.pack(clip)
	if bytes.is_empty():
		return false
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = ?, version = ? WHERE fixture_id = ? AND goal_index = ?;",
		[bytes, GoalHighlight.VERSION, fixture_id, goal_index],
	)
	return true


func _score_after(fixture_id: String, index: int, home: String, club: String) -> Array:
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
