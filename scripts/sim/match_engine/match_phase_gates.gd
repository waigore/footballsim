class_name MatchPhaseGates
extends RefCounted


const FIELD_L := 105.0
const FIELD_W := 68.0
const FIELD_CENTER := Vector2(52.5, 34.0)
const PENALTY_D := 11.0
const SIX_YARD_X := 5.5


static func transition(prev: Dictionary, to: String) -> Array:
	if prev.is_empty():
		return []
	var from := str(prev.get("phase", ""))
	if from == to or legal(from, to):
		return []
	return [MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_TRANSITION,
		"an illegal phase transition %s -> %s" % [from, to])]


static func legal(from: String, to: String) -> bool:
	match from:
		"play":
			return to in ["restart", "goal", "half_time", "et_break", "shootout", "full_time"]
		"restart":
			return to in ["play", "restart", "half_time", "et_break", "shootout", "full_time"]
		"goal", "half_time", "et_break":
			return to == "restart" or to in ["half_time", "full_time", "et_break"]
		"shootout":
			return to == "full_time"
		"full_time":
			return to == "full_time"
	return false


static func goal_once(scope: String, prev: Dictionary, home: int, away: int) -> Array:
	if scope != "goal" or prev.is_empty():
		return []
	var before := int(prev.get("home", 0)) + int(prev.get("away", 0))
	var now := home + away
	if now == before + 1:
		return []
	return [MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_GOAL,
		"a goal event moved the score by %d, not 1" % [now - before])]


static func gate(scope: String, prev: Dictionary, phase: String, half: int, home: int,
		away: int, requires_winner: bool, extra_time_allowed: bool, finished: bool) -> Array:
	var found: Array = []
	if scope == "shootout":
		if not requires_winner:
			found.append(_gate_breach("a shootout began without a required winner"))
		if home != away:
			found.append(_gate_breach("a shootout began at %d-%d, not level" % [home, away]))
	if scope == "kickoff":
		var before_half := int(prev.get("half", half))
		if half == 2 and before_half == 1 and str(prev.get("phase", "")) != "half_time":
			found.append(_gate_breach("the second half began outside half-time"))
		if half >= 3 and before_half < 3:
			if not requires_winner:
				found.append(_gate_breach("extra time began without a required winner"))
			if not extra_time_allowed:
				found.append(_gate_breach("extra time began in a round that forbids it"))
			if home != away:
				found.append(_gate_breach("extra time began at %d-%d, not level" % [home, away]))
	if scope == "full_time" and phase == "full_time" and not finished:
		found.append(_gate_breach("full time was recorded before the match finished"))
	if scope == "half_time" and half != 1:
		found.append(_gate_breach("half-time closed half %d, not the first" % half))
	if scope == "et_break" and half != 2 and half != 3:
		found.append(_gate_breach("the extra-time break closed half %d" % half))
	if scope == "shootout" and half != 2 and half != 4:
		found.append(_gate_breach("a shootout opened in half %d" % half))
	return found


static func goal_kickoff(scope: String, phase: String, prev: Dictionary,
		kickoff_team: int) -> Array:
	if str(prev.get("phase", "")) != "goal":
		return []
	if scope != "kickoff":
		return [MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_GOAL,
			"the event after a goal was a %s, not a kickoff" % phase)]
	var conceded := int(prev.get("goal_conceded_by", -1))
	if conceded < 0 or kickoff_team == conceded:
		return []
	return [MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_GOAL,
		"the kickoff after a goal went to side %d, not the conceding side %d"
		% [kickoff_team, conceded])]


static func possession_after(restart_team: int, owner: int) -> Array:
	if restart_team < 0 or owner < 0 or owner == restart_team:
		return []
	return [MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_RESTART,
		"the restart went to side %d but possession went to side %d" % [restart_team, owner])]


static func score_checks(home: int, away: int, goals_home: int, goals_away: int,
		sheet: int) -> Array:
	var found: Array = []
	if goals_home != home:
		found.append(MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_SCORE,
			"side 0 scored %d goals but the score reads %d" % [goals_home, home]))
	if goals_away != away:
		found.append(MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_SCORE,
			"side 1 scored %d goals but the score reads %d" % [goals_away, away]))
	if sheet != home + away:
		found.append(MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_SCORE,
			"the goal sheet holds %d events but the score totals %d" % [sheet, home + away]))
	return found


static func score(engine: MatchEngine) -> Array:
	if bool(engine.abandoned):
		return []
	return score_checks(int(engine.score[0]), int(engine.score[1]),
		int(engine.stats[0]["goals"]), int(engine.stats[1]["goals"]), engine.goal_sheet.size())


static func _gate_breach(detail: String) -> Dictionary:
	return MatchPhaseConstraints.breach(MatchPhaseConstraints.ID_GATE, detail)
