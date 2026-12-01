class_name MatchPhaseConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["kickoff", "restart", "goal", "half_time", "et_break", "full_time",
	"shootout", "play", "tick", "abandoned"]

const DOMAIN := "match-phase"
const FIELD_L := 105.0
const FIELD_W := 68.0
const FIELD_CENTER := Vector2(52.5, 34.0)
const PENALTY_D := 11.0
const SIX_YARD_X := 5.5

const RESTART_KINDS := ["kickoff", "throw_in", "corner", "goal_kick", "free_kick", "penalty"]

const ID_TRANSITION := "C-PHASE-01"
const ID_GOAL := "C-PHASE-02"
const ID_GATE := "C-PHASE-03"
const ID_RESTART := "C-PHASE-04"
const ID_SCORE := "C-PHASE-05"
const ID_SENDOFF := "C-PHASE-06"
const ID_FLOOR := "C-PHASE-12"
const ID_AWARD := "C-PHASE-13"

static var enabled := false:
	set(value):
		enabled = value
		MatchPhaseOffside.enabled = value
static var assert_on_breach := false
static var _log: Array = []


static func audit(scope: String, engine: MatchEngine) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var prev: Dictionary = engine.phase_audit
	var found: Array = []
	found.append_array(_transition(prev, str(engine.phase)))
	found.append_array(_goal_once(scope, prev, int(engine.score[0]), int(engine.score[1])))
	found.append_array(_gate(scope, prev, str(engine.phase), int(engine.half),
		int(engine.score[0]), int(engine.score[1]), bool(engine.requires_winner),
		bool(engine.extra_time_allowed), bool(engine.finished)))
	found.append_array(_goal_kickoff(scope, str(engine.phase), prev,
		int(engine.kickoff_team)))
	var restart_team := int(engine.restart.get("team", -1)) if scope == "restart" else -1
	found.append_array(_possession_after(restart_team, int(engine.possession_team)))
	found.append_array(_restart(scope, engine))
	found.append_array(_score(engine))
	found.append_array(_sendoff(prev, engine))
	var counts: Array = engine.on_pitch_counts()
	found.append_array(_floor_check(counts, bool(engine.abandoned), str(engine.phase)))
	if bool(engine.abandoned):
		found.append_array(_award_check(counts, engine.abandon_live.duplicate(),
			[int(engine.score[0]), int(engine.score[1])], str(engine.abandon_reason), true))
	_remember(scope, prev, engine)
	return _finish(scope, found)


static func _transition(prev: Dictionary, to: String) -> Array:
	if prev.is_empty():
		return []
	var from := str(prev.get("phase", ""))
	if from == to or _legal(from, to):
		return []
	return [breach(ID_TRANSITION, "an illegal phase transition %s -> %s" % [from, to])]


static func _legal(from: String, to: String) -> bool:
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

static func _goal_once(scope: String, prev: Dictionary, home: int, away: int) -> Array:
	if scope != "goal" or prev.is_empty():
		return []
	var before := int(prev.get("home", 0)) + int(prev.get("away", 0))
	var now := home + away
	if now == before + 1:
		return []
	return [breach(ID_GOAL, "a goal event moved the score by %d, not 1" % [now - before])]


static func _gate(scope: String, prev: Dictionary, phase: String, half: int, home: int,
		away: int, requires_winner: bool, extra_time_allowed: bool, finished: bool) -> Array:
	var found: Array = []
	if scope == "shootout":
		if not requires_winner:
			found.append(breach(ID_GATE, "a shootout began without a required winner"))
		if home != away:
			found.append(breach(ID_GATE, "a shootout began at %d-%d, not level" % [home, away]))
	if scope == "kickoff":
		var before_half := int(prev.get("half", half))
		if half == 2 and before_half == 1 and str(prev.get("phase", "")) != "half_time":
			found.append(breach(ID_GATE, "the second half began outside half-time"))
		if half >= 3 and before_half < 3:
			if not requires_winner:
				found.append(breach(ID_GATE, "extra time began without a required winner"))
			if not extra_time_allowed:
				found.append(breach(ID_GATE, "extra time began in a round that forbids it"))
			if home != away:
				found.append(breach(ID_GATE, "extra time began at %d-%d, not level" % [home, away]))
	if scope == "full_time" and phase == "full_time" and not finished:
		found.append(breach(ID_GATE, "full time was recorded before the match finished"))
	if scope == "half_time" and half != 1:
		found.append(breach(ID_GATE, "half-time closed half %d, not the first" % half))
	if scope == "et_break" and half != 2 and half != 3:
		found.append(breach(ID_GATE, "the extra-time break closed half %d" % half))
	if scope == "shootout" and half != 2 and half != 4:
		found.append(breach(ID_GATE, "a shootout opened in half %d" % half))
	return found


