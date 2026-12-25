extends GdToolsTest


var SAVE_DIR := TestScratch.dir("saves_test_clips_issue89")
var CACHE_DIR := TestScratch.dir("cache_test_clips_issue89")
const SEED := 4242

var season: LeagueSeasonReport = null
var home_xi: Array = []
var away_xi: Array = []

static var _clip_cache := {}

func _clip(goal: Dictionary, sides: Dictionary, seed: int) -> Dictionary:
	var home: Array = sides.get("home", [])
	var away: Array = sides.get("away", [])
	var key := "%s|%d|%d|%d" % [str(goal), seed, home.size(), away.size()]
	if not _clip_cache.has(key):
		_clip_cache[key] = GoalHighlight.build(goal, sides, seed)
	return (_clip_cache[key] as Dictionary).duplicate(true)

func before_all() -> void:
	PLDatabase.cache_dir = CACHE_DIR
	TestScratch.save_dir = SAVE_DIR
	_clean()
	PLDatabase.reset()
	PLDatabase.invalidate_caches()
	season = LeagueSeasonReport.create("Clip Season", "generated", "fixture_days", SEED)
	home_xi = LineupPick.pick(TeamData.get_team("ENG-MUN1"))
	away_xi = LineupPick.pick(TeamData.get_team("ENG-MCI1"))

func after_all() -> void:
	if season != null:
		season.close()
	_clean()
	TestScratch.save_dir = ""
	PLDatabase.cache_dir = PLDatabase.CACHE_DIR
	PLDatabase.reset()
	PLDatabase.invalidate_caches()

func _clean() -> void:
	TestScratch.clear(SAVE_DIR)

func _goal(minute: int = 34, club: String = "ENG-MUN1", index: int = 1) -> Dictionary:
	return {
		"fixture_id": "gw01-MUN-MCI", "goal_index": index, "minute": minute,
		"home": "ENG-MUN1", "away": "ENG-MCI1", "club_id": club,
		"player_id": str(home_xi[9]["id"]), "player_name": str(home_xi[9]["name"]),
		"assist_id": str(home_xi[6]["id"]), "assist_name": str(home_xi[6]["name"]),
		"club_short": "MUN", "opp_short": "MCI", "score_after": [2, 1],
	}

func _sides() -> Dictionary:
	return {"home": home_xi, "away": away_xi}


func test_a_pack_round_trips_through_its_blob() -> void:
	var seed := GoalHighlight.seed_for(SEED, "gw01-MUN-MCI", 1)
	var clip := _clip(_goal(), _sides(), seed)
	var bytes := GoalHighlight.pack(clip)
	assert_gt(bytes.size(), 500, "the pack collapsed to nothing")
	assert_lt(bytes.size(), 120000, "one clip is too big for a season save")
	var back := GoalHighlight.unpack(bytes)
	assert_false(back.is_empty(), "the pack did not decode")
	assert_eq((back["frames"] as Array).size(), (clip["frames"] as Array).size(), "frames were lost")
	assert_eq(str(back["scorer"]), str(home_xi[9]["name"]), "the clip lost its scorer")
	assert_eq(int(back["minute"]), 34, "the clip lost its minute")
	assert_eq(str(back["codec"]), GoalHighlight.CODEC, "the codec marker moved")
	assert_eq(int(back["version"]), GoalHighlight.VERSION, "the version moved")

func test_an_unknown_version_is_refused() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var newer := clip.duplicate(true)
	newer["version"] = GoalHighlight.VERSION + 1
	assert_true(GoalHighlight.unpack(GoalHighlight.pack(newer)).is_empty(),
		"a clip from a newer build was played anyway")
	assert_true(GoalHighlight.unpack(PackedByteArray()).is_empty(), "an empty blob decoded")

func test_a_v1_pack_is_refused() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	clip["version"] = 1
	for frame in clip["frames"]:
		(frame as Dictionary).erase("r")
	assert_true(GoalHighlight.unpack(GoalHighlight.pack(clip)).is_empty(),
		"a retired version 1 pack still decoded")

func test_the_same_save_seed_reproduces_the_same_clip() -> void:
	var a := GoalHighlight.pack(_clip(_goal(), _sides(), 1))
	var b := GoalHighlight.pack(_clip(_goal(), _sides(), 1))
	var c := GoalHighlight.pack(_clip(_goal(), _sides(), 2))
	assert_true(a == b, "the same goal produced two different clips")
	assert_true(a != c, "a new seed reproduced the old clip")


func _v1_pack() -> PackedByteArray:
	return PackedByteArray()

func test_a_penalty_clip_reads_and_plays_as_a_spot_kick() -> void:
	var goal := _goal()
	goal["penalty"] = true
	goal["assist_id"] = ""
	goal["assist_name"] = ""
	var seed := 1
	var open_goal := _goal()
	var pen := _clip(goal, _sides(), seed)
	var open := _clip(open_goal, _sides(), seed)
	pen["commentary"] = GoalHighlight.commentary(goal, seed)
	open["commentary"] = GoalHighlight.commentary(open_goal, seed)
	assert_eq(str(pen["scorer_id"]), str(goal["player_id"]), "the spot kick lost its taker")
	assert_eq(int(pen["minute"]), int(goal["minute"]), "the spot kick lost its minute")
	assert_eq(str(pen["goal"]["scorer_key"]), str(goal["player_id"]),
		"the engine block lost its taker")
	var line := str(pen["commentary"]).to_upper()
	assert_true(line.find("PENALTY") >= 0 or line.find("SPOT") >= 0 or line.find("TWELVE") >= 0,
		"the penalty clip's line did not say what it was: %s" % pen["commentary"])
	assert_ne(str(pen["commentary"]), str(open["commentary"]),
		"a penalty was narrated as open play")
	assert_true(GoalHighlight.pack(pen) != GoalHighlight.pack(open),
		"a penalty played the open-play picture")

func test_the_seed_follows_the_goal_index() -> void:
	var a := GoalHighlight.seed_for(SEED, "gw01-MUN-MCI", 0)
	var b := GoalHighlight.seed_for(SEED, "gw01-MUN-MCI", 1)
	var c := GoalHighlight.seed_for(SEED, "gw02-MUN-LIV", 0)
	assert_ne(a, b, "two goals of one fixture share a seed")
	assert_ne(a, c, "two fixtures share a seed")


func test_the_clip_ends_with_the_reported_goal() -> void:
	var clip := _clip(_goal(63), _sides(), 1)
	var frames: Array = clip["frames"]
	var first: Dictionary = frames[0]
	var last: Dictionary = frames[frames.size() - 1]
	var gf := int((clip["goal"] as Dictionary).get("goal_frame", -1))
	assert_eq(int(first["g"]), 0, "the clip opened with the goal already scored")
	assert_eq(int(last["g"]), 1, "the clip never shows the goal")
	assert_eq(int(last["s"][0]), 2, "the clip's final score is wrong")
	assert_gt(gf, 0, "the pack names no goal frame")
	assert_eq(int(ceil(float(frames[gf]["c"]) / 60.0)), 63,
		"the goal frame reads the wrong minute")
	var scored := 0
	for frame in frames:
		if int(frame["g"]) == 1:
			scored += 1
	assert_gt(scored, 0, "no frame shows the ball in the net")
	assert_lt(scored, frames.size(), "the whole clip was a goal")
	assert_eq(int(clip["goal"]["minute"]), 63, "the engine block lost the crossing minute")

func test_the_ball_travels_into_the_net() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var frames: Array = clip["frames"]
	var start := GoalHighlight.ball_at(frames[0])
	var end := GoalHighlight.ball_at(frames[frames.size() - 1])
	assert_gt(start.x, 30.0, "the clip does not open with the build-up")
	assert_gt(end.x, 100.0, "the ball never reached the goal the home side attacks")
	assert_lt(end.y, 41.0, "the finish is off the target")
	assert_lt(end.y, 68.0 - 3.0, "the finish went wide")


