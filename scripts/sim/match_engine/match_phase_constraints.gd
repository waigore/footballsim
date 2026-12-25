class_name MatchPhaseConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["kickoff", "restart", "goal", "goal_net", "half_time", "et_break",
	"full_time", "shootout", "play", "kick", "tick", "abandoned", "out", "goal_line",
	"woodwork", "claim", "decide", "eight", "hold", "release", "contest"]

const DOMAIN := "match-phase"

const ID_TRANSITION := "C-PHASE-01"
const ID_GOAL := "C-PHASE-02"
const ID_GATE := "C-PHASE-03"
const ID_RESTART := "C-PHASE-04"
const ID_SCORE := "C-PHASE-05"
const ID_SENDOFF := "C-PHASE-06"
const ID_FLOOR := "C-PHASE-12"
const ID_AWARD := "C-PHASE-13"
const ID_GOAL_CREDIT := MatchPhaseGoalChecks.ID_GOAL_CREDIT
const ID_PENALTY_GOAL := MatchPhaseGoalChecks.ID_PENALTY_GOAL
const ID_STANDOFF := "C-PHASE-16"
const ID_TAKER := MatchRestartChecks.ID_TAKER
const ID_RING := MatchRestartChecks.ID_RING
const ID_KICK := MatchRestartChecks.ID_KICK
const ID_WAIT := MatchRestartChecks.ID_WAIT
const ID_HOLD := MatchRestartChecks.ID_HOLD
const ID_BOX := MatchRestartChecks.ID_BOX
const ID_TEAM_STANDOFF := MatchRestartChecks.ID_TEAM_STANDOFF
const ID_OUT := MatchPhaseOutConstraints.ID_OUT
const ID_COAST := MatchPhaseOutConstraints.ID_COAST
const ID_OUT_SNAP := MatchPhaseOutConstraints.ID_OUT_SNAP
const ID_OUT_KIND := MatchPhaseOutConstraints.ID_OUT_KIND
const ID_OUT_SPOT := MatchPhaseOutConstraints.ID_OUT_SPOT
const ID_PLACE := MatchPhaseOutConstraints.ID_PLACE
const ID_GOAL_NET := "C-PHASE-37"
const ID_OUT_END := MatchPhaseOutConstraints.ID_OUT_END
const ID_WOODWORK := MatchPhaseGoalLineChecks.ID_WOODWORK

static var enabled := false:
	set(value):
		enabled = value
		MatchPhaseOffside.enabled = value
		MatchKeeperChecks.enabled = value
static var assert_on_breach := false


static func audit(scope: String, engine: MatchEngine) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	if scope == "goal_net":
		return finish_log(DOMAIN, scope, _goal_net_checks(engine), assert_on_breach)
	if scope == "goal_line":
		return finish_log(DOMAIN, scope,
			MatchPhaseGoalLineChecks.verdict_checks(engine.goal_line_audit), assert_on_breach)
	if scope == "woodwork":
		return finish_log(DOMAIN, scope,
			MatchPhaseGoalLineChecks.woodwork_checks(engine.woodwork_audit), assert_on_breach)
	var prev: Dictionary = engine.phase_audit
	var found: Array = []
	found.append_array(MatchPhaseGates.transition(prev, str(engine.phase)))
	found.append_array(MatchPhaseGates.goal_once(scope, prev, int(engine.score[0]),
		int(engine.score[1])))
	if scope == "goal":
		found.append_array(_goal_checks(engine, prev))
		found.append_array(_goal_net_checks(engine))
	found.append_array(MatchPhaseGates.gate(scope, prev, str(engine.phase), int(engine.half),
		int(engine.score[0]), int(engine.score[1]), bool(engine.requires_winner),
		bool(engine.extra_time_allowed), bool(engine.finished)))
	found.append_array(MatchPhaseGates.goal_kickoff(scope, str(engine.phase), prev,
		int(engine.kickoff_team)))
	var restart_team := int(engine.restart.get("team", -1)) if scope == "restart" else -1
	found.append_array(MatchPhaseGates.possession_after(restart_team, int(engine.possession_team)))
	found.append_array(MatchPhaseRestartChecks.audit(scope, engine))
	if scope == "kick":
		found.append_array(MatchRestartChecks.kick_checks(str(engine.restart.get("type", "")),
			engine.restart))
	if scope == "out":
		found.append_array(MatchPhaseOutConstraints.live(engine))
	found.append_array(MatchPhaseGates.score(engine))
	found.append_array(_end_checks(engine, prev))
	_remember(scope, prev, engine)
	return finish_log(DOMAIN, scope, found, assert_on_breach)