static func _goal_kickoff(scope: String, phase: String, prev: Dictionary,
		kickoff_team: int) -> Array:
	if str(prev.get("phase", "")) != "goal":
		return []
	if scope != "kickoff":
		return [breach(ID_GOAL, "the event after a goal was a %s, not a kickoff" % phase)]
	var conceded := int(prev.get("goal_conceded_by", -1))
	if conceded < 0 or kickoff_team == conceded:
		return []
	return [breach(ID_GOAL, "the kickoff after a goal went to side %d, not the conceding side %d"
		% [kickoff_team, conceded])]


static func _possession_after(restart_team: int, owner: int) -> Array:
	if restart_team < 0 or owner < 0 or owner == restart_team:
		return []
	return [breach(ID_RESTART, "the restart went to side %d but possession went to side %d"
		% [restart_team, owner])]


static func _restart(scope: String, engine: MatchEngine) -> Array:
	if scope != "restart":
		return []
	var restart: Dictionary = engine.restart
	return _restart_checks(str(restart.get("type", "")), int(restart.get("team", -1)),
		restart.get("pos", Vector2.ZERO), int(engine.ball.last_touch_team))


static func _restart_checks(kind: String, team: int, pos: Vector2, last_touch: int) -> Array:
	var found: Array = []
	if not RESTART_KINDS.has(kind):
		found.append(breach(ID_RESTART, "restart kind %s is not one of the six" % kind))
	if team != 0 and team != 1:
		found.append(breach(ID_RESTART, "restart team %d is not a side" % team))
	match kind:
		"throw_in":
			if absf(pos.y) > 0.01 and absf(pos.y - FIELD_W) > 0.01:
				found.append(breach(ID_RESTART, "a throw-in was not on a touchline"))
			if last_touch >= 0 and team != 1 - last_touch:
				found.append(breach(ID_RESTART, "a throw-in went to side %d, last touch side %d"
					% [team, last_touch]))
		"corner":
			if absf(pos.x) > 0.01 and absf(pos.x - FIELD_L) > 0.01:
				found.append(breach(ID_RESTART, "a corner was not on a goal line"))
			if absf(pos.y) > 0.01 and absf(pos.y - FIELD_W) > 0.01:
				found.append(breach(ID_RESTART, "a corner was not at a corner flag"))
			if last_touch >= 0 and team != 1 - last_touch:
				found.append(breach(ID_RESTART, "a corner went to side %d, last touch side %d"
					% [team, last_touch]))
		"goal_kick":
			if absf(pos.x - SIX_YARD_X) > 0.01 and absf(pos.x - (FIELD_L - SIX_YARD_X)) > 0.01:
				found.append(breach(ID_RESTART, "a goal kick was not in the six-yard box"))
			if absf(pos.y - FIELD_W * 0.5) > 0.01:
				found.append(breach(ID_RESTART, "a goal kick was not central"))
			if last_touch >= 0 and team != 1 - last_touch:
				found.append(breach(ID_RESTART, "a goal kick went to side %d, last touch side %d"
					% [team, last_touch]))
		"penalty":
			if absf(pos.x - PENALTY_D) > 0.01 and absf(pos.x - (FIELD_L - PENALTY_D)) > 0.01:
				found.append(breach(ID_RESTART, "a penalty was not on the spot"))
			if absf(pos.y - FIELD_W * 0.5) > 0.01:
				found.append(breach(ID_RESTART, "a penalty was not central"))
		"kickoff":
			if pos.distance_to(FIELD_CENTER) > 0.01:
				found.append(breach(ID_RESTART, "a kickoff was not at the centre"))
	return found


static func _score(engine: MatchEngine) -> Array:
	if bool(engine.abandoned):
		return []
	return _score_checks(int(engine.score[0]), int(engine.score[1]),
		int(engine.stats[0]["goals"]), int(engine.stats[1]["goals"]), engine.goal_sheet.size())


static func _score_checks(home: int, away: int, goals_home: int, goals_away: int,
		sheet: int) -> Array:
	var found: Array = []
	if goals_home != home:
		found.append(breach(ID_SCORE, "side 0 scored %d goals but the score reads %d"
			% [goals_home, home]))
	if goals_away != away:
		found.append(breach(ID_SCORE, "side 1 scored %d goals but the score reads %d"
			% [goals_away, away]))
	if sheet != home + away:
		found.append(breach(ID_SCORE, "the goal sheet holds %d events but the score totals %d"
			% [sheet, home + away]))
	return found


static func _sendoff(prev: Dictionary, engine: MatchEngine) -> Array:
	var sent: Array = []
	for p in engine.players:
		if bool(p.sent_off):
			sent.append(int(p.id))
	return _sendoff_checks(prev.get("sent_off", []), sent, int(engine.ball.owner_id))