func test_goal_clip_frames_keep_the_ball_inside_the_net() -> void:
	var away_goal := _goal(51, "ENG-MCI1")
	away_goal["player_id"] = str(away_xi[9]["id"])
	away_goal["player_name"] = str(away_xi[9]["name"])
	for raw in [_goal(), away_goal]:
		var goal: Dictionary = raw
		var clip := _clip(goal, _sides(), 1)
		var home_side: bool = str(goal["club_id"]) == str(goal["home"])
		var out_dir: float = 1.0 if home_side else -1.0
		var line: float = MatchPitchSheet.L if home_side else 0.0
		var centre: float = MatchPitchSheet.W * 0.5
		var max_depth: float = MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET
		var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET
		var seen := 0
		for raw_frame in clip["frames"]:
			var frame: Dictionary = raw_frame
			if int(frame.get("g", 0)) != 1:
				continue
			seen += 1
			var b: Vector3 = GoalHighlight.ball_at(frame)
			var depth: float = (b.x - line) * out_dir
			assert_between(depth, -0.02, max_depth + 0.02,
				"a goal clip frame left the net depth at %.2f" % depth)
			assert_between(b.y, centre - half_width - 0.02, centre + half_width + 0.02,
				"a goal clip frame left the net width at %.2f" % b.y)
			assert_almost_eq(b.z, 0.0, 0.02, "the goal clip ball left the turf")
		assert_gt(seen, 0, "the goal clip held no scored frame")

func test_an_away_goal_is_mirrored() -> void:
	var goal := _goal(51, "ENG-MCI1")
	goal["player_id"] = str(away_xi[9]["id"])
	goal["player_name"] = str(away_xi[9]["name"])
	var clip := _clip(goal, _sides(), 1)
	var frames: Array = clip["frames"]
	var end := GoalHighlight.ball_at(frames[frames.size() - 1])
	assert_lt(end.x, 5.0, "an away goal was played toward the home net")

func test_the_engine_moves_the_bodies_and_keeps_the_referee() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var frames: Array = clip["frames"]
	var moved := 0.0
	for i in range(1, frames.size()):
		for p in range(22):
			moved = maxf(moved, GoalHighlight.player_at(frames[i], p).distance_to(
				GoalHighlight.player_at(frames[i - 1], p)))
	assert_gt(moved, 0.2, "the engine never moved a body")
	for frame in frames:
		assert_eq(GoalHighlight.referee_at(frame).size(), 4,
			"a v2 frame is missing the official")
	var peak := 0.0
	for frame in frames:
		peak = maxf(peak, GoalHighlight.ball_at(frame).z)
	assert_gt(peak, 0.2, "the shot never left the turf")
	assert_lt(peak, 4.0, "the shot ballooned over the stand")

func test_the_referee_facing_survives_the_round_trip() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var back := GoalHighlight.unpack(GoalHighlight.pack(clip))
	var a: Array = GoalHighlight.referee_at(clip["frames"][10])
	var b: Array = GoalHighlight.referee_at(back["frames"][10])
	assert_eq(a.size(), 4, "the frame has no official")
	assert_almost_eq(float(a[2]), float(b[2]), 0.001, "the facing x was lost")
	assert_almost_eq(float(a[3]), float(b[3]), 0.001, "the facing y was lost")

func _breach_ids(found: Array) -> Array:
	var ids: Array = []
	for item in found:
		ids.append(str((item as Dictionary).get("id", "")))
	return ids

func test_the_clip_oracle_names_the_engine_block_and_referee() -> void:
	var goal := _goal()
	var clip := _clip(goal, _sides(), 1)
	var request := GoalHighlight.request_of(goal)
	assert_eq(MatchReportClips.pack_checks(clip, request).size(), 0,
		"a lawful clip tripped the clip oracle")
	var bad := clip.duplicate(true)
	bad["goal"]["scorer_key"] = "someone-else"
	(bad["frames"][5] as Dictionary).erase("r")
	var ids := _breach_ids(MatchReportClips.pack_checks(bad, request))
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_BLOCK),
		"the oracle missed a foreign engine scorer")
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_OFFICIAL),
		"the oracle missed a frame without the official")
	var bare := clip.duplicate(true)
	for frame in bare["frames"]:
		(frame as Dictionary).erase("r")
	assert_true(_breach_ids(MatchReportClips.pack_checks(bare, request)).has(
		MatchReportConstraints.ID_CLIP_OFFICIAL),
		"a frame without the official passed the oracle")

func test_the_clip_oracle_reads_the_score_and_the_minute() -> void:
	var goal := _goal(94)
	var clip := _clip(goal, _sides(), 1)
	var request := GoalHighlight.request_of(goal)
	assert_eq(MatchReportClips.pack_checks(clip, request).size(), 0,
		"a 90+x clip tripped the oracle")
	var late := clip.duplicate(true)
	var last: Dictionary = late["frames"][(late["frames"] as Array).size() - 1]
	last["s"] = [9, 9]
	assert_true(_breach_ids(MatchReportClips.pack_checks(late, request)).has(
		MatchReportConstraints.ID_CLIP_SCORE_LINE), "the oracle missed a wrong final score")
	var off := request.duplicate(true)
	off["minute"] = 30
	assert_true(_breach_ids(MatchReportClips.pack_checks(clip, off)).has(
		MatchReportConstraints.ID_CLIP_MINUTE), "the oracle missed a wrong crossing minute")

func test_after_draw_is_gated_and_records_a_breach() -> void:
	var goal := _goal()
	var clip := _clip(goal, _sides(), 1)
	var request := GoalHighlight.request_of(goal)
	MatchReportConstraints.assert_on_breach = false
	MatchReportConstraints.clear()
	MatchReportConstraints.audit_enabled = false
	assert_true(bool(MatchReportConstraints.after_draw(clip, request).get("skipped", false)),
		"the draw hook ran while idle")
	MatchReportConstraints.audit_enabled = true
	assert_true(bool(MatchReportConstraints.after_draw(clip, request).get("ok", false)),
		"a lawful pack failed the draw hook")
	var bad := clip.duplicate(true)
	bad["goal"]["scorer_key"] = "someone-else"
	assert_false(bool(MatchReportConstraints.after_draw(bad, request).get("ok", true)),
		"a foreign scorer passed the draw hook")
	assert_true(MatchReportConstraints.breaches().size() > 0,
		"the draw hook recorded no breach")
	MatchReportConstraints.audit_enabled = false
	MatchReportConstraints.clear()
	MatchReportConstraints.assert_on_breach = true

func test_the_cast_stage_carries_the_build_beats() -> void:
	var seed := GoalHighlight.seed_for(SEED, "gw01-MUN-MCI", 1)
	var build := GoalClipBuild.new()
	build.begin(GoalHighlight.request_of(_goal()), _sides(), seed)
	var stage: GoalClipStage = build.cast
	assert_not_null(stage, "the build never staged its cast")
	assert_eq(stage.engine, build.engine, "the stage played on another engine")
	assert_eq(stage.team, build.team, "the stage played for the other side")
	assert_eq(stage.penalty, build.penalty, "the stage misread the penalty flag")
	assert_not_null(stage.scorer, "the stage lost the reported scorer")
	assert_eq(str(stage.scorer.key), str(_goal()["player_id"]),
		"the stage staged the wrong scorer")
	assert_not_null(stage.assister, "the stage lost the reported assister")


func test_the_director_is_gone() -> void:
	for gone in ["goal_vignette", "goal_clip_director", "goal_clip_drive", "goal_clip_cast"]:
		assert_false(FileAccess.file_exists("res://scripts/sim/goal/%s.gd" % gone),
			"a banned module still exists: %s" % gone)
	assert_true(FileAccess.file_exists("res://scripts/sim/goal/goal_clip_build.gd"),
		"the re-enactment harness is missing")
	var dir := DirAccess.open("res://scripts/sim/goal")
	assert_not_null(dir, "the goal package did not open")
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		assert_false(name.begins_with("goal_clip_director"), "a director file is still in the tree")
		assert_false(name.begins_with("goal_clip_drive"), "a drive file is still in the tree")
		assert_false(name.begins_with("goal_clip_cast"), "a cast file is still in the tree")
		name = dir.get_next()
	dir.list_dir_end()
	var clip := _clip(_goal(), _sides(), 1)
	assert_false((clip.get("goal", {}) as Dictionary).is_empty(),
		"the auto pack carries no engine block, so it did not come from the harness")
	assert_false((clip.get("intent", {}) as Dictionary).is_empty(),
		"the auto pack carries no intent block")