static func replay(steps: Array) -> Dictionary:
	var found: Array = []
	var prev: Dictionary = {}
	for raw in steps:
		if not raw is Dictionary:
			continue
		var step: Dictionary = raw
		found.append_array(_replay_step(step, prev))
		prev = _next_prev(step, prev)
	var unique := ConstraintBreaches.unique(found)
	return {"ok": unique.is_empty(), "breaches": unique, "count": unique.size()}


static func checked_ids() -> Array:
	var ids: Array = [ID_TRANSITION, ID_GOAL, ID_GATE, ID_RESTART, ID_SCORE, ID_SENDOFF,
		ID_FLOOR, ID_AWARD, ID_GOAL_CREDIT, ID_PENALTY_GOAL, ID_STANDOFF, ID_TAKER, ID_RING,
		ID_KICK, ID_WAIT, ID_HOLD, ID_BOX, ID_TEAM_STANDOFF]
	ids.append_array(MatchKeeperChecks.checked_ids())
	ids.append_array([MatchPhaseOutConstraints.ID_OUT, MatchPhaseOutConstraints.ID_COAST,
		MatchPhaseOutConstraints.ID_OUT_SNAP, MatchPhaseOutConstraints.ID_OUT_KIND,
		MatchPhaseOutConstraints.ID_OUT_SPOT, MatchPhaseOutConstraints.ID_PLACE,
		MatchPhaseOutConstraints.ID_OUT_END,
		MatchPhaseGoalLineChecks.ID_WOODWORK, MatchPhaseOffside.ID_POSITION,
		MatchPhaseOffside.ID_INVOLVEMENT, MatchPhaseOffside.ID_RESET,
		MatchPhaseOffside.ID_RESTART, MatchPhaseOffside.ID_ONE_WHISTLE, ID_GOAL_NET])
	return ids


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_phase")


static func breaches() -> Array:
	return log_of(DOMAIN)


static func clear() -> void:
	clear_log(DOMAIN)


static func _goal_checks(engine: MatchEngine, prev: Dictionary) -> Array:
	var goal_facts := MatchPhaseGoalChecks.engine_facts(engine)
	var found: Array = MatchPhaseGoalChecks.credit(goal_facts, prev)
	found.append_array(MatchPhaseGoalChecks.penalty(goal_facts, prev))
	return found


static func _goal_net_checks(engine: MatchEngine) -> Array:
	var found: Array = []
	if str(engine.phase) != "goal":
		found.append(breach(ID_GOAL_NET, "the goal net audit ran outside the goal phase"))
		return found
	var frame: Dictionary = engine.goal_net_frame()
	var goal_line := float(frame["line"])
	var out_dir := float(frame["out"])
	var pos: Vector2 = engine.ball.pos
	var vel: Vector2 = engine.ball.vel
	var max_depth: float = MatchPitchSheet.GOAL_D - MatchPitchSheet.GOAL_NET_INSET
	var half_width: float = MatchPitchSheet.GOAL_W * 0.5 - MatchPitchSheet.GOAL_NET_INSET
	var center_y: float = MatchPitchSheet.W * 0.5
	var depth: float = (pos.x - goal_line) * out_dir
	var v_depth: float = vel.x * out_dir
	var lateral: float = pos.y - center_y
	var pos_tol := 0.001
	var edge_tol := 0.000000001
	if absf(engine.ball.z) > pos_tol:
		found.append(breach(ID_GOAL_NET, "the ball left the turf at z=%.2f" % engine.ball.z))
	if depth < -pos_tol:
		found.append(breach(ID_GOAL_NET, "the ball exited the net at %.2f m" % depth))
	elif depth > max_depth + pos_tol:
		found.append(breach(ID_GOAL_NET,
			"the ball passed the back net at %.2f m" % depth))
	elif depth >= max_depth - edge_tol and v_depth > edge_tol:
		found.append(breach(ID_GOAL_NET, "the ball kept moving into the back net"))
	elif depth <= edge_tol and v_depth < -edge_tol:
		found.append(breach(ID_GOAL_NET, "the ball kept moving back onto the pitch"))
	if absf(lateral) > half_width + pos_tol:
		found.append(breach(ID_GOAL_NET,
			"the ball passed the side net at y=%.2f m" % pos.y))
	elif absf(lateral) >= half_width - edge_tol \
			and signf(lateral) * vel.y > edge_tol:
		found.append(breach(ID_GOAL_NET, "the ball kept moving into the side net"))
	return found


