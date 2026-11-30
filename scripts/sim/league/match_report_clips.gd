class_name MatchReportClips
extends RefCounted


const SCORE_GOALS_MISMATCH := "the clip count does not equal the saved score's goals"
const ORDER_MISMATCH := "the clips are not in minute order"
const RUNNING_MISMATCH := "the running score on the last clip is not the saved score"
const OFFICIAL_MISSING := "a packed frame carries no on-pitch official"
const PACK_BROKEN := "a stored clip pack does not decode"


static func breaches(fixture_id: String) -> Array:
	var fixture := PLDatabase.row(
		"SELECT home_club_id, away_club_id, home_goals, away_goals, status "
		+ "FROM league_fixture WHERE id = ?;", [fixture_id])
	if fixture.is_empty() or str(fixture.get("status", "")) != "played":
		return []
	var found := evaluate(events(fixture_id), clips(fixture_id),
		str(fixture.get("home_club_id", "")), str(fixture.get("away_club_id", "")),
		int(fixture.get("home_goals", 0)), int(fixture.get("away_goals", 0)))
	found.append_array(pack_breaches(fixture_id))
	return found


static func pack_breaches(fixture_id: String) -> Array:
	var out: Array = []
	for row in PLDatabase.rows(
		"SELECT goal_index, bytes FROM goal_highlight WHERE fixture_id = ? ORDER BY goal_index;",
		[fixture_id]):
		var bytes = row.get("bytes", PackedByteArray())
		if not bytes is PackedByteArray or (bytes as PackedByteArray).is_empty():
			continue
		var index := int(row.get("goal_index", 0))
		var clip := GoalHighlight.unpack(bytes)
		if clip.is_empty():
			out.append(clip_breach(MatchReportConstraints.ID_CLIP_OFFICIAL,
				"%s (clip %d)" % [PACK_BROKEN, index]))
			continue
		for frame in clip.get("frames", []):
			if GoalHighlight.official_on_pitch(frame as Dictionary):
				continue
			out.append(clip_breach(MatchReportConstraints.ID_CLIP_OFFICIAL,
				"%s (clip %d)" % [OFFICIAL_MISSING, index]))
			break
	return out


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
