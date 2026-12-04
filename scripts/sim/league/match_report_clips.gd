class_name MatchReportClips
extends RefCounted


const SCORE_GOALS_MISMATCH := "the clip count does not equal the saved score's goals"
const ORDER_MISMATCH := "the clips are not in minute order"
const RUNNING_MISMATCH := "the running score on the last clip is not the saved score"
const SAMPLE_DT := 1.0 / GoalHighlight.FPS


static func breaches(fixture_id: String) -> Array:
	var fixture := PLDatabase.row(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, status "
		+ "FROM league_fixture WHERE id = ?;", [fixture_id])
	if fixture.is_empty() or str(fixture.get("status", "")) != "played":
		return []
	return evaluate(events(fixture_id), clips(fixture_id),
		str(fixture.get("home_club_id", "")), str(fixture.get("away_club_id", "")),
		int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)))


static func pack_checks(pack: Dictionary, request: Dictionary) -> Array:
	if pack.is_empty():
		return [clip_breach(MatchReportConstraints.ID_CLIP_BLOCK, "the pack is empty")]
	var frames: Array = pack.get("frames", [])
	if frames.is_empty():
		return [clip_breach(MatchReportConstraints.ID_CLIP_SHAPE, "the pack has no frames")]
	var block = pack.get("goal", {})
	var body: Dictionary = block if block is Dictionary else {}
	var goal_frame := int(body.get("goal_frame", -1))
	var found: Array = []
	found.append_array(_shape_checks(frames, goal_frame))
	found.append_array(_official_checks(pack, frames))
	found.append_array(_goal_frame_checks(frames, goal_frame, request, body))
	found.append_array(_block_checks(body, request))
	found.append_array(_score_checks(frames, goal_frame, request))
	found.append_array(_minute_checks(frames, goal_frame, request))
	found.append_array(_motion_checks(frames, goal_frame))
	found.append_array(_inevitability_checks(body, request, frames))
	return found


static func _motion_checks(frames: Array, goal_frame: int) -> Array:
	if goal_frame <= 0:
		return [clip_breach(MatchReportConstraints.ID_CLIP_MOTION,
			"the pack has no pre-goal frames to compare")]
	var bodies := (frames[0] as Dictionary).get("p", [])
	var n := (bodies as Array).size() / 2
	var travelled := 0
	var stepped := 0
	var still_last := 0
	var last := goal_frame
	var window := maxi(1, int(round(1.0 / SAMPLE_DT)))
	var start := maxi(1, last - window + 1)
	for i in range(n):
		var base := player_at(frames[0], i)
		var far := 0.0
		var step := 0.0
		for f in range(1, goal_frame + 1):
			var at := player_at(frames[f], i)
			far = maxf(far, at.distance_to(base))
			step = maxf(step, at.distance_to(player_at(frames[f - 1], i)))
		if far >= 2.0:
			travelled += 1
		if step >= 0.08:
			stepped += 1
		var tail := 0.0
		for f in range(start, last + 1):
			tail = maxf(tail, player_at(frames[f], i).distance_to(player_at(frames[f - 1], i)))
		if tail >= 0.08:
			still_last += 1
	var found: Array = []
	if travelled < int(ceil(0.68 * float(n))):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_MOTION,
			"only %d of %d bodies travelled two metres" % [travelled, n]))
	if stepped < int(ceil(0.55 * float(n))):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_MOTION,
			"only %d of %d bodies took a step" % [stepped, n]))
	if still_last < int(ceil(0.36 * float(n))):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_MOTION,
			"only %d of %d bodies moved in the last second" % [still_last, n]))
	return found


static func _inevitability_checks(block: Dictionary, request: Dictionary,
		frames: Array) -> Array:
	var found: Array = []
	var goal_frame := int(block.get("goal_frame", -1))
	if goal_frame < 0 or goal_frame >= frames.size() - 1:
		return [clip_breach(MatchReportConstraints.ID_CLIP_INEVITABLE,
			"the pack never reaches its goal")]
	var scorer := str(request.get("scorer_id", ""))
	if scorer != "" and str(block.get("scorer_key", "")) != scorer:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_INEVITABLE,
			"the drawn pack credits another scorer"))
	var assist := str(request.get("assist_id", ""))
	if assist != "" and not bool(request.get("penalty", false)) \
			and str(block.get("assist_key", "")) != assist:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_INEVITABLE,
			"the drawn pack lost the requested assist"))
	if goal_frame >= frames.size() - 1:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_INEVITABLE,
			"the goal is not drawn before the pack ends"))
	return found


