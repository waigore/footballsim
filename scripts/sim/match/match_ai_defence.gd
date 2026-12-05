class_name MatchAIDefence
extends RefCounted


const FIELD_LENGTH := 105.0
const FIELD_WIDTH := 68.0
const BOX_DEPTH := 16.5
const BOX_WIDTH := 40.32

const LINE_BASE := MatchMovementParams.LINE_BASE
const LINE_PER := MatchMovementParams.LINE_PER
const LINE_MIN := MatchMovementParams.LINE_MIN
const LINE_MAX := MatchMovementParams.LINE_MAX
const FOLLOW_PER := MatchMovementParams.FOLLOW_PER
const FOLLOW_PIVOT := MatchMovementParams.FOLLOW_PIVOT
const FOLLOW_CAP := MatchMovementParams.FOLLOW_CAP
const FLOOR_BEHIND := MatchMovementParams.FLOOR_BEHIND
const BACK_SPREAD_PER := MatchMovementParams.BACK_SPREAD_PER
const BACK_SPREAD_CAP := MatchMovementParams.BACK_SPREAD_CAP
const BACK_BAND := MatchMovementParams.BACK_BAND
const MARK_BAND := MatchMovementParams.MARK_BAND

const PRESS_TRAVEL_BASE := MatchMovementParams.PRESS_TRAVEL_BASE
const PRESS_TRAVEL_PER := MatchMovementParams.PRESS_TRAVEL_PER
const PRESS_TRIGGER_BONUS := MatchMovementParams.PRESS_TRIGGER_BONUS
const PRESS_TRAVEL_SLACK := MatchMovementParams.PRESS_TRAVEL_SLACK
const PRESS_REACH_TIME := MatchMovementParams.PRESS_REACH_TIME
const PRESS_THIRD := MatchMovementParams.PRESS_THIRD

const COVER_BEHIND := MatchMovementParams.COVER_BEHIND
const COVER_MIN_BEHIND := MatchMovementParams.COVER_MIN_BEHIND
const COVER_MAX_BEHIND := MatchMovementParams.COVER_MAX_BEHIND
const COVER_LINE_SLACK := MatchMovementParams.COVER_LINE_SLACK
const COVER_MIN_CLEARANCE := MatchMovementParams.COVER_MIN_CLEARANCE

const OUT_GOAL_DEV := MatchMovementParams.OUT_GOAL_DEV
const OUT_GOAL_SPREAD := MatchMovementParams.OUT_GOAL_SPREAD
const OUT_BOX_SPREAD_BACK := MatchMovementParams.OUT_BOX_SPREAD_BACK
const OUT_BOX_SPREAD_OTHER := MatchMovementParams.OUT_BOX_SPREAD_OTHER
const OUT_BOX_DEPTH_BACK := MatchMovementParams.OUT_BOX_DEPTH_BACK
const OUT_BOX_DEPTH_OTHER := MatchMovementParams.OUT_BOX_DEPTH_OTHER
const OUT_BOX_DEPTH_MIN := MatchMovementParams.OUT_BOX_DEPTH_MIN
const OUT_BOX_DEPTH_MAX := MatchMovementParams.OUT_BOX_DEPTH_MAX
const OUT_BOX_PULL_MARGIN := MatchMovementParams.OUT_BOX_PULL_MARGIN
const OUT_MARK_BEHIND_MARGIN := MatchMovementParams.OUT_MARK_BEHIND_MARGIN
const MARK_GOAL_SIDE := MatchMovementParams.MARK_GOAL_SIDE
const MARK_REACH := MatchMovementParams.MARK_REACH
const MARK_HALF_CONST := MatchMovementParams.MARK_HALF_CONST
const MARK_HALF_AXIS := MatchMovementParams.MARK_HALF_AXIS