func test_the_ai_plays_the_passage_with_the_intent() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var intent: Dictionary = clip.get("intent", {})
	var states: Array = intent.get("states", [])
	assert_true(states.has("deliver"), "the intent never reached the delivery (%s)" % str(states))
	assert_true(bool(intent.get("delivered", false)),
		"the tagged assister never found the striker")
	assert_gt(float(intent.get("deadline", 0.0)), 0.0, "the intent carried no deadline")


func test_the_whole_cast_moves_before_the_goal() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var request := GoalHighlight.request_of(goal)
	var ids := _breach_ids(MatchReportClips.pack_checks(clip, request))
	assert_false(ids.has(MatchReportConstraints.ID_CLIP_MOTION),
		"the cast stood still: %s" % str(ids))
	assert_false(ids.has(MatchReportConstraints.ID_CLIP_INEVITABLE),
		"the pack did not reach its goal on the report's actors: %s" % str(ids))


func test_the_cast_opens_in_an_attacking_shape() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var frames: Array = clip["frames"]
	var first: Dictionary = frames[0]
	var attack_past_half := 0
	var defence_near_goal := 0
	var kickoff_deep := 0
	for i in range(22):
		var at := GoalHighlight.player_at(first, i)
		if at.x < 45.0:
			kickoff_deep += 1
		if at.x >= 52.5:
			attack_past_half += 1
		if at.x >= 75.0:
			defence_near_goal += 1
	assert_lt(kickoff_deep, 4,
		"the cast still opens from a kickoff shape (%d bodies in the wrong half)" % kickoff_deep)
	assert_gte(attack_past_half, 14,
		"the attacking block did not open past halfway (%d)" % attack_past_half)
	assert_gte(defence_near_goal, 6,
		"the defence did not open near its goal (%d)" % defence_near_goal)


func test_the_clip_stops_before_the_kickoff_reset() -> void:
	for seed in [1, 2, 3, 42]:
		var clip := _clip(_goal(), _sides(), seed)
		var frames: Array = clip["frames"]
		var gf := int((clip["goal"] as Dictionary).get("goal_frame", -1))
		assert_gt(gf, 0, "seed %d never scored" % seed)
		assert_lt(gf, frames.size() - 1, "seed %d ends on the goal frame" % seed)
		var center := Vector2(52.5, 34.0)
		for f in range(gf, frames.size()):
			var ball := GoalHighlight.ball_at(frames[f])
			assert_gt(Vector2(ball.x, ball.y).distance_to(center), 12.0,
				"seed %d frame %d reset to kickoff at (%.1f,%.1f)" % [seed, f, ball.x, ball.y])
		var tail := float(frames[frames.size() - 1]["t"]) - float(frames[gf]["t"])
		assert_lt(tail, 2.2, "seed %d kept %.2fs after the goal" % [seed, tail])


func test_the_defence_does_not_chase_after_the_goal() -> void:
	var clip := _clip(_goal(), _sides(), 2)
	var frames: Array = clip["frames"]
	var gf := int((clip["goal"] as Dictionary).get("goal_frame", -1))
	assert_gt(gf, 0, "the pack never scored")
	var chase := 0.0
	for i in range(11, 22):
		var at_goal := GoalHighlight.player_at(frames[gf], i)
		for f in range(gf + 1, frames.size()):
			chase = maxf(chase, GoalHighlight.player_at(frames[f], i).distance_to(at_goal))
	assert_lt(chase, 2.5, "the defence still chased the ball after the goal (%.1fm)" % chase)


func test_the_scoring_side_eases_together_after_the_goal() -> void:
	var clip := _clip(_goal(), _sides(), 2)
	var frames: Array = clip["frames"]
	var gf := int((clip["goal"] as Dictionary).get("goal_frame", -1))
	assert_gt(gf, 0, "the pack never scored")
	var gathered := 0.0
	for i in range(0, 11):
		var at_goal := GoalHighlight.player_at(frames[gf], i)
		var at_end := GoalHighlight.player_at(frames[frames.size() - 1], i)
		gathered = maxf(gathered, at_goal.distance_to(at_end))
	assert_gt(gathered, 1.0,
		"the scoring side stayed planted after the goal (%.2fm)" % gathered)


func test_a_still_pack_trips_the_motion_oracle() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var frozen := clip.duplicate(true)
	var frames: Array = frozen["frames"]
	for i in range(1, frames.size()):
		(frames[i] as Dictionary)["p"] = (frames[0]["p"] as Array).duplicate()
	var ids := _breach_ids(MatchReportClips.pack_checks(frozen, GoalHighlight.request_of(goal)))
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_MOTION),
		"a frozen cast passed the motion oracle (got %s)" % str(ids))


func test_a_two_centimetre_drift_does_not_count_as_last_second_motion() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var frames: Array = clip["frames"]
	var goal_frame := int((clip["goal"] as Dictionary).get("goal_frame", -1))
	var window := int(round(1.0 / MatchReportClips.SAMPLE_DT))
	assert_gt(goal_frame, window, "the clip is too short to test the last second")
	var start := maxi(1, goal_frame - window + 1)
	var base: Array = (frames[start - 1]["p"] as Array).duplicate()
	for f in range(start, goal_frame + 1):
		var drift: Array = base.duplicate()
		for i in range(drift.size()):
			drift[i] = float(drift[i]) + 0.03 * float(f - start + 1)
		(frames[f] as Dictionary)["p"] = drift
	var ids := _breach_ids(MatchReportClips.pack_checks(clip, GoalHighlight.request_of(goal)))
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_MOTION),
		"a pack drifting under 8 cm in the last second passed the motion oracle (got %s)" % str(ids))

func test_a_pack_without_its_goal_trips_the_inevitability_oracle() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var lost := clip.duplicate(true)
	for frame in lost["frames"]:
		(frame as Dictionary)["g"] = 0
	(lost["goal"] as Dictionary)["goal_frame"] = -1
	var ids := _breach_ids(MatchReportClips.pack_checks(lost, GoalHighlight.request_of(goal)))
	assert_true(ids.has(MatchReportConstraints.ID_CLIP_INEVITABLE),
		"a pack that never scored passed the inevitability oracle (got %s)" % str(ids))

func test_seeded_pack_checks_hold_across_the_edges() -> void:
	var cases: Array = [
		{"minute": 34, "away": false, "penalty": false, "ten": false},
		{"minute": 51, "away": true, "penalty": false, "ten": false},
		{"minute": 47, "away": false, "penalty": false, "ten": false},
		{"minute": 94, "away": false, "penalty": false, "ten": false},
		{"minute": 34, "away": false, "penalty": true, "ten": false},
		{"minute": 34, "away": false, "penalty": false, "ten": true},
	]
	for raw in cases:
		var spec: Dictionary = raw
		for seed in [1]:
			var away: bool = bool(spec["away"])
			var xi: Array = away_xi if away else home_xi
			var goal := _goal(int(spec["minute"]), "ENG-MCI1" if away else "ENG-MUN1")
			goal["player_id"] = str(xi[9]["id"])
			goal["player_name"] = str(xi[9]["name"])
			goal["assist_id"] = str(xi[6]["id"])
			goal["assist_name"] = str(xi[6]["name"])
			goal["score_after"] = [1, 2] if away else [2, 1]
			if bool(spec["penalty"]):
				goal["assist_id"] = ""
				goal["assist_name"] = ""
				goal["penalty"] = true
			var sides := _sides()
			if bool(spec["ten"]):
				sides["home"] = (home_xi as Array).slice(0, 10)
			var clip := _clip(goal, sides, seed)
			var found := MatchReportClips.pack_checks(clip, GoalHighlight.request_of(goal))
			assert_eq(found.size(), 0, "seed %d edge %s tripped %s" % [
				seed, str(spec), str(_breach_ids(found))])

func test_the_same_pack_bytes_rebuild_from_the_same_seed() -> void:
	var goal := _goal()
	var a := GoalHighlight.pack(_clip(goal, _sides(), 1))
	var b := GoalHighlight.pack(_clip(goal, _sides(), 1))
	var c := GoalHighlight.pack(_clip(goal, _sides(), 2))
	assert_true(a == b, "the same seed did not rebuild a byte-identical pack")
	assert_true(a != c, "a changed seed rebuilt the same pack")

