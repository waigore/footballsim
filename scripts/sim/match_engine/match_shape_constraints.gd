class_name MatchShapeConstraints
extends ConstraintDomain


const DEFERRED := []
const SCOPES := ["shape"]
const DOMAIN := "match_shape"

const ID_LINE := "C-SHAPE-01"
const ID_PRESS := "C-SHAPE-02"
const ID_COVER := "C-SHAPE-03"
const ID_FLAT := "C-SHAPE-04"
const ID_GOALSIDE := "C-SHAPE-05"

const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const HALF_WAY := 52.5
const BOX_DEPTH := 16.5
const DEFENSIVE_THIRD := 35.0

const LINE_BASE := 8.0
const LINE_PER := 34.0
const LINE_MIN := 2.0
const LINE_MAX := 45.0
const LINE_STEP_MIN := 7.0
const LINE_STEP_MAX := 10.0
const LINE_TOLERANCE := 0.25
const PRESS_LIMIT := 2
const PRESS_RADIUS := 2.0
const COVER_MIN_BEHIND := 2.0
const COVER_MAX_BEHIND := 12.0
const COVER_AXIS_SLACK := 1.0
const COVER_CARRIER_CLEARANCE := 2.0
const FLAT_BAND := 3.0
const GOALSIDE_MIN := 3.0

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
		pairs.append([float(line), MatchAIDefence.held_depth(style, HALF_WAY)])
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
		plan = MatchAIDefence.plan(engine, t)
	var box_now: bool = bool(in_box.get(t, plan.get("in_box", false)))
	var held_now: float = float(held.get(t, plan.get("held", 0.0)))
	var budget_now: int = clampi(int(plan.get("budget", 1)), 1, PRESS_LIMIT)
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
	var found: Array = line_breaches(rec.get("line_pairs", []))
	var teams: Dictionary = rec.get("teams", {})
	for t in teams.keys():
		found.append_array(_team(teams[t]))
	return found


static func audit_record(rec: Dictionary) -> Dictionary:
	return _finish("shape", check(rec))


static func _team(body: Dictionary) -> Array:
	if bool(body.get("attacking", false)):
		return []
	var found: Array = []
	var in_box: bool = bool(body.get("in_box", false))
	var owned: bool = bool(body.get("owned", false))
	var held: float = float(body.get("held", 0.0))
	var ball_depth: float = float(body.get("ball_depth", 0.0))
	var budget: int = int(body.get("budget", 1))
	found.append_array(press_breaches(owned, in_box, _near_count(body), budget))
	found.append_array(cover_breaches(body))
	found.append_array(flat_breaches(_back_depths(body), held, in_box))
	found.append_array(goalside_breaches(in_box, ball_depth, held))
	return found


static func publish_held(line: float) -> float:
	return clampf(LINE_BASE + LINE_PER * line, LINE_MIN, LINE_MAX)


static func line_breaches(pairs: Array) -> Array:
	var found: Array = []
	var previous: Variant = null
	for raw in pairs:
		if not raw is Array or (raw as Array).size() < 2:
			continue
		var line: float = float((raw as Array)[0])
		var held: float = float((raw as Array)[1])
		var expected: float = publish_held(line)
		if absf(held - expected) > LINE_TOLERANCE:
			found.append(breach(ID_LINE, "line %.2f held %.2f m, the table says %.2f"
				% [line, held, expected]))
		if previous != null:
			var step: float = held - float(previous)
			if step < LINE_STEP_MIN or step > LINE_STEP_MAX:
				found.append(breach(ID_LINE, "a line step moved %.2f m, outside %.0f..%.0f"
					% [step, LINE_STEP_MIN, LINE_STEP_MAX]))
		previous = held
	return found


static func press_breaches(owned: bool, in_box: bool, near_count: int,
		budget: int = 1) -> Array:
	if not owned or in_box:
		return []
	var allowed: int = clampi(budget, 1, PRESS_LIMIT)
	if near_count > allowed:
		return [breach(ID_PRESS, "%d defenders targeted the carrier, not %d"
			% [near_count, allowed])]
	return []


static func cover_breaches(body: Dictionary) -> Array:
	if int(body.get("cover", -1)) < 0 or bool(body.get("in_box", false)):
		return []
	var ball: Vector2 = body.get("ball_pos", Vector2.ZERO)
	var axis: Vector2 = body.get("axis", Vector2.LEFT)
	var cover: Vector2 = body.get("cover_pos", ball)
	var carrier: Vector2 = body.get("carrier_pos", ball)
	var shading: bool = bool(body.get("shading", false))
	var offset: Vector2 = cover - ball
	var behind: float = offset.dot(axis)
	var lateral: float = absf(offset.dot(Vector2(-axis.y, axis.x)))
	var found: Array = []
	if not shading:
		if behind < COVER_MIN_BEHIND or behind > COVER_MAX_BEHIND:
			found.append(breach(ID_COVER, "the cover stood %.2f m behind the ball, not %.0f..%.0f"
				% [behind, COVER_MIN_BEHIND, COVER_MAX_BEHIND]))
		if lateral > COVER_AXIS_SLACK:
			found.append(breach(ID_COVER,
				"the cover stood %.2f m off the ball-to-goal line" % lateral))
	if cover.distance_to(carrier) < COVER_CARRIER_CLEARANCE:
		found.append(breach(ID_COVER, "the cover stood on the carrier's toes"))
	return found


