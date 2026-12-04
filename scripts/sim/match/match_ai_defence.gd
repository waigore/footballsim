class_name MatchAIDefence
extends RefCounted


const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const BOX_DEPTH := 16.5
const BOX_WIDTH := 40.32

const LINE_BASE := 8.0
const LINE_PER := 34.0
const LINE_MIN := 2.0
const LINE_MAX := 45.0
const FOLLOW_PER := 0.15
const FOLLOW_PIVOT := 52.5
const FOLLOW_CAP := 6.0
const FLOOR_BEHIND := 4.0
const BACK_SPREAD_PER := 0.30
const BACK_SPREAD_CAP := 2.4
const BACK_BAND := 3.0
const MARK_BAND := 3.0

const PRESS_TRAVEL_BASE := 5.0
const PRESS_TRAVEL_PER := 13.0
const PRESS_TRIGGER_BONUS := 4.0
const PRESS_TRAVEL_SLACK := 2.0
const PRESS_REACH_TIME := 9.0
const PRESS_THIRD := 35.0

const COVER_BEHIND := 8.0
const COVER_MIN_BEHIND := 2.0
const COVER_MAX_BEHIND := 12.0
const COVER_LINE_SLACK := 2.0
const COVER_MIN_CLEARANCE := 2.0

const CENTRE_BACKS := ["CB", "RCB", "LCB"]


var e = null


func _init(owner: MatchAIShapes) -> void:
	e = owner.e


static func held_depth(style: Dictionary, ball_depth: float) -> float:
	var held := LINE_BASE + LINE_PER * float(style.get("line", 0.5))
	held += clampf(FOLLOW_PER * (ball_depth - FOLLOW_PIVOT), -FOLLOW_CAP, FOLLOW_CAP)
	held = minf(held, ball_depth - FLOOR_BEHIND)
	return clampf(held, LINE_MIN, LINE_MAX)


static func back_depth(style: Dictionary, ball_depth: float, base_x: float,
		mean_base_x: float) -> float:
	var spread := clampf(BACK_SPREAD_PER * (base_x - mean_base_x) * FIELD_LENGTH,
		-BACK_SPREAD_CAP, BACK_SPREAD_CAP)
	return clampf(held_depth(style, ball_depth) + spread, LINE_MIN, LINE_MAX)


static func press_travel(style: Dictionary) -> float:
	var travel := PRESS_TRAVEL_BASE + PRESS_TRAVEL_PER * float(style.get("press", 0.5))
	if str(style.get("press_trigger", "standard")) == "high":
		travel += PRESS_TRIGGER_BONUS
	return travel


static func in_box(engine: RefCounted, t: int, pos: Vector2) -> bool:
	var depth: float = engine.attacking_x(t, pos)
	if depth <= BOX_DEPTH and absf(pos.y - FIELD_WIDTH * 0.5) <= BOX_WIDTH * 0.5:
		return true
	return depth <= 6.0


static func plan(engine: RefCounted, t: int) -> Dictionary:
	var style: Dictionary = engine.style_of(t)
	var ball_depth: float = engine.attacking_x(t, engine.ball.pos)
	var mean_x := 0.0
	var count := 0
	for p in engine.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		if not AttrRoles.is_defender(p.role):
			continue
		mean_x += p.base.x
		count += 1
	if count > 0:
		mean_x /= float(count)
	return {"held": held_depth(style, ball_depth), "mean_base_x": mean_x,
		"travel": press_travel(style), "ball_depth": ball_depth,
		"in_box": in_box(engine, t, engine.ball.pos)}


static func is_centre_back(p: Variant) -> bool:
	return str(p.role) in CENTRE_BACKS


func shape(p: Variant, fallback: Vector2, plan_in: Dictionary = {}) -> Vector2:
	var own: Vector2 = e.own_goal_pos(p.team)
	var is_back: bool = AttrRoles.is_defender(p.role)
	var is_holder: bool = p.role in ["RDM", "LDM", "CDM"]
	var plan: Dictionary = plan_in
	if plan.is_empty():
		plan = MatchAIDefence.plan(e, p.team)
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
	if is_back and not in_box:
		target = _hold_line(p, target, plan)
	if in_box:
		target = _box_pull(own, target)
	return target