func test_the_seed_shapes_the_chance() -> void:
	var a: Array = _clip(_goal(), _sides(), 1)["frames"]
	var b: Array = _clip(_goal(), _sides(), 2)["frames"]
	var apart := 0.0
	for i in range(mini(a.size(), b.size())):
		for p in range(22):
			apart = maxf(apart, GoalHighlight.player_at(a[i], p).distance_to(
				GoalHighlight.player_at(b[i], p)))
	assert_gt(apart, 1.0, "two seeds put the same bodies in the same place")

func test_every_seeded_chance_finishes_inside_the_frame() -> void:
	for seed in [1, 2]:
		var clip := _clip(_goal(34), _sides(), seed)
		var frames: Array = clip["frames"]
		var first := -1
		for i in range(frames.size()):
			if int(frames[i]["g"]) == 1:
				first = i
				break
		assert_gt(first, 0, "seed %d never scored" % seed)
		var ball := GoalHighlight.ball_at(frames[first])
		assert_gt(ball.x, 100.0, "seed %d missed the goal" % seed)
		assert_lt(absf(ball.y - 34.0), 3.66, "seed %d put the shot wide" % seed)
		assert_lt(ball.z, 2.44, "seed %d put the shot over the bar" % seed)
		assert_eq(int(frames[first]["s"][0]), 2, "seed %d lost its scoreline" % seed)
		assert_eq(int(frames[first]["s"][1]), 1, "seed %d lost its scoreline" % seed)

func test_the_reported_men_play_their_parts() -> void:
	var goal := _goal(34)
	var clip := _clip(goal, _sides(), 1)
	var frames: Array = clip["frames"]
	var keys: Array = clip["keys"]
	var assist := keys.find(str(home_xi[6]["id"]))
	var scorer := keys.find(str(home_xi[9]["id"]))
	assert_gte(assist, 0, "the assist is not in the clip")
	assert_gte(scorer, 0, "the scorer is not in the clip")
	var carried := GoalHighlight.player_at(frames[0], assist)
	var at0 := GoalHighlight.ball_at(frames[0])
	assert_lt(carried.distance_to(Vector2(at0.x, at0.y)), 1.2,
		"the recorded assist never had the ball")
	assert_eq(str(clip["goal"]["scorer_key"]), str(goal["player_id"]),
		"the engine block names another scorer")
	assert_eq(str(clip["goal"]["assist_key"]), str(goal["assist_id"]),
		"the tagged assist did not survive the shot")

func test_every_frame_carries_all_twenty_two_players() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	assert_eq((clip["keys"] as Array).size(), 22, "the clip lost a player")
	for frame in clip["frames"]:
		assert_eq((frame["p"] as Array).size(), 44, "a frame is missing a body")
	var frame: Dictionary = clip["frames"][30]
	var keeper := GoalHighlight.player_at(frame, 0)
	assert_gt(keeper.length(), 0.0, "the first player has no position")

func test_the_viewer_interpolates_between_frames() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var frames: Array = clip["frames"]
	var a: Dictionary = frames[10]
	var b: Dictionary = frames[11]
	var half := GoalHighlight.blend(a, b, 0.5)
	var pa := GoalHighlight.ball_at(a)
	var pb := GoalHighlight.ball_at(b)
	var ph := GoalHighlight.ball_at(half)
	assert_true(ph.z >= minf(pa.z, pb.z) - 0.01 and ph.z <= maxf(pa.z, pb.z) + 0.01,
		"the interpolated ball left the frame window")
	assert_eq((half["p"] as Array).size(), 44, "interpolation dropped a body")
	assert_eq((half["r"] as Array).size(), 4, "interpolation dropped the official")
	var start := GoalHighlight.blend(a, b, 0.0)
	assert_true(is_equal_approx(GoalHighlight.ball_at(start).x, pa.x), "alpha 0 is not frame a")
	var done := GoalHighlight.blend(a, b, 1.0)
	assert_true(is_equal_approx(GoalHighlight.ball_at(done).x, pb.x), "alpha 1 is not frame b")

func test_an_away_goal_line_keeps_the_fixture_order() -> void:
	var goal := _goal(51, "ENG-MCI1")
	goal["score_after"] = [1, 2]
	goal["club_short"] = "MCI"
	goal["opp_short"] = "MUN"
	var line := GoalHighlight.commentary(goal, 12)
	assert_true(line.contains("MUN 1-2 MCI"), "an away goal read the scoreline from the scoring side")
	assert_true(line.contains("MCI lead"), "the away side's lead was not named")

func test_the_line_names_the_report_scorer_and_score() -> void:
	var goal := _goal(34)
	var line := GoalHighlight.commentary(goal, 77)
	assert_true(line.contains(str(home_xi[9]["name"])), "the line does not name the scorer")
	assert_true(line.contains("MUN"), "the line does not name the scoring club")
	assert_true(line.contains("2-1") or line.contains("2–1"), "the line does not carry the score")
	assert_eq(line, GoalHighlight.commentary(goal, 77), "the line is not deterministic")


func test_a_watch_goal_keeps_the_captured_clip() -> void:
	var fx := str((season.record.fixtures.all(2)[0] as Dictionary)["id"])
	var row := season.record.fixtures.one(fx)
	var home := str(row["home_club_id"])
	var away := str(row["away_club_id"])
	var home_id := str(LineupPick.pick(TeamData.get_team(home))[9]["id"])
	var away_id := str(LineupPick.pick(TeamData.get_team(away))[9]["id"])
	season.record.report.add_events([
		{"fixture_id": fx, "minute": 10, "kind": "goal", "player_id": home_id, "club_id": home, "detail": "A"},
		{"fixture_id": fx, "minute": 55, "kind": "goal", "player_id": away_id, "club_id": away, "detail": "B"},
	])
	var snaps: Array = []
	var engine = MatchEngine.new(909, home, away)
	for i in range(24):
		engine.tick()
		if i % 4 == 0:
			snaps.append(engine.to_dict())
	var captured := GoalHighlight.from_snapshots(snaps, {
		"seed": 909, "fixture_id": fx, "home": home, "away": away, "minute": 10,
		"club_id": home, "scorer_id": home_id, "scorer_name": "Live Scorer",
		"assist_id": "", "assist_name": "", "commentary": "", "score_after": [1, 0],
		"sides": {"home": LineupPick.pick(TeamData.get_team(home)),
			"away": LineupPick.pick(TeamData.get_team(away))},
	})
	assert_eq(str(captured.get("commentary", "")), "", "the capture invented a line")
	LeagueHighlights.store_watch(season.record, SEED, fx, [captured], home, away)
	var rows := season.record.clips.list(fx)
	assert_eq(rows.size(), 2, "a watched goal has no stored clip")
	assert_eq(str(rows[0]["source"]), "watch", "the captured goal is not marked live")
	assert_true(int(rows[0]["match_event_id"]) > 0, "the clip is not linked to its goal row")
	assert_true(str(rows[0]["commentary"]) != "", "the capture was stored without a line")
	assert_eq(str(rows[1]["source"]), "auto", "a goal with no capture was not filled in")
	var live := LeagueHighlights.pack(season.record.clips, fx, 0)
	assert_eq((live["frames"] as Array).size(), (captured["frames"] as Array).size(),
		"the captured clip lost frames on the way in")
	assert_eq(int(live["score"][0]), 1, "the captured clip lost its scoreline")
	season.record.clips.clear(fx)
	assert_true(season.record.clips.list(fx).is_empty(), "clearing a fixture left clip rows")

