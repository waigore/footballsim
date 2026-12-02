class_name MatchClockConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["award", "penalty", "period_end", "tick"]

const ID_PENDING := "C-CLOCK-01"
const ID_LIMIT := "C-CLOCK-02"
const ID_COMPLETION := "C-CLOCK-03"
const ID_DOUBLE := "C-CLOCK-04"

const COMPLETIONS := ["stopped", "out", "touch", "goal"]
const END_PHASES := ["half_time", "full_time", "et_break", "shootout"]

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func state_of(engine: MatchEngine) -> Dictionary:
	return {
		"half": int(engine.half),
		"clock": float(engine.clock),
		"limit": engine._period_limit(),
		"added": engine._period_added(),
		"phase": str(engine.phase),
		"awarded": bool(engine.penalty_awarded_period),
		"taken": bool(engine.penalty_taken_period),
		"extension": bool(engine.period_extension),
		"extension_added": float(engine.period_extension_added),
		"end_kick": bool(engine.end_of_period_kick),
		"completion": str(engine.period_completion),
		"goal_by_taker": bool(engine.period_goal_by_taker),
		"kickoff_after": bool(engine.kickoff_after_period_goal),
		"second_touch": bool(engine.taker_second_touch),
	}


static func check(state: Dictionary) -> Array:
	var s := _normalized(state)
	var found: Array = []
	found.append_array(_pending(s))
	found.append_array(_limit(s))
	found.append_array(_completion(s))
	found.append_array(_double(s))
	return found


static func _normalized(state: Dictionary) -> Dictionary:
	return {
		"half": int(state.get("half", 1)),
		"clock": _num(state.get("clock", 0.0)),
		"limit": _num(state.get("limit", 0.0)),
		"added": _num(state.get("added", 0.0)),
		"phase": str(state.get("phase", "")),
		"awarded": _flag(state, "awarded", "awarded"),
		"taken": _flag(state, "taken", "taken"),
		"extension": _flag(state, "extension", "extension"),
		"extension_added": _num(_pick(state, "extension_added", "extensionAdded", 0.0)),
		"end_kick": _flag(state, "end_kick", "endKick"),
		"completion": str(_pick(state, "completion", "completion", "")),
		"goal_by_taker": _flag(state, "goal_by_taker", "goalByTaker"),
		"kickoff_after": _flag(state, "kickoff_after", "kickoffAfter"),
		"second_touch": _flag(state, "second_touch", "secondTouch"),
	}


static func _num(raw: Variant) -> float:
	if raw is float or raw is int:
		return float(raw)
	return 0.0


static func _pick(state: Dictionary, snake: String, camel: String, fallback: Variant) -> Variant:
	if state.has(snake):
		return state[snake]
	if state.has(camel):
		return state[camel]
	return fallback


static func _flag(state: Dictionary, snake: String, camel: String) -> bool:
	var raw: Variant = _pick(state, snake, camel, false)
	if raw is bool:
		return raw
	return str(raw) == "true" or raw == 1


static func _pending(state: Dictionary) -> Array:
	var phase := str(state.get("phase", ""))
	if not END_PHASES.has(phase):
		return []
	var found: Array = []
	if bool(state.get("end_kick", false)):
		found.append(breach(ID_PENDING,
			"the period ended at %s while its penalty was still pending" % phase))
	if bool(state.get("awarded", false)) and not bool(state.get("taken", false)):
		found.append(breach(ID_PENDING, "a penalty was awarded in the period but never taken"))
	return found


static func _limit(state: Dictionary) -> Array:
	if not bool(state.get("extension", false)):
		return []
	var found: Array = []
	if float(state.get("clock", 0.0)) + 0.0001 < float(state.get("limit", 0.0)):
		found.append(breach(ID_LIMIT, "an extended period ended before its limit"))
	if absf(float(state.get("added", 0.0))
			- float(state.get("extension_added", state.get("added", 0.0)))) > 0.0001:
		found.append(breach(ID_LIMIT, "the extension changed the added-time board"))
	return found


static func _completion(state: Dictionary) -> Array:
	if not END_PHASES.has(str(state.get("phase", ""))):
		return []
	if not bool(state.get("taken", false)):
		return []
	var found: Array = []
	var completion := str(state.get("completion", ""))
	if not COMPLETIONS.has(completion):
		found.append(breach(ID_COMPLETION,
			"the end-of-period kick ended with '%s', not a lawful completion" % completion))
	if completion != "goal" and bool(state.get("goal_by_taker", false)):
		found.append(breach(ID_COMPLETION,
			"a rebound follow-up goal was credited after a %s completion" % completion))
	if completion == "goal" and bool(state.get("kickoff_after", false)):
		found.append(breach(ID_COMPLETION,
			"a kick-off followed the goal from the end-of-period penalty"))
	return found


static func _double(state: Dictionary) -> Array:
	if not bool(state.get("second_touch", false)):
		return []
	if bool(state.get("goal_by_taker", false)):
		return [breach(ID_DOUBLE, "a goal was credited to the taker from his own second touch")]
	return []


static func audit(scope: String, engine: MatchEngine) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	return _finish(scope, check(state_of(engine)))


static func replay(steps: Array) -> Dictionary:
	var found: Array = []
	for raw in steps:
		if raw is Dictionary:
			found.append_array(check(raw))
	return _finish("tick", found)


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_clock")


static func checked_ids() -> Array:
	return [ID_PENDING, ID_LIMIT, ID_COMPLETION, ID_DOUBLE]


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match clock constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())


static func _record(found: Array) -> void:
	_log = ConstraintRegistry.merge(_log, found)