func assign_marks() -> void:
	for t in range(2):
		var attackers := _attackers_of(t)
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
	return own + axis_w * 4.6 + perp_w * (lat * 8.5)


func _box(p: Variant, own: Vector2, ball_depth: float, is_back: bool) -> Vector2:
	var to_ball: Vector2 = e.ball.pos - own
	if to_ball.length() < 0.1:
		to_ball = Vector2(1, 0)
	var axis: Vector2 = to_ball.normalized()
	var perp: Vector2 = Vector2(-axis.y, axis.x)
	var lateral: float = (p.base.y - 0.5) * 2.0
	var depth: float = ball_depth - (4.5 if is_back else 7.5)
	depth = clampf(depth, 1.6, 30.0)
	var spread: float = (8.0 if is_back else 11.0) * lateral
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
	for q in e.players:
		if q.team == p.team or q.sent_off or q.is_gk:
			continue
		if q.id == e.ball.owner_id:
			continue
		var ax: float = e.attacking_x(p.team, q.pos)
		if ax < e.L * 0.45:
			continue
		var dq: float = p.pos.distance_to(q.pos)
		if dq > 16.0:
			continue
		var score: float = dq - ax * 0.12
		if score < best:
			best = score
			found = q
	return found


func _mark(p: Variant, threat: Variant, own: Vector2, target: Vector2,
		plan: Dictionary, in_box: bool) -> Vector2:
	var goal_side: Vector2 = (own - threat.pos).normalized()
	var mark: Vector2 = threat.pos + goal_side * 1.15
	if AttrRoles.is_defender(p.role) and not in_box:
		var held: float = float(plan.get("held", 0.0))
		var depth: float = e.attacking_x(p.team, mark)
		if depth < held - MARK_BAND or depth > held + MARK_BAND:
			_hand_off(p, threat)
			return target
		return _at_depth(p.team, mark, clampf(depth, held - MARK_BAND, held + MARK_BAND))
	if mark.distance_to(own) < e.ball.pos.distance_to(own) + 2.5:
		return mark
	return target


func _hand_off(p: Variant, threat: Variant) -> void:
	p.mark_id = -1
	var best = null
	var bd := 1e9
	for q in e.players:
		if q.team != p.team or q.sent_off or q.is_gk or q == p or q.mark_id >= 0:
			continue
		if AttrRoles.is_defender(q.role):
			continue
		if not (q.role in ["RDM", "LDM", "CDM", "CM", "RM", "LM"]):
			continue
		var dq: float = q.pos.distance_to(threat.pos)
		if dq < bd:
			bd = dq
			best = q
	if best != null and bd < MatchMarking.band(e.style_of(p.team)):
		best.mark_id = threat.id


func _hold_line(p: Variant, target: Vector2, plan: Dictionary) -> Vector2:
	var held: float = float(plan.get("held", 0.0))
	var depth: float = e.attacking_x(p.team, target)
	return _at_depth(p.team, target, clampf(depth, held - BACK_BAND, held + BACK_BAND))


func _at_depth(t: int, pos: Vector2, depth: float) -> Vector2:
	var out := pos
	out.x = e.pitch_x(t, depth)
	return out


func _box_pull(own: Vector2, target: Vector2) -> Vector2:
	var dist_to_own: float = e.ball.pos.distance_to(own)
	if target.distance_to(own) > dist_to_own + 3.5:
		return own + (target - own).normalized() * (dist_to_own + 3.5)
	return target


func _attackers_of(t: int) -> Array:
	var out: Array = []
	for p in e.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		out.append(p)
	return out


func _defenders_of(t: int) -> Array:
	var out: Array = []
	for p in e.players:
		if p.team == t or p.sent_off or p.is_gk:
			continue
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