static func _sendoff_checks(prev_off: Array, current_off: Array, ball_owner: int) -> Array:
	var found: Array = []
	for raw in prev_off:
		if not current_off.has(int(raw)):
			found.append(breach(ID_SENDOFF, "a sent-off player (%d) returned to the match" % int(raw)))
	for raw in current_off:
		if int(raw) == ball_owner:
			found.append(breach(ID_SENDOFF, "a sent-off player (%d) held the ball" % int(raw)))
	return found


static func _floor_check(on_pitch: Array, abandoned: bool, phase: String) -> Array:
	var short: bool = MatchFloor.any_short(int(on_pitch[0]), int(on_pitch[1]))
	if short and not abandoned:
		return [breach(ID_FLOOR, "a side is short of seven (%d v %d) but the match plays on"
			% [int(on_pitch[0]), int(on_pitch[1])])]
	if abandoned and phase != "full_time":
		return [breach(ID_FLOOR, "an abandoned match sits in phase %s" % phase)]
	return []


static func _award_check(counts: Array, live: Array, final: Array, reason: String,
		abandoned: bool) -> Array:
	if not abandoned or reason == MatchFloor.REASON_BOTH:
		return []
	var offender := MatchFloor.offender(counts)
	if offender < 0:
		return []
	var expected := MatchFloor.award(live, offender)
	if int(final[0]) != int(expected[0]) or int(final[1]) != int(expected[1]):
		return [breach(ID_AWARD, "an abandoned %d-%d was written %d-%d"
			% [int(live[0]), int(live[1]), int(final[0]), int(final[1])])]
	return []


static func replay(steps: Array) -> Dictionary:
	var found: Array = []
	var prev: Dictionary = {}
	for raw in steps:
		if not raw is Dictionary:
			continue
		var step: Dictionary = raw
		var phase := str(step.get("phase", ""))
		var half := int(step.get("half", 1))
		var score: Array = step.get("score", [0, 0])
		var home := int(score[0])
		var away := int(score[1])
		var scope := str(step.get("scope", _scope_for(phase)))
		found.append_array(_transition(prev, phase))
		if bool(step.get("goal", false)):
			found.append_array(_goal_once("goal", prev, home, away))
		found.append_array(_gate(scope, prev, phase, half, home, away,
			bool(step.get("requires_winner", false)),
			bool(step.get("extra_time_allowed", true)), bool(step.get("finished", true))))
		found.append_array(_goal_kickoff(scope, phase, prev,
			int(step.get("kickoff_team", -1))))
		if phase == "restart":
			var restart: Dictionary = step.get("restart", {})
			found.append_array(_restart_checks(str(restart.get("type", "")),
				int(restart.get("team", -1)), restart.get("pos", FIELD_CENTER),
				int(restart.get("last_touch", -1))))
			found.append_array(_possession_after(int(restart.get("team", -1)),
				int(step.get("possession_team", restart.get("team", -1)))))
		found.append_array(_score_checks(home, away, int(step.get("goals_home", home)),
			int(step.get("goals_away", away)), int(step.get("goal_sheet", home + away))))
		var current_off: Array = step.get("sent_off", [])
		found.append_array(_sendoff_checks(prev.get("sent_off", []), current_off,
			int(step.get("ball_owner", -2))))
		if step.has("on_pitch"):
			found.append_array(_floor_check(step["on_pitch"], bool(step.get("abandoned", false)),
				phase))
		if step.has("abandon_reason"):
			found.append_array(_award_check(step.get("on_pitch", [11, 11]),
				step.get("abandon_live", [0, 0]), [home, away],
				str(step["abandon_reason"]), bool(step.get("abandoned", false))))
		var conceded := int(step.get("goal_conceded_by", prev.get("goal_conceded_by", -1)))
		if phase == "goal":
			conceded = int(step.get("goal_conceded_by", -1))
		prev = {"phase": phase, "half": half, "home": home, "away": away,
			"goal_conceded_by": conceded, "sent_off": current_off.duplicate()}
	var unique := ConstraintBreaches.unique(found)
	return {"ok": unique.is_empty(), "breaches": unique, "count": unique.size()}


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
	var sent: Array = []
	for p in engine.players:
		if bool(p.sent_off):
			sent.append(int(p.id))
	snap["sent_off"] = sent
	engine.phase_audit = snap


static func checked_ids() -> Array:
	return [ID_TRANSITION, ID_GOAL, ID_GATE, ID_RESTART, ID_SCORE, ID_SENDOFF, ID_FLOOR,
		ID_AWARD,
		MatchPhaseOffside.ID_POSITION, MatchPhaseOffside.ID_INVOLVEMENT,
		MatchPhaseOffside.ID_RESET, MatchPhaseOffside.ID_RESTART,
		MatchPhaseOffside.ID_ONE_WHISTLE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_phase")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match phase constraint breach: %s" % JSON.stringify(unique[0]))
	var counts := registry_counts()
	return ConstraintRegistry.report(scope, unique, counts)


static func _record(found: Array) -> void:
	_log = ConstraintRegistry.merge(_log, found)