const LINE_CLUSTER_GAP := MatchMovementParams.LINE_CLUSTER_GAP
const LOW_BLOCK_DEPTH := MatchMovementParams.LOW_BLOCK_DEPTH
const HIGH_BLOCK_DEPTH := MatchMovementParams.HIGH_BLOCK_DEPTH
const MID_GAP_LOW := MatchMovementParams.MID_GAP_LOW
const MID_GAP_HIGH := MatchMovementParams.MID_GAP_HIGH
const FRONT_GAP_LOW := MatchMovementParams.FRONT_GAP_LOW
const FRONT_GAP_HIGH := MatchMovementParams.FRONT_GAP_HIGH
const BLOCK_LATERAL_SHIFT := MatchMovementParams.BLOCK_LATERAL_SHIFT
const BLOCK_OOP_WIDTH := MatchMovementParams.BLOCK_OOP_WIDTH
const BLOCK_WEAK_TUCK := MatchMovementParams.BLOCK_WEAK_TUCK
const WEAK_OFFSET_DROP := MatchMovementParams.WEAK_OFFSET_DROP
const BALL_SIDE_LIFT := MatchMovementParams.BALL_SIDE_LIFT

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
	var held := held_depth(style, ball_depth)
	return {"held": held, "mean_base_x": mean_x,
		"travel": press_travel(style), "ball_depth": ball_depth,
		"in_box": in_box(engine, t, engine.ball.pos),
		"line_of": formation_lines(engine, t),
		"depths": block_depths(ball_depth, held),
		"ball_norm": engine.to_norm(t, engine.ball.pos)}


static func formation_lines(engine: RefCounted, t: int) -> Dictionary:
	var rows: Array = []
	for p in engine.players:
		if p.team != t or p.sent_off or p.is_gk:
			continue
		rows.append([float(p.base.x), int(p.id)])
	rows.sort_custom(func(a, b): return float(a[0]) < float(b[0]))
	var groups: Array = []
	var current: Array = []
	for raw in rows:
		var row: Array = raw
		if current.is_empty() \
				or float(row[0]) - float((current[current.size() - 1] as Array)[0]) <= LINE_CLUSTER_GAP:
			current.append(row)
			continue
		groups.append(current)
		current = [row]
	if not current.is_empty():
		groups.append(current)
	var line_of: Dictionary = {}
	var last: int = groups.size() - 1
	for index in groups.size():
		var line: int = 0
		if last == 1:
			line = index
		elif index > 0:
			line = 2 if index >= last else 1
		for raw in groups[index]:
			line_of[int((raw as Array)[1])] = line
	return line_of


static func block_depths(ball_depth: float, held: float) -> Array:
	var phase: float = clampf((ball_depth - LOW_BLOCK_DEPTH)
		/ (HIGH_BLOCK_DEPTH - LOW_BLOCK_DEPTH), 0.0, 1.0)
	var mid_gap: float = lerpf(MID_GAP_LOW, MID_GAP_HIGH, phase)
	var front_gap: float = lerpf(FRONT_GAP_LOW, FRONT_GAP_HIGH, phase)
	var mid: float = held + mid_gap
	return [held, mid, mid + front_gap]


static func block_target(engine: RefCounted, p: Variant, plan: Dictionary) -> Vector2:
	var line_of: Dictionary = plan.get("line_of", {})
	var depths: Array = plan.get("depths", [])
	var bn: Vector2 = plan.get("ball_norm", Vector2(0.5, 0.5))
	var idx: int = clampi(int(line_of.get(int(p.id), 1)), 0, depths.size() - 1)
	var depth: float = float(depths[idx])
	var off: float = float(p.base.y) - 0.5
	var ball_side: float = signf(bn.y - 0.5)
	var side: float = signf(off)
	var width: float = BLOCK_OOP_WIDTH
	if side != 0.0 and side != ball_side:
		width *= 1.0 - BLOCK_WEAK_TUCK
	var y: float = 0.5 + off * width + (bn.y - 0.5) * BLOCK_LATERAL_SHIFT
	if absf(off) > 0.12:
		if side == ball_side:
			depth += BALL_SIDE_LIFT
		else:
			depth -= WEAK_OFFSET_DROP
	return engine.to_world(p.team,
		Vector2(clampf(depth / engine.L, 0.035, 0.96), clampf(y, 0.04, 0.96)))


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
	else:
		target = MatchAIDefence.block_target(e, p, plan)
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
	for q in e.players:
		if q.team == p.team or q.sent_off or q.is_gk:
			continue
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
		return _at_depth(p.team, mark, clampf(depth, held - MARK_BAND, held + MARK_BAND))
	if mark.distance_to(own) < e.ball.pos.distance_to(own) + OUT_MARK_BEHIND_MARGIN:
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
	if best != null:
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
	if target.distance_to(own) > dist_to_own + OUT_BOX_PULL_MARGIN:
		return own + (target - own).normalized() * (dist_to_own + OUT_BOX_PULL_MARGIN)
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