func test_ball_opacity_round_trips_and_old_frames_stay_visible() -> void:
	var engine := MatchEngine.new(321, "ENG-MUN1", "ENG-MCI1")
	var snap: Dictionary = engine.to_dict()
	snap["clock"] = 10.0
	var ball: Dictionary = (snap["ball"] as Dictionary).duplicate(true)
	ball["alpha"] = 0.5
	ball["place_pos"] = Vector2(12.0, 34.0)
	ball["place_z"] = 0.25
	snap["ball"] = ball
	var clip := GoalHighlight.from_snapshots([snap, snap], {"seed": 321})
	assert_false(clip.is_empty(), "the snapshot did not build a clip")
	var frame: Dictionary = clip["frames"][0]
	var stored: Array = frame["b"]
	assert_eq(stored.size(), 4, "the frame did not store the ball opacity")
	assert_almost_eq(GoalHighlight.ball_alpha(frame), 0.5, 0.001,
		"the frame lost the ball opacity")
	var at := GoalHighlight.ball_at(frame)
	assert_almost_eq(at.x, 12.0, 0.01, "the frame did not carry the placement position")
	assert_almost_eq(at.z, 0.25, 0.01, "the frame did not carry the placement height")
	var back := GoalHighlight.unpack(GoalHighlight.pack(clip))
	var back_frame: Dictionary = back["frames"][0]
	assert_almost_eq(GoalHighlight.ball_alpha(back_frame), 0.5, 0.001,
		"the pack lost the ball opacity")
	assert_almost_eq(GoalHighlight.ball_alpha({"b": [1.0, 2.0, 3.0]}), 1.0, 0.001,
		"a three-element frame was not treated as visible")
	ball.erase("alpha")
	ball.erase("place_pos")
	ball.erase("place_z")
	snap["ball"] = ball
	var old := GoalHighlight.from_snapshots([snap, snap], {"seed": 321})
	var old_frame: Dictionary = old["frames"][0]
	assert_almost_eq(GoalHighlight.ball_alpha(old_frame), 1.0, 0.001,
		"an old snapshot without opacity was hidden")
	var old_at := GoalHighlight.ball_at(old_frame)
	assert_almost_eq(old_at.x, float((ball["pos"] as Vector2).x), 0.01,
		"an old snapshot did not fall back to the ball position")


func test_replay_blend_never_streaks_from_a_hidden_frame() -> void:
	var visible := {"b": [10.0, 10.0, 1.2, 1.0], "p": []}
	var hidden := {"b": [100.0, 40.0, 0.0, 0.0], "p": []}
	var fading_out := GoalHighlight.blend(visible, hidden, 0.5)
	assert_true(GoalHighlight.ball_at(fading_out).is_equal_approx(Vector3(10.0, 10.0, 1.2)),
		"the ball flew from the visible endpoint toward the hidden one")
	assert_almost_eq(GoalHighlight.ball_alpha(fading_out), 0.5, 0.001,
		"the fade-out opacity was wrong")
	var fading_in := GoalHighlight.blend(hidden, visible, 0.25)
	assert_true(GoalHighlight.ball_at(fading_in).is_equal_approx(Vector3(10.0, 10.0, 1.2)),
		"the ball flew from the hidden endpoint toward the visible one")
	assert_almost_eq(GoalHighlight.ball_alpha(fading_in), 0.25, 0.001,
		"the fade-in opacity was wrong")
	var dark := GoalHighlight.blend(hidden, hidden, 0.5)
	assert_almost_eq(GoalHighlight.ball_alpha(dark), 0.0, 0.001,
		"two hidden frames produced a visible ball")
	var normal := GoalHighlight.blend(visible, {"b": [20.0, 10.0, 0.0, 1.0], "p": []}, 0.5)
	assert_true(GoalHighlight.ball_at(normal).is_equal_approx(Vector3(15.0, 10.0, 0.6)),
		"two visible frames stopped blending")
	assert_almost_eq(GoalHighlight.ball_alpha(normal), 1.0, 0.001,
		"two visible frames lost their opacity")


func test_the_replay_applies_opacity_and_holds_across_a_hidden_frame() -> void:
	var clip := {
		"seed": 1, "home": "ENG-MUN1", "away": "ENG-MCI1", "keys": [], "sides": {},
		"frames": [
			{"t": 0.0, "c": 1.0, "s": [0, 0], "g": 0, "b": [10.0, 10.0, 0.0, 1.0],
				"p": [], "r": [52.5, 34.0, 1.0, 0.0]},
			{"t": 1.0, "c": 2.0, "s": [0, 0], "g": 0, "b": [100.0, 40.0, 0.0, 0.0],
				"p": [], "r": [52.5, 34.0, 1.0, 0.0]},
		],
	}
	var host := FakeHost.new()
	host.engine = MatchEngine.new(1, "ENG-MUN1", "ENG-MCI1")
	var replay := GoalReplay.open_live(host, clip)
	assert_not_null(replay, "the opacity clip did not open")
	replay.t = 0.5
	replay.apply(false)
	assert_almost_eq(host.engine.ball.alpha, 0.5, 0.001,
		"the replay did not apply the blended opacity")
	assert_lt(host.engine.ball.pos.distance_to(Vector2(10.0, 10.0)), 0.01,
		"the replay streaked the ball toward the hidden frame")
	replay.t = 1.0
	replay.apply(false)
	assert_almost_eq(host.engine.ball.alpha, 0.0, 0.001,
		"the replay did not apply a hidden frame")
	replay.finish(false)


class FakeActors:
	var ball_trail: Array = []


class FakeHost:
	var engine = null
	var mode := "full"
	var actors = FakeActors.new()
	var batch_abort := false
	var in_highlight := false
	var highlighted := false
	var fast_mode := true
	var highlight_until := 0.0
	var replay_banner := 0.0
	var accumulator := 0.0
	var replay = null
	var paused := false
	var speed := 1.0
	var home_id := "ENG-MUN1"
	var away_id := "ENG-MCI1"
	var seeded := 1000
	var result_recorded := false
	var result_hold := false

	func new_match(seed: int, sides: Dictionary = {}) -> void:
		engine = MatchEngine.new(seed, home_id, away_id, Callable(), {}, sides)

	func open_live_replay(pack: Dictionary) -> bool:
		replay = GoalReplay.open_live(self, pack)
		if replay == null:
			return false
		in_highlight = true
		fast_mode = false
		highlight_until = -1.0
		return true


func test_open_binds_every_key_from_the_pack_and_clamps_the_referee() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	clip["frames"][0]["r"] = [-5.0, 100.0, 1.0, 0.0]
	var host := FakeHost.new()
	var replay = GoalReplay.open(host, clip)
	assert_not_null(replay, "the pack did not open")
	for key in clip["keys"]:
		assert_true(replay.bound.has(str(key)), "a key did not bind from the pack's XI")
	var clamp := MatchEngine.OFFICIAL_MARGIN
	assert_almost_eq(host.engine.referee.pos.x, clamp, 0.01, "the official was not clamped in")
	assert_almost_eq(host.engine.referee.pos.y, 68.0 - clamp, 0.01, "the official was not clamped in")

func _fill_ring(engine, director: HighlightDirector) -> void:
	director.restart()
	while director.history.size() < HighlightDirector.MIN_CAPTURE_FRAMES:
		engine.tick()
		director.snapshot()
		if director.history.size() < HighlightDirector.MIN_CAPTURE_FRAMES:
			engine.clock += HighlightDirector.SNAPSHOT_EVERY


func _open_pending_clip(engine, director: HighlightDirector) -> bool:
	if not director.waiting():
		return director.host.replay != null
	for i in range(3):
		engine.tick()
		director.snapshot()
		engine.clock += HighlightDirector.SNAPSHOT_EVERY * 0.5
	director.open_pending(true)
	return director.host.replay != null


func _ring_host(seed: int) -> Array:
	var engine = MatchEngine.new(seed, "ENG-MUN1", "ENG-MCI1")
	var host := FakeHost.new()
	host.engine = engine
	var director := HighlightDirector.new(host)
	_fill_ring(engine, director)
	return [host, director, engine]

func test_a_live_goal_is_cut_from_the_ring() -> void:
	var ring := _ring_host(202)
	var director: HighlightDirector = ring[1]
	var engine = ring[2]
	assert_gte(director.history.size(), 4, "the ring never filled")
	var fx := str((season.plan()[0] as Dictionary)["id"])
	season.start_watch(fx)
	var before := season.captured.size()
	director.capture({"clock": engine.clock, "minute": 3, "player_id": -1, "team": 0, "text": "GOAL!"})
	assert_eq(season.captured.size(), before + 1, "the ring did not hand a clip to the season")
	var pack: Dictionary = season.captured[season.captured.size() - 1]
	assert_eq(str(pack["fixture_id"]), fx, "the capture went to another fixture")
	assert_eq(str(pack["source"]), "watch", "the capture is not marked live")
	assert_gte((pack["frames"] as Array).size(), 4, "the capture is too short to play")
	assert_false(GoalHighlight.unpack(GoalHighlight.pack(pack)).is_empty(), "the capture will not decode")
	assert_eq(GoalHighlight.referee_at(pack["frames"][0]).size(), 4,
		"a watched capture lost the official")

