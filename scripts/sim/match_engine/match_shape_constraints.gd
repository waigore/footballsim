class_name MatchShapeConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["shape"]
const DOMAIN := "match_shape"

const ID_LINE := MatchShapeBreaches.ID_LINE
const ID_PRESS := MatchShapeBreaches.ID_PRESS
const ID_COVER := MatchShapeBreaches.ID_COVER
const ID_FLAT := MatchShapeBreaches.ID_FLAT
const ID_GOALSIDE := MatchShapeBreaches.ID_GOALSIDE

const LINE_SAMPLES := [0.25, 0.5, 0.75]

static var enabled := false
static var assert_on_breach := false
static var _log: Array = []


static func audit(engine: MatchEngine, scope: String) -> Dictionary:
	if not enabled:
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	if not SCOPES.has(scope):
		return {"ok": false, "reason": "unknown_scope", "scope": scope}
	var pass_tick := -1
	if engine.shape_pass is Dictionary:
		pass_tick = int((engine.shape_pass as Dictionary).get("tick", -1))
	if pass_tick != int(engine.sim_tick):
		return {"ok": true, "skipped": true, "scope": scope, "breaches": [], "count": 0,
			"checked": 0, "deferred": 0, "total": 0}
	return _finish(scope, check(record(engine)))


static func record(engine: MatchEngine) -> Dictionary:
	var pairs: Array = []
	for line in LINE_SAMPLES:
		var style := {"line": float(line), "press": 0.5, "press_trigger": "standard"}
		pairs.append([float(line), MatchAIBlock.held_depth(style, MatchShapeBreaches.HALF_WAY)])
	var teams: Dictionary = {}
	for t in range(2):
		teams[t] = _team_record(engine, t)
	return {"line_pairs": pairs, "teams": teams}


static func _team_record(engine: MatchEngine, t: int) -> Dictionary:
	var pass_state: Dictionary = {}
	var plans: Dictionary = {}
	var in_box := {}
	var held := {}
	if engine.shape_pass is Dictionary:
		pass_state = (engine.shape_pass as Dictionary).get("teams", {}).get(t, {})
		plans = (engine.shape_pass as Dictionary).get("plans", {})
		in_box = (engine.shape_pass as Dictionary).get("in_box", {})
		held = (engine.shape_pass as Dictionary).get("held", {})
	var plan: Dictionary = plans.get(t, {})
	if plan.is_empty():
		plan = MatchAIBlock.plan(engine, t)
	var box_now: bool = bool(in_box.get(t, plan.get("in_box", false)))
	var held_now: float = float(held.get(t, plan.get("held", 0.0)))
	var budget_now: int = clampi(int(plan.get("budget", 1)), 1, MatchShapeBreaches.PRESS_LIMIT)
	var shading_now: bool = bool(pass_state.get("shading", false))
	var bodies: Array = []
	for p in engine.players:
		if p.team != t or p.is_gk:
			continue
		bodies.append({
			"id": int(p.id), "role": str(p.role), "state": str(p.state),
			"target": p.target, "depth": engine.attacking_x(t, p.target),
		})
	var ball_pos: Vector2 = engine.ball.pos
	var own: Vector2 = engine.own_goal_pos(t)
	var axis: Vector2 = own - ball_pos
	if axis.length() < 0.1:
		axis = Vector2(float(engine.attacking_dir(t)), 0.0)
	var cover: Vector2 = pass_state.get("cover_pos", ball_pos)
	var pressers: Array = pass_state.get("pressers", [])
	var t_attacking: bool = int(engine.possession_team) == t
	if t_attacking or box_now:
		pressers = []
	return {
		"held": held_now,
		"ball_depth": float(plan.get("ball_depth", 0.0)),
		"in_box": box_now,
		"budget": budget_now,
		"shading": shading_now,
		"owned": engine.ball_owner() != null,
		"attacking": t_attacking,
		"pressers": pressers.duplicate(),
		"cover": int(pass_state.get("cover", -1)),
		"cover_pos": cover,
		"ball_pos": ball_pos,
		"carrier_pos": ball_pos if engine.ball_owner() == null \
			else engine.ball_owner().pos,
		"axis": axis.normalized(),
		"bodies": bodies,
	}


static func check(rec: Dictionary) -> Array:
	var found: Array = MatchShapeBreaches.line_breaches(rec.get("line_pairs", []))
	var teams: Dictionary = rec.get("teams", {})
	for t in teams.keys():
		found.append_array(MatchShapeBreaches.team(teams[t]))
	return found


static func audit_record(rec: Dictionary) -> Dictionary:
	return _finish("shape", check(rec))


static func publish_held(line: float) -> float:
	return MatchShapeBreaches.publish_held(line)


static func line_breaches(pairs: Array) -> Array:
	return MatchShapeBreaches.line_breaches(pairs)


static func from_overrides(overrides: Dictionary) -> Dictionary:
	return MatchShapeOverrides.build(overrides)


static func checked_ids() -> Array:
	return [ID_LINE, ID_PRESS, ID_COVER, ID_FLAT, ID_GOALSIDE]


static func registry_counts() -> Dictionary:
	return ConstraintRegistry.counts("match_shape")


static func breaches() -> Array:
	return _log.duplicate(true)


static func clear() -> void:
	_log.clear()


static func _finish(scope: String, found: Array) -> Dictionary:
	var unique := ConstraintBreaches.unique(found)
	if not unique.is_empty():
		_record(unique)
		if assert_on_breach and OS.is_debug_build():
			assert(false, "match shape constraint breach: %s" % JSON.stringify(unique[0]))
	return ConstraintRegistry.report(scope, unique, registry_counts())


static func _record(found: Array) -> void:
	_log = ConstraintRegistry.merge(_log, found)