static func _end_checks(engine: MatchEngine, prev: Dictionary) -> Array:
	var found: Array = MatchPhaseEnd.sentoff(prev, engine)
	var counts: Array = engine.on_pitch_counts()
	found.append_array(MatchPhaseEnd.floor_check(counts, bool(engine.abandoned),
		str(engine.phase)))
	if bool(engine.abandoned):
		found.append_array(MatchPhaseEnd.award_check(counts, engine.abandon_live.duplicate(),
			[int(engine.score[0]), int(engine.score[1])], str(engine.abandon_reason), true))
	return found


static func _replay_step(step: Dictionary, prev: Dictionary) -> Array:
	var phase := str(step.get("phase", ""))
	var half := int(step.get("half", 1))
	var score: Array = step.get("score", [0, 0])
	var home := int(score[0])
	var away := int(score[1])
	var scope := str(step.get("scope", _scope_for(phase)))
	var found: Array = MatchPhaseGates.transition(prev, phase)
	if bool(step.get("goal", false)):
		found.append_array(MatchPhaseGates.goal_once("goal", prev, home, away))
		var facts := MatchPhaseGoalChecks.step_facts(step, home, away)
		found.append_array(MatchPhaseGoalChecks.credit(facts, prev))
		found.append_array(MatchPhaseGoalChecks.penalty(facts, prev))
	found.append_array(MatchPhaseGates.gate(scope, prev, phase, half, home, away,
		bool(step.get("requires_winner", false)),
		bool(step.get("extra_time_allowed", true)), bool(step.get("finished", true))))
	found.append_array(MatchPhaseGates.goal_kickoff(scope, phase, prev,
		int(step.get("kickoff_team", -1))))
	if phase == "restart":
		var restart: Dictionary = step.get("restart", {})
		found.append_array(MatchPhaseRestartChecks.step_checks(restart))
		found.append_array(MatchPhaseGates.possession_after(int(restart.get("team", -1)),
			int(step.get("possession_team", restart.get("team", -1)))))
	found.append_array(MatchPhaseGates.score_checks(home, away,
		int(step.get("goals_home", home)), int(step.get("goals_away", away)),
		int(step.get("goal_sheet", home + away))))
	found.append_array(MatchPhaseEnd.sentoff_checks(prev.get("sent_off", []),
		step.get("sent_off", []), int(step.get("ball_owner", -2))))
	if step.has("on_pitch"):
		found.append_array(MatchPhaseEnd.floor_check(step["on_pitch"],
			bool(step.get("abandoned", false)), phase))
	if step.has("abandon_reason"):
		found.append_array(MatchPhaseEnd.award_check(step.get("on_pitch", [11, 11]),
			step.get("abandon_live", [0, 0]), [home, away],
			str(step["abandon_reason"]), bool(step.get("abandoned", false))))
	return found


static func _next_prev(step: Dictionary, prev: Dictionary) -> Dictionary:
	var phase := str(step.get("phase", ""))
	var score: Array = step.get("score", [0, 0])
	var conceded := int(step.get("goal_conceded_by", prev.get("goal_conceded_by", -1)))
	if phase == "goal":
		conceded = int(step.get("goal_conceded_by", -1))
	return {"phase": phase, "half": int(step.get("half", 1)), "home": int(score[0]),
		"away": int(score[1]), "goal_conceded_by": conceded,
		"sent_off": Array(step.get("sent_off", [])).duplicate()}


static func _scope_for(phase: String) -> String:
	match phase:
		"kickoff", "restart", "goal", "half_time", "et_break", "full_time", "shootout":
			return phase
	return "tick"


static func _remember(scope: String, prev: Dictionary, engine: MatchEngine) -> void:
	var snap := {
		"phase": str(engine.phase),
		"half": int(engine.half),
		"home": int(engine.score[0]),
		"away": int(engine.score[1]),
		"goal_conceded_by": int(prev.get("goal_conceded_by", -1)),
		"sent_off": [],
	}
	if scope == "goal":
		snap["goal_conceded_by"] = int(engine.last_goal.get("conceded_by", -1))
		var facts := MatchPhaseGoalChecks.engine_facts(engine)
		for key in ["last_touch_team", "last_touch_keeper", "own_goal", "scorer_team",
				"helper_team", "helper_age", "penalty"]:
			if facts.has(key):
				snap[key] = facts[key]
	snap["sent_off"] = MatchPhaseEnd.sent_off_ids(engine)
	engine.phase_audit = snap