func test_a_replayed_goal_is_not_captured_twice() -> void:
	var ring := _ring_host(505)
	var host: FakeHost = ring[0]
	var director: HighlightDirector = ring[1]
	var engine = ring[2]
	host.mode = "highlights"
	var fx := str((season.plan()[0] as Dictionary)["id"])
	season.start_watch(fx)
	var before := season.captured.size()
	var event := {"type": "goal", "clock": float(engine.clock), "minute": 2,
		"player_id": -1, "team": 0, "text": "GOAL!"}
	director.on_event(event)
	assert_eq(season.captured.size(), before + 1, "the goal was not captured")
	director.on_event(event)
	assert_eq(season.captured.size(), before + 1, "a rewound goal was captured twice")

func test_a_capture_needs_a_watch_and_a_ring() -> void:
	var fx := str((season.plan()[0] as Dictionary)["id"])
	season.watching_fixture = ""
	var before := season.captured.size()
	season.capture_goal({"source": "watch", "frames": []})
	assert_eq(season.captured.size(), before, "a clip was held with no watched fixture")
	season.start_watch(fx)
	var ring := _ring_host(303)
	var director: HighlightDirector = ring[1]
	director.history.clear()
	var held := season.captured.size()
	director.capture({"clock": 12.0, "minute": 1, "player_id": -1, "team": 0, "text": "GOAL!"})
	assert_eq(season.captured.size(), held, "a clip was cut from an empty ring")


func _live_host(seed: int, mode: String) -> Array:
	var engine = MatchEngine.new(seed, "ENG-MUN1", "ENG-MCI1")
	var host := FakeHost.new()
	host.engine = engine
	host.mode = mode
	var director := HighlightDirector.new(host)
	engine.event_fired.connect(director.on_event)
	_fill_ring(engine, director)
	return [host, director, engine]


func _stage_goal(engine, team: int) -> void:
	for p in engine.players:
		if p.is_gk:
			p.pos = Vector2(52.5, 34.0)
			p.cooldown = 0.0
	engine.phase = "play"
	engine.restart = {}
	var scorer = null
	for p in engine.players:
		if p.team == team and not p.is_gk:
			scorer = p
			break
	var goal: Vector2 = engine.target_goal_pos(team)
	engine.ball.pos = Vector2(goal.x, 34.0)
	engine.ball.vel = Vector2.ZERO
	engine.ball.z = 0.4
	engine.ball.vz = 0.0
	engine.ball.owner_id = -1
	engine.ball.shot_team = team
	engine.ball.shot_time = engine.clock
	engine.ball.last_touch_id = scorer.id
	engine.ball.last_touch_team = team
	engine.ball.planned_goal = true
	engine._check_rules()


func test_a_live_goal_clip_keeps_the_goal_on_the_board() -> void:
	var ring := _live_host(909, "goals")
	var host: FakeHost = ring[0]
	var director: HighlightDirector = ring[1]
	var engine = ring[2]
	_stage_goal(engine, 0)
	assert_eq(engine.score[0], 1, "the staged goal did not count")
	assert_true(director.waiting(), "the goal did not queue a live clip")
	assert_true(_open_pending_clip(engine, director), "the live goal clip never opened")
	var replay: GoalReplay = host.replay
	assert_not_null(replay, "the live goal clip is missing")
	var score_open: Array = replay.held["score"]
	var clock_open := float(replay.held["clock"])
	var phase_open: String = replay.held["phase"]
	var sim_open: int = int(engine.sim_tick)
	assert_eq(int(score_open[0]), 1, "the clip opened without the goal")
	var goal_frames := 0
	for frame in replay.frames:
		if int(frame.get("g", 0)) == 1:
			goal_frames += 1
	assert_gt(goal_frames, 0, "the live clip never shows the goal")
	var mid_ok := true
	while true:
		if replay.step(1.0 / 30.0):
			host.replay = null
			break
		if engine.score != score_open:
			mid_ok = false
	assert_true(mid_ok, "the board dropped the goal while the clip played")
	assert_eq(engine.score, score_open, "the clip rewound the live score")
	assert_almost_eq(float(engine.clock), clock_open, 0.001, "the clip resumed on a different clock")
	assert_eq(engine.phase, phase_open, "the clip resumed in a different phase")
	assert_eq(int(engine.sim_tick), sim_open, "the live engine ticked through the clip")
	assert_false(host.in_highlight, "the clip left the view in a replay")
	assert_true(host.fast_mode, "Goals only did not resume the fast-forward")


func test_a_watched_fixture_keeps_the_captured_clip() -> void:
	var fx := str((season.plan()[0] as Dictionary)["id"])
	var start := season.start_watch(fx)
	assert_false(start.is_empty(), "the watch did not start")
	var snaps: Array = []
	var engine = MatchEngine.new(101, "ENG-MUN1", "ENG-MCI1")
	for i in range(40):
		engine.tick()
		if i % 4 == 0:
			snaps.append(engine.to_dict())
	var captured := GoalHighlight.from_snapshots(snaps, {
		"seed": 101, "fixture_id": fx, "home": "ENG-MUN1", "away": "ENG-MCI1",
		"minute": 12, "club_id": "ENG-MUN1", "scorer_id": str(home_xi[9]["id"]),
		"scorer_name": str(home_xi[9]["name"]), "assist_name": "", "assist_id": "",
		"commentary": "Captured live!", "score_after": [1, 0],
		"sides": {"home": home_xi, "away": away_xi},
	})
	assert_false(captured.is_empty(), "the live capture produced no pack")
	assert_eq(str(captured["source"]), "watch", "the capture is not marked live")
	assert_eq((captured["frames"] as Array).size(), snaps.size(), "frames were dropped")
	season.capture_goal(captured)
	assert_eq(season.captured.size(), 1, "the season did not hold the capture")


func test_a_stored_penalty_clip_draws_as_a_spot_kick() -> void:
	var fx := str((season.plan()[0] as Dictionary)["id"])
	var row := season.record.fixtures.one(fx)
	var home := str(row["home_club_id"])
	var away := str(row["away_club_id"])
	var scorer: Dictionary = LineupPick.pick(TeamData.get_team(home))[9]
	season.record.clips.clear(fx)
	LeagueHighlights.store_auto(season.record, SEED, fx, [{
		"fixture_id": fx, "minute": 20, "kind": "goal", "club_id": home,
		"player_id": str(scorer["id"]), "player_name": str(scorer["name"]),
		"detail": str(scorer["name"]), "penalty": true,
	}], home, away)
	var stored := season.record.clips.list(fx)
	assert_eq(stored.size(), 1, "the penalty goal stored no clip")
	assert_eq(int(stored[0].get("penalty", 0)), 1, "the stored clip lost the tag")
	assert_false(LeagueHighlights.cached(season.record.clips, fx, 0), "a drawn clip was already cached")
	var pack := LeagueHighlights.pack(season.record.clips, fx, 0)
	assert_false(pack.is_empty(), "the stored penalty clip does not decode")
	var line := str(pack.get("commentary", "")).to_upper()
	assert_true(line.find("PENALTY") >= 0 or line.find("SPOT") >= 0 or line.find("TWELVE") >= 0,
		"the stored penalty clip was narrated as open play: %s" % line)
	assert_eq(str(pack.get("scorer_id", "")), str(scorer["id"]), "the clip lost its taker")
	assert_eq(int(pack.get("minute", 0)), 20, "the clip lost its minute")
	assert_true(LeagueHighlights.cached(season.record.clips, fx, 0), "the drawn clip was not stored")
	season.record.clips.clear(fx)


