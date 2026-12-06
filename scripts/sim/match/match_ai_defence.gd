class_name MatchAIDefence
extends RefCounted


const MARK_BAND := MatchMovementParams.MARK_BAND

const OUT_GOAL_DEV := MatchMovementParams.OUT_GOAL_DEV
const OUT_GOAL_SPREAD := MatchMovementParams.OUT_GOAL_SPREAD
const OUT_BOX_SPREAD_BACK := MatchMovementParams.OUT_BOX_SPREAD_BACK
const OUT_BOX_SPREAD_OTHER := MatchMovementParams.OUT_BOX_SPREAD_OTHER
const OUT_BOX_DEPTH_BACK := MatchMovementParams.OUT_BOX_DEPTH_BACK
const OUT_BOX_DEPTH_OTHER := MatchMovementParams.OUT_BOX_DEPTH_OTHER
const OUT_BOX_DEPTH_MIN := MatchMovementParams.OUT_BOX_DEPTH_MIN
const OUT_BOX_DEPTH_MAX := MatchMovementParams.OUT_BOX_DEPTH_MAX
const OUT_MARK_BEHIND_MARGIN := MatchMovementParams.OUT_MARK_BEHIND_MARGIN
const MARK_GOAL_SIDE := MatchMovementParams.MARK_GOAL_SIDE
const MARK_REACH := MatchMovementParams.MARK_REACH
const MARK_HALF_CONST := MatchMovementParams.MARK_HALF_CONST
const MARK_HALF_AXIS := MatchMovementParams.MARK_HALF_AXIS

const CENTRE_BACKS := ["CB", "RCB", "LCB"]


var e = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e


static func plan(engine: RefCounted, t: int) -> Dictionary:
	return MatchAIBlock.plan(engine, t)


static func is_centre_back(p: Variant) -> bool:
	return str(p.role) in CENTRE_BACKS


func shape(p: Variant, fallback: Vector2, plan_in: Dictionary = {}) -> Vector2:
	var own: Vector2 = e.own_goal_pos(p.team)
	var is_back: bool = AttrRoles.is_defender(p.role)
	var is_holder: bool = p.role in ["RDM", "LDM", "CDM"]
	var plan: Dictionary = plan_in
	if plan.is_empty():
		plan = MatchAIBlock.plan(e, p.team)
	var in_box: bool = bool(plan.get("in_box", false))
	var target: Vector2 = fallback
	if in_box:
		if is_back:
			return _goal_side(p, own)
		if is_holder:
			target = _box(p, own, float(plan.get("ball_depth", 0.0)), false)
	var threat = _threat(p, in_box)
	var carrier = e.ball_owner()
	if threat != null and threat != carrier \
			and (is_back or is_holder or p.role in ["RM", "LM", "CM"]):
		target = _mark(p, threat, own, target, plan, in_box)
	else:
		target = MatchAIBlock.block_target(e, p, plan)
	if is_back and not in_box:
		target = MatchAIBlock.hold_line(e, p, target, plan)
	if in_box:
		target = MatchAIBlock.box_pull(e, own, target)
	return target


func assign_marks() -> void:
	for t in range(2):
		var attackers: Array = e.outfield_of(t).duplicate()
		attackers.sort_custom(func(a, b): return e.attacking_x(t, a.pos) > e.attacking_x(t, b.pos))
		var defenders := _defenders_of(t)
		for a in attackers:
			_pair(a, defenders, t)


func _goal_side(p: Variant, own: Vector2) -> Vector2:
	var axis_w: Vector2 = (e.ball.pos - own).normalized()
	if axis_w.length() < 0.1:
		axis_w = Vector2(1, 0)
	var perp_w: Vector2 = Vector2(-axis_w.y, axis_w.x)
	var lat: float = (p.base.y - 0.5) * 2.0
	return own + axis_w * OUT_GOAL_DEV + perp_w * (lat * OUT_GOAL_SPREAD)


func _box(p: Variant, own: Vector2, ball_depth: float, is_back: bool) -> Vector2:
	var to_ball: Vector2 = e.ball.pos - own
	if to_ball.length() < 0.1:
		to_ball = Vector2(1, 0)
	var axis: Vector2 = to_ball.normalized()
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var lateral: float = (p.base.y - 0.5) * 2.0
	var drop: float = OUT_BOX_DEPTH_BACK if is_back else OUT_BOX_DEPTH_OTHER
	var spread_by: float = OUT_BOX_SPREAD_BACK if is_back else OUT_BOX_SPREAD_OTHER
	var depth: float = ball_depth - drop
	depth = clampf(depth, OUT_BOX_DEPTH_MIN, OUT_BOX_DEPTH_MAX)
	var spread: float = spread_by * lateral
	return own + axis * depth + perp * spread


func _threat(p: Variant, backed_only: bool = false) -> Variant:
	if p.mark_id >= 0:
		var marked = e.by_id.get(p.mark_id, null)
		if marked != null and not marked.sent_off and not marked.is_gk \
				and marked.team != p.team:
			return marked
	if backed_only:
		return null
	var best := 1e9
	var found = null
	for q in e.outfield_of(1 - p.team):
		if q.id == e.ball.owner_id:
			continue
		var ax: float = e.attacking_x(p.team, q.pos)
		if ax < e.L * MARK_HALF_CONST:
			continue
		var dq: float = p.pos.distance_to(q.pos)
		if dq > MARK_REACH:
			continue
		var score: float = dq - ax * MARK_HALF_AXIS
		if score < best:
			best = score
			found = q
	return found


func _mark(p: Variant, threat: Variant, own: Vector2, target: Vector2,
		plan: Dictionary, in_box: bool) -> Vector2:
	var goal_side: Vector2 = (own - threat.pos).normalized()
	var mark: Vector2 = threat.pos + goal_side * MARK_GOAL_SIDE
	if AttrRoles.is_defender(p.role) and not in_box:
		var held: float = float(plan.get("held", 0.0))
		var depth: float = e.attacking_x(p.team, mark)
		if depth < held - MARK_BAND or depth > held + MARK_BAND:
			_hand_off(p, threat)
			return target
		return MatchAIBlock.at_depth(e, p.team, mark,
			clampf(depth, held - MARK_BAND, held + MARK_BAND))
	if mark.distance_to(own) < e.ball.pos.distance_to(own) + OUT_MARK_BEHIND_MARGIN:
		return mark
	return target


func _hand_off(p: Variant, threat: Variant) -> void:
	p.mark_id = -1
	var best = null
	var bd := 1e9
	for q in e.outfield_of(p.team):
		if q == p or q.mark_id >= 0:
			continue
		if AttrRoles.is_defender(q.role):
			continue
		if not (q.role in ["RDM", "LDM", "CDM", "CM", "RM", "LM"]):
			continue
		var dq: float = q.pos.distance_to(threat.pos)
		if dq < bd:
			bd = dq
			best = q
	if best != null:
		best.mark_id = threat.id


func _defenders_of(t: int) -> Array:
	var out: Array = []
	for p in e.outfield_of(1 - t):
		if not (AttrRoles.is_defender(p.role) or p.role in ["RDM", "LDM", "CDM"]):
			continue
		out.append(p)
		p.mark_id = -1
	return out


func _pair(a: Variant, defenders: Array, t: int) -> void:
	var best = null
	var bd := 1e9
	for d in defenders:
		if d.mark_id >= 0:
			continue
		var dist: float = d.pos.distance_to(a.pos)
		if dist < bd:
			bd = dist
			best = d
	if best != null and bd < MatchMarking.band(e.style_of(1 - t)):
		best.mark_id = a.id