static func player_at(frame: Dictionary, index: int) -> Vector2:
	return GoalHighlight.player_at(frame, index)


static func _shape_checks(frames: Array, goal_frame: int) -> Array:
	var found: Array = []
	if absf(float((frames[0] as Dictionary).get("t", -1.0))) > 0.005:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_SHAPE,
			"the clip does not start at t = 0"))
	var previous := float((frames[0] as Dictionary).get("t", 0.0))
	for i in range(1, frames.size()):
		var at := float((frames[i] as Dictionary).get("t", 0.0))
		if at <= previous:
			found.append(clip_breach(MatchReportConstraints.ID_CLIP_SHAPE,
				"frame times do not increase"))
			break
		if absf(at - previous - SAMPLE_DT) > 0.02:
			found.append(clip_breach(MatchReportConstraints.ID_CLIP_SHAPE,
				"the pack does not sample at 12 fps"))
			break
		previous = at
	if goal_frame < 0 or goal_frame >= frames.size() - 1:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_SHAPE,
			"the goal frame has no frame after it"))
	return found


static func _official_checks(pack: Dictionary, frames: Array) -> Array:
	var margin: float = GoalHighlight.OFFICIAL_MARGIN
	for frame in frames:
		var r: Array = (frame as Dictionary).get("r", [])
		if r.size() < 4:
			return [clip_breach(MatchReportConstraints.ID_CLIP_OFFICIAL,
				"a version 2 frame is missing the official")]
		if float(r[0]) < margin or float(r[0]) > GoalHighlight.PITCH_L - margin \
				or float(r[1]) < margin or float(r[1]) > GoalHighlight.PITCH_W - margin:
			return [clip_breach(MatchReportConstraints.ID_CLIP_OFFICIAL,
				"the official is off the pitch")]
		if absf(float(r[2])) + absf(float(r[3])) < 0.01:
			return [clip_breach(MatchReportConstraints.ID_CLIP_OFFICIAL,
				"the official has no facing")]
	return []


static func _goal_frame_checks(frames: Array, goal_frame: int, request: Dictionary,
		block: Dictionary) -> Array:
	var found: Array = []
	if goal_frame < 0 or goal_frame >= frames.size():
		return [clip_breach(MatchReportConstraints.ID_CLIP_GOAL_FRAME,
			"the pack names no goal frame")]
	if int((frames[goal_frame] as Dictionary).get("g", 0)) != 1:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL_FRAME,
			"the goal frame does not show the goal"))
	var scorer := str(request.get("scorer_id", ""))
	if scorer != "" and str(block.get("scorer_key", "")) != scorer:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL_FRAME,
			"the goal frame credits another scorer"))
	return found


static func _block_checks(block: Dictionary, request: Dictionary) -> Array:
	var found: Array = []
	var scorer := str(request.get("scorer_id", ""))
	var assist := str(request.get("assist_id", ""))
	var penalty := bool(request.get("penalty", false))
	var own_goal := bool(request.get("own_goal", false))
	if str(block.get("scorer_key", "")) != scorer:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the engine block names another scorer"))
	if bool(block.get("penalty", false)) != penalty:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the engine block's penalty flag does not match the row"))
	if bool(block.get("own_goal", false)) != own_goal:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the engine block's own-goal flag does not match the row"))
	if int(block.get("minute", -1)) != int(request.get("minute", 0)):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the engine block's minute does not match the row"))
	if penalty and assist != "":
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"a penalty row carries an assist"))
	if own_goal and penalty:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"an own-goal row is also a penalty"))
	if assist != "" and assist == scorer:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the assist is the scorer"))
	if not penalty and assist != "" and str(block.get("assist_key", "")) != assist:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_BLOCK,
			"the tagged assist did not survive the shot"))
	return found