func test_a_stored_own_goal_clip_is_marked_and_credited_to_the_gaining_side() -> void:
	var fx := str((season.plan()[0] as Dictionary)["id"])
	var row := season.record.fixtures.one(fx)
	var home := str(row["home_club_id"])
	var away := str(row["away_club_id"])
	var defender: Dictionary = LineupPick.pick(TeamData.get_team(away))[3]
	season.record.clips.clear(fx)
	LeagueHighlights.store_auto(season.record, SEED, fx, [{
		"fixture_id": fx, "minute": 25, "kind": "goal", "club_id": home,
		"player_id": str(defender["id"]), "player_name": str(defender["name"]),
		"detail": str(defender["name"]), "own_goal": true,
	}], home, away)
	var stored := season.record.clips.list(fx)
	assert_eq(stored.size(), 1, "the own goal stored no clip")
	assert_eq(int(stored[0].get("own_goal", 0)), 1, "the stored clip lost the own-goal mark")
	assert_eq(int(stored[0].get("penalty", 0)), 0, "an own goal was stored as a penalty")
	assert_eq(str(stored[0].get("club_id", "")), home, "the clip credited the conceding side")
	var pack := LeagueHighlights.pack(season.record.clips, fx, 0)
	assert_false(pack.is_empty(), "the stored own-goal clip does not decode")
	var line := str(pack.get("commentary", "")).to_upper()
	assert_true(line.find("OWN GOAL") >= 0,
		"the stored own-goal clip was narrated as open play: %s" % line)
	assert_eq(int(pack.get("minute", 0)), 25, "the clip lost its minute")
	season.record.clips.clear(fx)


func test_a_settled_matchday_stores_a_clip_for_every_goal() -> void:
	season.watching_fixture = ""
	season.finishing = false
	var result := season.advance()
	var reports: Array = result["played"]
	assert_gt(reports.size(), 0, "the matchday did not settle")
	var goals := 0
	var clips := 0
	var sample: Dictionary = {}
	for report in reports:
		var rows: Array = report.get("highlights", [])
		var reported := 0
		for e in report["events"]:
			if str(e.get("kind", "")) == "goal":
				reported += 1
		goals += reported
		clips += rows.size()
		assert_eq(rows.size(), reported, "a goal has no stored clip")
		for row in rows:
			assert_true(str(row.get("commentary", "")) != "", "a clip has no line")
			if sample.is_empty():
				sample = row
	assert_gt(goals, 0, "no goals were reported at all")
	assert_eq(clips, goals, "the clips do not cover the goals")
	assert_false(sample.is_empty(), "no clip row to draw")
	var pack := LeagueHighlights.pack(season.record.clips, str(sample["fixture_id"]), int(sample["goal_index"]))
	assert_false(pack.is_empty(), "a stored clip does not decode")
	assert_eq(str(pack["scorer_id"]), str(sample["scorer_id"]), "the clip's scorer drifted")
	assert_eq(int(pack["minute"]), int(sample["minute"]), "the clip's minute drifted")

func test_a_settled_clip_is_drawn_from_its_recipe() -> void:
	var fixture := ""
	var row := {}
	for candidate in season.record.fixtures.all():
		for r in season.record.clips.list(str(candidate["id"])):
			if str(r.get("source", "")) == "auto":
				fixture = str(candidate["id"])
				row = r
				break
		if not row.is_empty():
			break
	assert_false(row.is_empty(), "no settled clip to draw")
	var index := int(row["goal_index"])
	var fx := season.record.fixtures.one(fixture)
	var home := str(fx["home_club_id"])
	var away := str(fx["away_club_id"])
	var club := str(row["club_id"])
	var score := [0, 0]
	var goals := 0
	for e in season.report(fixture)["events"]:
		if str(e.get("kind", "")) != "goal":
			continue
		score[0 if str(e["club_id"]) == home else 1] += 1
		if goals >= index:
			break
		goals += 1
	var fields := {
		"fixture_id": fixture, "goal_index": index, "minute": int(row["minute"]),
		"home": home, "away": away, "club_id": club,
		"player_id": str(row["scorer_id"]), "player_name": str(row["scorer_name"]),
		"assist_id": str(row["assist_id"]), "assist_name": str(row["assist_name"]),
		"club_short": LeagueHighlights.short_name(club),
		"opp_short": LeagueHighlights.short_name(away if club == home else home),
		"score_after": score, "source": "auto", "commentary": str(row["commentary"]),
		"penalty": int(row.get("penalty", 0)) == 1,
	}
	var sides := {"home": LineupPick.pick(TeamData.get_team(home)),
		"away": LineupPick.pick(TeamData.get_team(away))}
	var eager := GoalHighlight.pack(
		_clip(fields, sides, GoalHighlight.seed_for(SEED, fixture, index)))
	var stored: PackedByteArray = PLDatabase.row(
		"SELECT bytes FROM goal_highlight WHERE fixture_id = ? AND goal_index = ?;",
		[fixture, index]).get("bytes", PackedByteArray())
	assert_false(stored.is_empty(), "the report did not draw the clip")
	assert_true(stored == eager, "the drawn clip is not the one the recipe describes")
	season.record.clips.add([{"fixture_id": "gw99-NONE-NONE", "goal_index": 0,
		"club_id": "NONE", "minute": 1, "source": "auto"}])
	assert_true(LeagueHighlights.pack(season.record.clips, "gw99-NONE-NONE", 0).is_empty(),
		"a recipe without its clubs drew a clip")
	assert_true(LeagueHighlights.pack(season.record.clips, "gw99-NONE-NONE", 7).is_empty(),
		"a missing clip decoded to a picture")

func test_a_clip_records_the_assist_it_was_built_with() -> void:
	var row := {}
	for candidate in season.record.fixtures.all():
		var rows := season.record.clips.list(str(candidate["id"]))
		if not rows.is_empty():
			row = rows[0]
			break
	assert_false(row.is_empty(), "no settled clip to check")
	var name := str(row.get("assist_name", ""))
	var pack := LeagueHighlights.pack(season.record.clips, str(row["fixture_id"]), int(row["goal_index"]))
	assert_eq(str(pack.get("assist", "")), name, "the clip and its row disagree on the assist")
	assert_eq(str(pack.get("scorer", "")), str(row.get("scorer_name", "")),
		"the clip and its row disagree on the scorer")

func test_reopening_the_save_replays_the_same_clip() -> void:
	var fixture := ""
	var index := 0
	var before := PackedByteArray()
	for fx in season.record.fixtures.all():
		var rows := season.record.clips.list(str(fx["id"]))
		if rows.is_empty():
			continue
		fixture = str(fx["id"])
		index = int((rows[0] as Dictionary)["goal_index"])
		before = GoalHighlight.pack(LeagueHighlights.pack(season.record.clips, fixture, index))
		break
	assert_false(before.is_empty(), "no clip was stored to reopen")
	var slug := season.save.slug
	season.close()
	season = LeagueSeasonReport.open(slug)
	assert_not_null(season, "the save did not reopen")
	LeagueSeasonReport.active = season
	var after := GoalHighlight.pack(season.goal_clip(fixture, index))
	assert_true(before == after, "reopening changed the stored clip")
	var pack := season.goal_clip(fixture, index)
	assert_true(str(pack.get("commentary", "")) != "", "the reopened clip lost its line")


func test_a_pack_carries_the_official_on_every_frame() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var frames: Array = clip["frames"]
	assert_gt(frames.size(), 2, "the clip is too short to carry an official")
	for frame in frames:
		assert_true(GoalHighlight.official_on_pitch(frame as Dictionary),
			"a packed frame has no on-pitch official")
	var first := GoalHighlight.official_at(frames[0])
	var last := GoalHighlight.official_at(frames[frames.size() - 1])
	assert_gt(first.distance_to(last), 0.5, "the official never moved with the play")
	assert_true(GoalHighlight.unpack(GoalHighlight.pack(clip)).get("frames", []).size() > 0,
		"the official frames do not survive the codec")

func test_a_captured_pack_keeps_the_engine_referee() -> void:
	var engine = MatchEngine.new(321, "ENG-MUN1", "ENG-MCI1")
	var snaps: Array = []
	var refs: Array = []
	for i in range(12):
		engine.tick()
		if i % 3 == 0:
			snaps.append(engine.to_dict())
			refs.append(engine.referee.pos)
	var clip := GoalHighlight.from_snapshots(snaps, {"seed": 321, "fixture_id": "gw01-MUN-MCI"})
	assert_eq((clip["frames"] as Array).size(), refs.size(), "the capture lost a frame")
	var frames: Array = clip["frames"]
	for i in range(frames.size()):
		var stored := GoalHighlight.official_at(frames[i])
		assert_lt(stored.distance_to(refs[i]), 0.02,
			"the pack moved the engine's official at frame %d" % i)

