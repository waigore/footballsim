class_name LeagueClipDraw
extends RefCounted


var clips: LeagueClips = null
var save: LeagueSave = null

func _init(store: LeagueClips) -> void:
	clips = store
	save = store.save if store != null else null


func pack(fixture_id: String, goal_index: int) -> Dictionary:
	if clips == null:
		return {}
	var row := clips.row_for(fixture_id, goal_index)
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
	clips.store_pack(fixture_id, goal_index, drawn, GoalHighlight.VERSION)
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
		"score_after": _score_after(fixture_id, index, home),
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
	if clips == null:
		return false
	var row := clips.row_for(fixture_id, goal_index)
	if row.is_empty():
		return false
	var bytes = row.get("bytes", PackedByteArray())
	if not (bytes is PackedByteArray) or (bytes as PackedByteArray).is_empty():
		return false
	return not GoalHighlight.unpack(bytes).is_empty()


func begin_build(fixture_id: String, goal_index: int) -> Object:
	if clips == null:
		return null
	var row := clips.row_for(fixture_id, goal_index)
	if row.is_empty() or str(row.get("source", "auto")) != "auto":
		return null
	var recipe := _prepare(row)
	if recipe.is_empty():
		return null
	var build := GoalClipBuild.new()
	build.begin(GoalHighlight.request_of(recipe["fields"]), recipe["sides"], int(recipe["seed"]))
	return build


func finish_build(fixture_id: String, goal_index: int, build: Object) -> bool:
	if clips == null:
		return false
	var row := clips.row_for(fixture_id, goal_index)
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
	clips.store_pack(fixture_id, goal_index, bytes, GoalHighlight.VERSION)
	return true


func _score_after(fixture_id: String, index: int, home: String) -> Array:
	var score := [0, 0]
	for row in clips.list(fixture_id):
		if str(row.get("club_id", "")) == home:
			score[0] += 1
		else:
			score[1] += 1
		if int(row.get("goal_index", -1)) >= index:
			break
	return [int(score[0]), int(score[1])]
