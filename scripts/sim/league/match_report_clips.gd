class_name MatchReportClips
extends RefCounted


const SCORE_GOALS_MISMATCH := "the clip count does not equal the saved score's goals"
const ORDER_MISMATCH := "the clips are not in minute order"
const RUNNING_MISMATCH := "the running score on the last clip is not the saved score"


static func breaches(fixture_id: String) -> Array:
	var fixture := PLDatabase.row(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, status "
		+ "FROM league_fixture WHERE id = ?;", [fixture_id])
	if fixture.is_empty() or str(fixture.get("status", "")) != "played":
		return []
	var found := evaluate(events(fixture_id), clips(fixture_id),
		str(fixture.get("home_club_id", "")), str(fixture.get("away_club_id", "")),
		int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)))
	found.append_array(_pack_breaches(fixture_id))
	return found


static func _pack_breaches(fixture_id: String) -> Array:
	var found: Array = []
	for row in PLDatabase.rows(
			"SELECT minute, scorer_id, assist_id, penalty, source, bytes "
			+ "FROM goal_highlight WHERE fixture_id = ? ORDER BY goal_index;", [fixture_id]):
		var bytes = (row as Dictionary).get("bytes", PackedByteArray())
		if not bytes is PackedByteArray or (bytes as PackedByteArray).is_empty():
			continue
		var clip := GoalHighlight.unpack(bytes)
		if clip.is_empty():
			continue
		found.append_array(_pack_checks(row, clip))
	return found


static func _pack_checks(row: Dictionary, clip: Dictionary) -> Array:
	var found: Array = []
	var version := int(clip.get("version", 0))
	var frames: Array = clip.get("frames", [])
	if version <= 1:
		for frame in frames:
			if (frame as Dictionary).has("r"):
				found.append(clip_breach(MatchReportConstraints.ID_CLIP_REFEREE,
					"a version 1 clip carries a version 2 referee field"))
				break
		return found
	var ref_ok := true
	var margin: float = MatchEngine.OFFICIAL_MARGIN
	for frame in frames:
		var r: Array = (frame as Dictionary).get("r", [])
		if r.size() < 4:
			ref_ok = false
			break
		if float(r[0]) < margin or float(r[0]) > MatchEngine.L - margin \
				or float(r[1]) < margin or float(r[1]) > MatchEngine.W - margin:
			ref_ok = false
			break
		if absf(float(r[2])) + absf(float(r[3])) < 0.01:
			ref_ok = false
			break
	if not ref_ok:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_REFEREE,
			"a version 2 frame is missing an in-bounds official"))
	if str(row.get("source", "")) != "auto":
		return found
	if not frames.is_empty() and int((frames[frames.size() - 1] as Dictionary).get("g", 0)) != 1:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL,
			"the clip's last frame does not show the goal"))
	var block = clip.get("goal", {})
	if block is Dictionary and not (block as Dictionary).is_empty():
		found.append_array(_block_checks(row, block as Dictionary))
	return found


static func _block_checks(row: Dictionary, block: Dictionary) -> Array:
	var found: Array = []
	if int(block.get("minute", -1)) != int(row.get("minute", 0)):
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL,
			"the engine block's minute does not match the clip row"))
	var scorer := str(row.get("scorer_id", ""))
	if scorer != "" and str(block.get("scorer_key", "")) != scorer:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL,
			"the engine block names another scorer"))
	var penalty := int(row.get("penalty", 0)) == 1
	if bool(block.get("penalty", false)) != penalty:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL,
			"the engine block's penalty flag does not match the clip row"))
	var assist := str(row.get("assist_id", ""))
	if not penalty and assist != "" and str(block.get("assist_key", "")) != assist:
		found.append(clip_breach(MatchReportConstraints.ID_CLIP_GOAL,
			"the tagged assist did not survive the shot"))
	return found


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