func test_the_replay_places_the_pack_official() -> void:
	var clip := _clip(_goal(), _sides(), 1)
	var host := FakeHost.new()
	host.engine = MatchEngine.new(int(clip["seed"]), "ENG-MUN1", "ENG-MCI1")
	var replay := GoalReplay.open_live(host, clip)
	assert_not_null(replay, "the clip did not open")
	var frames: Array = replay.frames
	var at := frames.size() / 2
	replay.t = float(frames[at].get("t", 0.0))
	replay.apply(false)
	var stored := GoalHighlight.official_at(frames[at])
	assert_lt(host.engine.referee.pos.distance_to(stored), 0.05,
		"the replay did not place the stored official")
	var ball := GoalHighlight.ball_at(frames[at])
	var invented := Vector2(ball.x - 9.0, ball.y + 7.0)
	assert_gt(host.engine.referee.pos.distance_to(invented), 0.05,
		"the replay still invented the official's offset")
	assert_true(host.engine.referee.pos.x >= 0.0 and host.engine.referee.pos.x <= 105.0,
		"the official left the pitch on x")
	assert_true(host.engine.referee.pos.y >= 0.0 and host.engine.referee.pos.y <= 68.0,
		"the official left the pitch on y")
	replay.finish(false)
	var bare := clip.duplicate(true)
	for frame in bare["frames"]:
		(frame as Dictionary).erase("r")
	var fallback := GoalReplay.open_live(host, bare)
	assert_not_null(fallback, "a pack without officials stopped the clip playing")
	var kept: Vector2 = host.engine.referee.pos
	fallback.t = float(frames[at].get("t", 0.0))
	fallback.apply(false)
	var loose := GoalHighlight.ball_at(bare["frames"][at])
	var desired := kept.lerp(Vector2(loose.x - 9.0, loose.y + 7.0), 0.12)
	assert_lt(host.engine.referee.pos.distance_to(desired), 0.02,
		"a pack without officials did not use the old offset")
	assert_false(GoalHighlight.blend(bare["frames"][0], bare["frames"][1], 0.5).has("r"),
		"a blend invented an official the pack never stored")
	fallback.finish(false)

func test_the_oracle_catches_a_pack_without_an_official() -> void:
	var goal := _goal()
	var request := GoalHighlight.request_of(goal)
	var clip := _clip(goal, _sides(), 1)
	for frame in clip["frames"]:
		(frame as Dictionary).erase("r")
	var found := MatchReportClips.pack_checks(clip, request)
	assert_eq(found.size(), 1, "a pack with no official passed the oracle")
	assert_eq(str((found[0] as Dictionary)["id"]), MatchReportConstraints.ID_CLIP_OFFICIAL,
		"the oracle reported the wrong predicate")
	var whole := _clip(goal, _sides(), 1)
	assert_true(MatchReportClips.pack_checks(whole, request).is_empty(),
		"a good pack raised an official breach")

func test_a_stale_watch_row_is_not_redrawn_and_a_stale_auto_row_is() -> void:
	var fixtures: Array = season.record.fixtures.all(2)
	assert_gt(fixtures.size(), 0, "the clip season has no fixtures")
	var fx := str((fixtures[0] as Dictionary)["id"])
	var row := season.record.fixtures.one(fx)
	var home := str(row["home_club_id"])
	season.record.clips.clear(fx)
	var legacy := _clip(_goal(), _sides(), 1)
	legacy["version"] = 1
	for frame in legacy["frames"]:
		(frame as Dictionary).erase("r")
	season.record.clips.add([{"fixture_id": fx, "goal_index": 0, "club_id": home,
		"minute": 34, "source": "watch", "home_club_id": home,
		"away_club_id": str(row["away_club_id"])}])
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = ?, version = 1 WHERE fixture_id = ? AND goal_index = 0;",
		[GoalHighlight.pack(legacy), fx])
	assert_true(LeagueHighlights.pack(season.record.clips, fx, 0).is_empty(),
		"a retired watch row was redrawn as an AUTO clip")
	assert_true(LeagueHighlights.begin_build(season.record.clips, fx, 0) == null,
		"the play path started an AUTO build for a retired watch row")
	assert_false(LeagueHighlights.finish_build(season.record.clips, fx, 0, GoalClipBuild.new()),
		"the play path redrew a retired watch row")
	var kept := PLDatabase.row(
		"SELECT version FROM goal_highlight WHERE fixture_id = ? AND goal_index = 0;",
		[fx])
	assert_eq(int(kept.get("version", -1)), 1,
		"finishing a watch row rewrote the stored clip")
	assert_true(LeagueHighlights.begin_build(season.record.clips, fx, 4) == null,
		"the play path built a goal that was never stored")
	assert_false(LeagueHighlights.finish_build(season.record.clips, fx, 4, null),
		"the play path stored a goal that was never recorded")
	season.record.clips.clear(fx)
	season.record.clips.add([{"fixture_id": fx, "goal_index": 0, "club_id": home,
		"minute": 34, "source": "auto", "home_club_id": home,
		"away_club_id": str(row["away_club_id"])}])
	PLDatabase.execute(
		"UPDATE goal_highlight SET bytes = ?, version = 2 WHERE fixture_id = ? AND goal_index = 0;",
		[GoalHighlight.pack(legacy), fx])
	var drawn := LeagueHighlights.pack(season.record.clips, fx, 0)
	assert_false(drawn.is_empty(), "a stale auto row did not redraw")
	assert_eq(int(drawn.get("version", 0)), GoalHighlight.VERSION, "the redraw kept the old version")
	var build := LeagueHighlights.begin_build(season.record.clips, fx, 0)
	assert_not_null(build, "the play path refused to rebuild a stale auto row")
	build = null
	season.record.clips.clear(fx)

func test_a_first_open_builds_in_bounded_slices() -> void:
	var clips: LeagueClips = season.record.clips
	var target := ""
	for candidate in season.record.fixtures.all():
		for row in clips.list(str((candidate as Dictionary)["id"])):
			if str((row as Dictionary).get("source", "")) == "auto":
				target = str((candidate as Dictionary)["id"])
				break
		if target != "":
			break
	assert_true(target != "", "no stored auto clip to build")
	var build = LeagueHighlights.begin_build(clips, target, 0)
	assert_not_null(build, "the play path refused to start an AUTO build")
	assert_false(build.advance(LeagueWatch.BUILD_TICKS),
		"one slice drew the whole 600-tick run, so the wait would block a frame")
	var slices := 1
	var guard := 0
	while not build.advance(LeagueWatch.BUILD_TICKS) and guard < 200:
		slices += 1
		guard += 1
	assert_gt(slices, 1, "the build finished in one slice")
	assert_gt(LeagueWatch.BUILD_SLICE_USEC, 0,
		"a zero slice budget would block every frame until the run ended")
	assert_lt(LeagueWatch.BUILD_SLICE_USEC, 100000,
		"a slice this long would hold the frame for a visible stall before yielding")

func test_the_schema_migrates_an_older_save() -> void:
	var save := SeasonBootstrap.create("Migrating", LeagueRulesTemplates.defaults())
	assert_not_null(save, "the save was not created")
	PLDatabase.execute("DROP TABLE goal_highlight;")
	var found := PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'goal_highlight';")
	assert_true(found.is_empty(), "the table was not dropped")
	var reopened := LeagueSaveBoot.open(save.slug)
	assert_not_null(reopened, "the old save did not reopen")
	var back := PLDatabase.row(
		"SELECT name FROM sqlite_master WHERE type = 'table' AND name = 'goal_highlight';")
	assert_false(back.is_empty(), "opening an old save did not add the clip table")
	LeagueSaveBoot.open(season.save.slug)


func test_the_clip_engine_carries_fixture_conditions() -> void:
	ConditionsConstraints.enabled = true
	ConditionsConstraints.assert_on_breach = false
	ConditionsConstraints.clear()
	var conditions := {"weather": "snow", "home": 1.0, "away": 1.0, "total": 1.0}
	var eng := MatchEngine.new(SEED, "ENG-MUN1", "ENG-MCI1", Callable(),
		{"conditions": conditions})
	ConditionsConstraints.enabled = false
	assert_eq(eng.condition_weather, "snow", "the clip engine lost the weather")
	assert_almost_eq(float(eng.condition_speed), 0.96, 0.0001,
		"snow did not set the player speed carrier")
	assert_true(ConditionsConstraints.breaches().is_empty(),
		"the condition price tripped the oracle")
