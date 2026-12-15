class_name MatchPhaseGoalChecks
extends RefCounted


const ID_GOAL_CREDIT := "C-PHASE-14"
const ID_PENALTY_GOAL := "C-PHASE-15"
const ASSIST_WINDOW := 16.0


static func engine_facts(engine: MatchEngine) -> Dictionary:
	var goal: Dictionary = engine.last_goal
	if goal.is_empty():
		return {}
	var fair_touch: bool = bool(engine.ball.last_touch_fair)
	var scorer_id := int(engine.ball.last_touch_id)
	if not fair_touch and int(engine.ball.fair_touch_id) >= 0:
		scorer_id = int(engine.ball.fair_touch_id)
	var scorer = engine.by_id.get(scorer_id, null)
	var team := int(goal.get("team", -1))
	var conceding := int(goal.get("conceded_by", -1))
	var own_goal := bool(goal.get("own_goal", false))
	var helper_team := -1
	var helper_age := 0.0
	var helper_is_scorer := false
	var key := str(goal.get("assist_key", ""))
	if key != "":
		for q in engine.players:
			if str(q.key) != key:
				continue
			helper_team = int(q.team)
			helper_is_scorer = scorer != null and q.id == scorer.id
			break
		if own_goal and team >= 0:
			helper_age = float(engine.clock) - float((engine.ball.last_touch_time_by_team as Array)[team])
		else:
			helper_age = float(engine.clock) - float(engine.ball.assist_time)
	return {
		"scoring": team, "conceding": conceding,
		"own_goal": own_goal, "penalty": bool(goal.get("penalty", false)),
		"last_touch_team": int(scorer.team) if scorer != null else -1,
		"last_touch_fair": fair_touch,
		"last_touch_keeper": scorer != null and bool(scorer.is_gk),
		"scorer_team": int(scorer.team) if scorer != null else -1,
		"helper_team": helper_team, "helper_age": helper_age,
		"helper_is_scorer": helper_is_scorer,
		"taker_id": int(engine.penalty_live_taker_id),
		"last_touch_id": int(engine.ball.last_touch_id),
		"home": int(engine.score[0]), "away": int(engine.score[1]),
		"phase": str(engine.phase),
	}


static func step_facts(step: Dictionary, home: int, away: int) -> Dictionary:
	if not bool(step.get("goal", false)):
		return {}
	var conceding := int(step.get("goal_conceded_by", -1))
	return {
		"scoring": 1 - conceding, "conceding": conceding,
		"own_goal": bool(step.get("own_goal", false)),
		"penalty": bool(step.get("penalty", false)),
		"last_touch_team": int(step.get("last_touch_team", -1)),
		"last_touch_fair": bool(step.get("last_touch_fair", true)),
		"last_touch_keeper": bool(step.get("last_touch_keeper", false)),
		"scorer_team": int(step.get("scorer_team", 1 - conceding)),
		"helper_team": int(step.get("helper_team", -1)),
		"helper_age": float(step.get("helper_age", 0.0)),
		"helper_is_scorer": bool(step.get("helper_is_scorer", false)),
		"taker_id": int(step.get("taker_id", -1)),
		"last_touch_id": int(step.get("last_touch_id", -1)),
		"home": home, "away": away, "phase": "goal",
	}


static func credit(facts: Dictionary, prev: Dictionary) -> Array:
	if facts.is_empty():
		return []
	var found: Array = []
	var scoring := int(facts.get("scoring", -1))
	var conceding := int(facts.get("conceding", -1))
	if scoring < 0 or scoring > 1 or conceding != 1 - scoring:
		return [MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
			"a goal does not name two opposite sides")]
	var own_goal := bool(facts.get("own_goal", false))
	if not bool(facts.get("last_touch_fair", true)):
		found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
			"a touch from an illegal contest became a fair goal touch"))
	if own_goal != (int(facts.get("last_touch_team", -1)) == conceding):
		found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
			"the own-goal flag does not follow the last touch"))
	if own_goal and int(facts.get("scorer_team", -1)) != conceding:
		found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
			"an own goal names a scorer on the side that gained it"))
	if str(facts.get("phase", "")) != "goal":
		found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT, "a goal did not stop play"))
	var helper := int(facts.get("helper_team", -1))
	if helper >= 0:
		if helper != scoring:
			found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
				"a goal helper belongs to the side that did not score"))
		if bool(facts.get("helper_is_scorer", false)):
			found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
				"the goal helper is the scorer"))
		if float(facts.get("helper_age", 0.0)) >= ASSIST_WINDOW:
			found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
				"the goal helper is outside the window"))
	if not prev.is_empty() and facts.has("home") and facts.has("away"):
		var before_home := int(prev.get("home", 0))
		var before_away := int(prev.get("away", 0))
		var gained := int(facts["home"]) - before_home if scoring == 0 else int(facts["away"]) - before_away
		var other := int(facts["away"]) - before_away if scoring == 0 else int(facts["home"]) - before_home
		if gained != 1 or other != 0:
			found.append(MatchPhaseConstraints.breach(ID_GOAL_CREDIT,
				"a goal did not move the score by one on the scoring side"))
	return found


static func penalty(facts: Dictionary, prev: Dictionary) -> Array:
	if facts.is_empty() or not bool(facts.get("penalty", false)):
		return []
	var found: Array = []
	if bool(facts.get("own_goal", false)):
		found.append(MatchPhaseConstraints.breach(ID_PENALTY_GOAL,
			"a goal is both a penalty and an own goal"))
	if int(facts.get("scorer_team", -1)) != int(facts.get("scoring", -1)):
		found.append(MatchPhaseConstraints.breach(ID_PENALTY_GOAL,
			"a penalty goal names a player off the scoring side"))
	if int(facts.get("last_touch_id", -1)) != int(facts.get("taker_id", -2)):
		found.append(MatchPhaseConstraints.breach(ID_PENALTY_GOAL,
			"a penalty goal is not the taker's"))
	if int(facts.get("helper_team", -1)) >= 0:
		found.append(MatchPhaseConstraints.breach(ID_PENALTY_GOAL,
			"a penalty goal carries a helper"))
	return found