static func _score_checks(frames: Array, goal_frame: int, request: Dictionary) -> Array:
	var found: Array = []
	var after: Array = request.get("score_after", [0, 0])
	var home := str(request.get("home", ""))
	var club := str(request.get("club_id", home))
	var side := 0 if club == home else 1
	var before := [int(after[0]), int(after[1])]
	before[side] = maxi(int(before[side]) - 1, 0)
	var last: Dictionary = frames[frames.size() - 1]
	var last_score: Array = last.get("s", [0, 0])
	if int(last_score[0]) != int(after[0]) or int(last_score[1]) != int(after[1]):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_SCORE_LINE,
			"the last frame does not carry score_after"))
	for i in range(frames.size()):
		var score: Array = (frames[i] as Dictionary).get("s", [0, 0])
		var expected := before if i < goal_frame else after
		if int(score[0]) != int(expected[0]) or int(score[1]) != int(expected[1]):
			found.append(clip_breach(MatchReportConstraints.ID_CLIP_SCORE_LINE,
				"frame %d carries the wrong score" % i))
			break
	return found


static func _minute_checks(frames: Array, goal_frame: int, request: Dictionary) -> Array:
	if goal_frame < 0 or goal_frame >= frames.size():
		return []
	var clock := float((frames[goal_frame] as Dictionary).get("c", 0.0))
	if int(ceil(clock / 60.0)) != int(request.get("minute", 0)):
		return [clip_breach(MatchReportConstraints.ID_CLIP_MINUTE,
			"the goal frame reads the wrong minute")]
	return []


static func evaluate(events: Array, clips: Array, home: String, away: String,
		home_goals: int, away_goals: int) -> Array:
	var goals := 0
	for event in events:
		if str((event as Dictionary).get("kind", "")) == "goal":
			goals += 1
	var found: Array = []
	if clips.size() != goals:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_COUNT,
			"%d clips for %d goal events" % [clips.size(), goals]))
	if clips.size() != home_goals + away_goals:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_SCORE,
			SCORE_GOALS_MISMATCH + " (%d clips, %d goals)" % [
				clips.size(), home_goals + away_goals]))
	var score := [0, 0]
	var last_minute := -1
	for row in clips:
		var minute := int((row as Dictionary).get("minute", 0))
		if minute < last_minute:
			found.append(clip_breach(MatchReportConstraints.ID_CLIP_RUNNING, ORDER_MISMATCH))
		last_minute = minute
		var club := str((row as Dictionary).get("club_id", ""))
		if club == home:
			score[0] += 1
		elif club == away:
			score[1] += 1
		else:
			found.append(clip_breach(MatchReportConstraints.ID_CLIP_RUNNING,
				"a clip names %s, neither side" % club))
	if int(score[0]) != home_goals or int(score[1]) != away_goals:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_RUNNING,
			"%s (%d-%d against %d-%d)" % [RUNNING_MISMATCH, int(score[0]), int(score[1]),
				home_goals, away_goals]))
	return found


static func events(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT fixture_id, minute, kind, player_id, club_id FROM match_event "
		+ "WHERE fixture_id = ? AND kind <> ? ORDER BY minute, id;",
		[fixture_id, CupTied.APPEARANCE])


static func clips(fixture_id: String) -> Array:
	return PLDatabase.rows(
		"SELECT fixture_id, goal_index, minute, club_id FROM goal_highlight "
		+ "WHERE fixture_id = ? ORDER BY goal_index;", [fixture_id])


static func clip_breach(id: String, detail: String) -> Dictionary:
	return MatchReportConstraints.breach(id, detail)


static func played_ids() -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
			"SELECT f.id AS id FROM league_fixture f WHERE f.status = 'played' "
			+ "AND (EXISTS (SELECT 1 FROM match_event e WHERE e.fixture_id = f.id "
			+ "AND e.kind <> 'appearance') OR EXISTS (SELECT 1 FROM goal_highlight g "
			+ "WHERE g.fixture_id = f.id)) ORDER BY f.id;"):
		out.append(str(row.get("id", "")))
	return out