static func flat_breaches(depths: Array, held: float, in_box: bool) -> Array:
	if in_box or depths.is_empty():
		return []
	var found: Array = []
	var low := 1.0e9
	var high := -1.0e9
	for raw in depths:
		var depth: float = float(raw)
		low = minf(low, depth)
		high = maxf(high, depth)
		if absf(depth - held) > FLAT_BAND:
			found.append(breach(ID_FLAT, "a back held %.2f m, %.2f m off the line"
				% [depth, absf(depth - held)]))
	if high - low > FLAT_BAND * 2.0:
		found.append(breach(ID_FLAT, "the back line spread %.2f m, wider than %.0f"
			% [high - low, FLAT_BAND * 2.0]))
	return found


static func goalside_breaches(in_box: bool, ball_depth: float, held: float) -> Array:
	if in_box or ball_depth > DEFENSIVE_THIRD or ball_depth <= BOX_DEPTH:
		return []
	if ball_depth - held < GOALSIDE_MIN:
		return [breach(ID_GOALSIDE,
			"the line held %.2f m with the ball at %.2f m, ahead of the %.0f m floor"
			% [held, ball_depth, GOALSIDE_MIN])]
	return []


static func _near_count(body: Dictionary) -> int:
	var carrier: Vector2 = body.get("carrier_pos", Vector2.ZERO)
	var count := 0
	for raw in body.get("bodies", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		if str(item.get("state", "")) != "press":
			continue
		var target: Vector2 = item.get("target", Vector2.ZERO)
		if target.distance_to(carrier) <= PRESS_RADIUS:
			count += 1
	return count


static func _back_depths(body: Dictionary) -> Array:
	var out: Array = []
	var exempt: Array = body.get("pressers", []).duplicate()
	exempt.append(int(body.get("cover", -1)))
	for raw in body.get("bodies", []):
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		if not AttrRoles.is_defender(str(item.get("role", ""))):
			continue
		var raw_id: int = int(item.get("id", -1))
		if exempt.has(raw_id):
			continue
		if str(item.get("state", "")) == "run":
			continue
		out.append(float(item.get("depth", 0.0)))
	return out


static func from_overrides(overrides: Dictionary) -> Dictionary:
	var kind := str(overrides.get("kind", ""))
	var held: float = float(overrides.get("held", 25.0))
	var ball_depth: float = float(overrides.get("ball_depth", 52.5))
	var ball := Vector2(HALF_WAY, FIELD_WIDTH * 0.5)
	var own := Vector2(0.0, FIELD_WIDTH * 0.5)
	var axis := (own - ball).normalized()
	match kind:
		"line":
			return {"line_pairs": overrides.get("pairs", []), "teams": {}}
		"press":
			var near: int = int(overrides.get("near", 1))
			var budget: int = int(overrides.get("budget", near))
			var bodies: Array = []
			for i in near:
				bodies.append({"id": 100 + i, "role": "CM", "state": "press",
					"target": ball, "depth": ball_depth})
			return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": true,
				"held": held, "ball_depth": ball_depth, "presser": 100,
				"budget": budget, "shading": false,
				"cover": -1, "carrier_pos": ball, "ball_pos": ball, "axis": axis,
				"bodies": bodies}}}
		"cover":
			var behind: float = float(overrides.get("behind", 8.0))
			var lateral: float = float(overrides.get("lateral", 0.0))
			var cover: Vector2 = ball + axis * behind + Vector2(-axis.y, axis.x) * lateral
			if bool(overrides.get("on_carrier", false)):
				cover = ball
			return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": true,
				"held": held, "ball_depth": ball_depth, "presser": 100, "cover": 101,
				"budget": 1, "shading": bool(overrides.get("shading", false)),
				"cover_pos": cover, "carrier_pos": ball, "ball_pos": ball,
				"axis": axis, "bodies": []}}}
		"flat":
			var depths: Array = overrides.get("depths", [])
			var backs: Array = []
			for i in depths.size():
				backs.append({"id": 200 + i, "role": "CB", "state": "shape",
					"target": Vector2.ZERO, "depth": float(depths[i])})
			return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": false,
				"held": held, "ball_depth": ball_depth, "presser": -1, "cover": -1,
				"bodies": backs}}}
		"goalside":
			return {"line_pairs": [], "teams": {0: {"in_box": false, "owned": false,
				"held": held, "ball_depth": ball_depth, "presser": -1, "cover": -1,
				"bodies": []}}}
	return {"line_pairs": [], "teams": {}}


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
